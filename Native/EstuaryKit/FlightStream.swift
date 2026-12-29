import Foundation
import Metal
import simd

/// The admission policy is independent of frame rate, heading and render resolution.
/// Quantization avoids rebuilding priority lists on every frame. Guards include the
/// 725 m maximum displacement of a quantized centre and several seconds of travel.
struct FlightPlan: Equatable {
    struct Job: Hashable {
        let key: RegionIndex
        let pitch: Int   // 0 = city, 512 = base, 128/256 = drainage survey
        var origin: Point { Point(Double(key.x),Double(key.y))*CruiseColumn.width }
    }
    let centre, lead: Point
    let radius: Double
    private let lotRadius: Double

    init(eye: Point, velocity: Point, range: Double, lotRadius: Double = 0) throws {
        self.lotRadius = ceil(lotRadius/1024)*1024
        guard eye.x.isFinite, eye.y.isFinite, velocity.x.isFinite, velocity.y.isFinite,
              max(abs(eye.x),abs(eye.y)) <= 1e12, max(abs(velocity.x),abs(velocity.y)) <= 1e6,
              range.isFinite, (1...150000).contains(range) else { throw WorldError.invalidScene }
        centre = (eye / 1024).rounded(.toNearestOrEven)*1024
        lead = (velocity * min(22,7000/max(1,simd_length(velocity))) / 1024).rounded(.toNearestOrEven)*1024
        radius = ceil(range/1024)*1024
    }

    // Admit lot pages only for cities the near range can touch. The extra
    // 725 m covers centre rounding. Predict turns as for the base atlas.
    func needsLots(_ job: Job) -> Bool {
        guard job.pitch == 0, lotRadius>0 else { return false }
        return EstuaryCruise.distance(job.key,centre) <= lotRadius+725 ||
               EstuaryCruise.distance(job.key,centre+lead/2) <= lotRadius+725
    }

    func requests() -> (terrain:[Job], cities:[Job]) {
        let current = EstuaryCruise.index(centre)
        let extent = Int(ceil((radius+6000)/CruiseColumn.width))+1
        var priority = [(key:RegionIndex,d:Double,score:Double)]()
        for z in -extent...extent {
            for x in -extent...extent {
                let key = current &+ RegionIndex(x,z)
                let d = EstuaryCruise.distance(key,centre)
                if d > radius+6000 { continue }
                let ahead = EstuaryCruise.distance(key,centre+lead)
                priority.append((key,d,d < 16384 ? d:16384+min(ahead,d+3000)))
            }
        }
        priority.sort { $0.score < $1.score }
        // Never put a flood survey or a city ahead of a missing coarse parent.
        var terrain = priority.map { Job(key:$0.key,pitch:512) }
        var cities = [Job]()
        for item in priority {
            if item.d <= 86000 {
                terrain.append(Job(key:item.key,pitch:item.d <= 42000 ? 128 : 256))
            }
            // A disk of radius < half a tile can touch at most four tiles.
            // Spare slots are predictive. Never evict a visible city for one.
            // The 15.4 km city disk plus the rounding guard fits within
            // 16.2 km. An 11 s look-ahead only pays for maps on our route.
            if cities.count < 4 && (item.d <= 16200 ||
                EstuaryCruise.distance(item.key,centre+lead/2) < 15400) {
                cities.append(Job(key:item.key,pitch:0))
            }
        }
        return (terrain,cities)
    }
}

/// One bounded queue per product family. Only the two workers survey terrain,
/// paint footprints or allocate tile resources. No render-thread waits on GPU work.
final class FlightStream {
    typealias Job = FlightPlan.Job

    struct Product {
        let pitch: Int
        let nodes: MTLBuffer?
        let water: MTLBuffer?
        let atlas: MTLTexture?
        var lots: MTLBuffer? = nil
        // Empty surveys also finish. A nil buffer alone cannot tell us
        // whether this city needs work after a detail change.
        var lotsReady: TimeInterval? = nil
        let towerCount: Int
        var axis = SIMD2<Float>(1,0)
        var island: SIMD4<Float> = .zero
        var shore: MTLTexture?
        var shoreTransform: SIMD4<Float> = .zero
        var deckBounds: SIMD4<Float> = .zero
        var decks: MTLBuffer?
        var airfield = FlightCity.Airfield()
        var ready: TimeInterval
        var bytes: Int {
            let terrain = (nodes?.allocatedSize ?? 0) + (water?.allocatedSize ?? 0)
            let coastal = (shore?.allocatedSize ?? 0) + (decks?.allocatedSize ?? 0)
            return terrain + coastal + (atlas?.allocatedSize ?? 0) + (lots?.allocatedSize ?? 0)
        }
    }
    struct Tile {
        let key: RegionIndex
        let origin: Point
        let distance: Float
        let base: Product
        let terrain: Product?
        let city: Product?
    }
    struct Snapshot {
        var tiles = [Tile]()
        var fine: Float = 36000
        var survey: Float = 80000
    }

    private let scene: EstuaryScene
    private let terrainWorker = DispatchQueue(label:"Estuary.FlightTerrain",qos:.userInitiated)
    private let cityWorker = DispatchQueue(label:"Estuary.FlightCity",qos:.userInitiated)
    private let lock = NSCondition()
    private var plan: FlightPlan?
    private var products = [Job:Product]()
    private var wanted = Set<Job>()
    private var terrain = [Job](), cities = [Job]()
    private var buildingTerrain = false, buildingCity = false
    private var failure: Error?
    private var evicted = 0

    init(scene: EstuaryScene) { self.scene = scene }

    func suspend() {
        lock.lock()
        defer { lock.unlock() }
        plan = nil
        failure = nil
        evicted += products.count
        products.removeAll()
        terrain.removeAll()
        cities.removeAll()
        wanted.removeAll()
        lock.broadcast()
    }

    private func build(_ job: Job, foregroundLots: Bool, upgrading: Product?) throws -> Product {
        let device = scene.buffer.device, seed = UInt32(scene.seed)
        func upload<T>(_ a: [T]) throws -> MTLBuffer? {
            guard !a.isEmpty else { return nil }
            return try a.withUnsafeBytes { raw in
                guard let buf = device.makeBuffer(bytes:raw.baseAddress!,length:raw.count,options:.storageModeShared)
                else { throw WorldError.allocationFailed }
                return buf
            }
        }
        if job.pitch != 0 {
            let t = FlightTerrain(seed:seed,origin:job.origin,pitch:job.pitch)
            var product = try Product(pitch:job.pitch,nodes:upload(t.nodes),water:upload(t.water),
                                      atlas:nil,towerCount:0,island:t.island,ready:0)
            if let shore = t.shoreline {
                let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.r8Snorm,
                    width:shore.width,height:shore.height,mipmapped:false)
                desc.storageMode = .shared
                desc.usage = .shaderRead
                guard let map = device.makeTexture(descriptor:desc) else { throw WorldError.allocationFailed }
                shore.distance.withUnsafeBytes { bytes in
                    map.replace(region:MTLRegionMake2D(0,0,shore.width,shore.height),mipmapLevel:0,
                                withBytes:bytes.baseAddress!,bytesPerRow:shore.width)
                }
                product.shore = map
                product.shoreTransform = shore.transform
                product.deckBounds = shore.deckBounds
                product.decks = try upload(shore.decks)
            }
            return product
        }
        let metro = MetroScale(seed:seed,around:job.origin,procedural:true)
        var city = FlightCity(seed:seed,origin:job.origin,metro:metro,
                              basins:Hydrology(seed:seed,around:job.origin),directory:scene.directory,
                              foregroundLots:foregroundLots)
        if var existing = upgrading {
            existing.lots = try upload(city.lots?.words ?? [])
            return existing
        }
        var atlas: MTLTexture?
        if !city.pixels.isEmpty {
            let n = FlightCity.side
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:n,height:n,mipmapped:true)
            desc.storageMode = .shared
            desc.usage = .shaderRead
            guard let map = device.makeTexture(descriptor:desc) else { throw WorldError.allocationFailed }
            city.consumeMipmaps { level, size, bytes in
                map.replace(region:MTLRegionMake2D(0,0,size,size),mipmapLevel:level,
                            withBytes:bytes,bytesPerRow:size*4)
            }
            atlas = map
        }
        return try Product(pitch:0,nodes:upload(city.towers),water:nil,atlas:atlas,
                           lots:upload(city.lots?.words ?? []),towerCount:city.towers.count,
                           axis:SIMD2(Float(cos(metro.angle)),Float(sin(metro.angle))),
                           airfield:city.airfield,ready:0)
    }

    /// Calling prepare waits only for this exact request. A seek supersedes it.
    func request(_ next: FlightPlan, wait: Bool = false) throws {
        lock.lock()
        defer { lock.unlock() }
        if plan != next {
            let requests = next.requests()
            plan = next
            terrain = requests.terrain
            cities = requests.cities
            wanted = Set(terrain+cities)
            for job in cities where !next.needsLots(job) && products[job]?.lotsReady != nil {
                products[job]?.lots = nil
                products[job]?.lotsReady = nil
            }
            failure = nil
            let before = products.count
            products = products.filter { job,_ in
                if wanted.contains(job) { return true }
                // Keep the previous survey until the replacement is ready.
                guard job.pitch == 128 || job.pitch == 256 else { return false }
                let replacement = Job(key:job.key,pitch:384-job.pitch)
                return wanted.contains(replacement) && products[replacement] == nil
            }
            evicted += before-products.count
            if !buildingTerrain {
                buildingTerrain = true
                terrainWorker.async { [weak self] in while self?.fillOne(city:false) == true {} }
            }
            if !buildingCity {
                buildingCity = true
                cityWorker.async { [weak self] in while self?.fillOne(city:true) == true {} }
            }
            lock.broadcast()
        }
        if let error = failure {
            // A transient allocation failure may be retried with a fresh request.
            plan = nil
            throw error
        }
        guard wait else { return }
        while plan == next && failure == nil && (buildingCity || buildingTerrain) { lock.wait() }
        if let error = failure { plan = nil; throw error }
        guard plan == next else { throw CancellationError() }
        // Offline captures must not depend on wall time between frames.
        for job in wanted {
            products[job]?.ready = 0
            if products[job]?.lotsReady != nil { products[job]?.lotsReady = 0 }
        }
    }

    // Release the stream between tiles. A retired flight finishes only
    // its two current jobs, never the whole abandoned request.
    private func fillOne(city: Bool) -> Bool {
        lock.lock()
        guard failure == nil, let current = plan, let job = (city ? cities : terrain).first(where:{
            products[$0] == nil || (current.needsLots($0) && products[$0]?.lotsReady == nil)
        }) else {
            if city { buildingCity = false } else { buildingTerrain = false }
            lock.broadcast()
            lock.unlock()
            return false
        }
        let previous = products[job]
        let foregroundLots = current.needsLots(job)
        lock.unlock()
        let result = Result { try autoreleasepool {
            try build(job,foregroundLots:foregroundLots,upgrading:previous)
        } }
        lock.lock()
        // An in-progress city job may have been superseded at the same
        // coordinates. Never publish its old detail policy into the new one.
        if wanted.contains(job) && plan?.needsLots(job) == foregroundLots {
            switch result {
            case .success(var product):
                let now = ProcessInfo.processInfo.systemUptime
                product.ready = products[job]?.ready ?? now
                if foregroundLots { product.lotsReady = now }
                products[job] = product
                if job.pitch == 128 || job.pitch == 256 {
                    let previous = Job(key:job.key,pitch:384-job.pitch)
                    if let old = products.removeValue(forKey:previous) {
                        // The coarse drainage is already on screen. Retain
                        // its age so a promotion doesn't retract all rivers.
                        products[job]?.ready = old.ready
                        evicted += 1
                    }
                }
            case .failure(let error): failure = error
            }
        }
        lock.unlock()
        return true
    }

    func snapshot(for request: FlightPlan, eye: Point, radius: Double, now: TimeInterval) -> Snapshot? {
        lock.lock()
        defer { lock.unlock() }
        guard plan == request else { return nil }
        var frame = Snapshot()
        for job in terrain where job.pitch == 512 {
            let d = EstuaryCruise.distance(job.key,eye)
            if d > radius { continue }
            guard let base = products[job] else { return nil }
            let fine = products[Job(key:job.key,pitch:128)]
            let survey = fine ?? products[Job(key:job.key,pitch:256)]
            let city = products[Job(key:job.key,pitch:0)]
            let distance = Float(d)
            // One shared transition radius for the whole surface. Until an
            // upgrade arrives both sides of every boundary draw their parent.
            func coverage(_ p: Product?) -> Float {
                guard let p else { return distance }
                return distance + Float(max(0,now-p.ready))*80000
            }
            frame.fine = min(frame.fine,coverage(fine))
            frame.survey = min(frame.survey,coverage(survey))
            frame.tiles.append(Tile(key:job.key,origin:job.origin,distance:distance,
                                    base:base,terrain:survey,city:city))
        }
        return frame
    }

    var statistics: (bases:Int, surveys:Int, cities:Int, bytes:Int, evicted:Int) {
        lock.lock()
        defer { lock.unlock() }
        var bases = 0, surveys = 0, cities = 0, bytes = 0
        for p in products.values {
            if p.pitch == 0 { cities += 1 }
            else if p.pitch == 512 { bases += 1 }
            else { surveys += 1 }
            bytes += p.bytes
        }
        return (bases,surveys,cities,bytes,evicted)
    }
}
