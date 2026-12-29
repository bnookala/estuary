import Foundation
import Metal
import simd

typealias RegionIndex = SIMD2<Int>

/// One independent square of the cruise world. The world coordinate
/// is Double. All vertex positions and instance origins stay local to the square.
struct CruiseColumn {
    static let width = 32768.0
    let key, row: Int
    var index: RegionIndex { RegionIndex(key,row) }
    var south: Double { Double(row)*Self.width }
    var origin: Point { Point(east,south) }
    let metro: MetroScale
    let airport: AirportPlan?
    let seed: UInt32
    let revision: Int
    let towns: [Int]
    let townCenters: [Point]
    var procedural: Bool { metro.atlas != nil }
    let roadWest, roadEast, railWest, railEast: Point?
    let populations: [String:Int]
    let westPass,eastPass: Point
    let northPass,southPass: Point?
    var east: Double { Double(key)*Self.width }

    static func initialState(_ key:Int,_ row:Int,_ seed:UInt32)->UInt64 {
        var state = UInt64(bitPattern:Int64(key)) ^ UInt64(seed)
        state ^= UInt64(bitPattern:Int64(row)) &* 0xd6e8feb86659fd93
        return state
    }

    static func advance(_ state:inout UInt64)->UInt32 {
        state &+= 0x9e3779b97f4a7c15
        var h = state
        h = (h ^ (h >> 30)) &* 0xbf58476d1ce4e5b9
        h = (h ^ (h >> 27)) &* 0x94d049bb133111eb
        return UInt32(truncatingIfNeeded:h ^ (h >> 31))
    }

    static func airport(plan:MetroScale,tileCenter:Point,worldSeed:UInt32,seed:UInt32,
                        procedural:Bool,hasTowns:Bool,basins:Hydrology?) -> AirportPlan? {
        let field = plan.airport-tileCenter
        let island = plan.atlas?.reclamation
        if max(abs(field.x),abs(field.y))<Self.width/2-3700 && hasTowns &&
            (island != nil || basins?.canSettle(plan.airport,world:WorldGeography(seed:worldSeed)) != false) {
            let bearing = plan.airportAngle
            let towardsTown = island == nil && simd_dot(field,Point(-sin(bearing),cos(bearing)))>0
            let compact: AirportPlan.Family = plan.urbanWeight<1 ? .regional:
                plan.profile==4 ? .satellites:AirportPlan.Family.allCases[plan.profile%4]
            // A larger graded footprint must leave room for the hydrology
            // blend inside this tile. Retain a compact plan on tighter sites.
            let family: AirportPlan.Family
            if island != nil {
                // The +Z end faces the surveyed mainland abutment.
                let coastal: [AirportPlan.Family] = [.terraces,.radialCore,.boulevard,.fanCore,.starfish]
                family = coastal[plan.profile % coastal.count]
            } else if plan.urbanWeight >= 1 && max(abs(field.x),abs(field.y)) < Self.width/2-4700 {
                switch plan.profile {
                case 0: family = .boulevard
                case 1: family = .courtyard
                case 2: family = .rotunda
                case 3: family = .fanCore
                case 4: family = .radialCore
                case 5: family = seed & 1 == 0 ? .midfieldCore : .terraces
                case 6: family = seed & 1 == 0 ? .delta : .orchard
                case 7: family = .starfish
                case 8: family = .necklace
                default: family = compact
                }
            } else { family = compact }
            let level = island != nil ? AirportReclamation.level :
                procedural ? WorldGeography(seed:worldSeed).height(plan.airport) : 33
            return AirportPlan(center:field,elevation:level,yaw:bearing+(towardsTown ? Double.pi:0),
                                  seed:seed,family:family,reclamation:island)
        }
        return nil
    }

    init(_ key: Int, row: Int = 0, revision: Int = 0, directory d: inout Directory, procedural: Bool = false,
         basins: Hydrology? = nil) {
        self.revision = revision
        self.key = key
        self.row = row
        let tileCenter = Point(Double(key),Double(row))*Self.width
        let plan = MetroScale(seed:UInt32(d.seed),around:tileCenter,procedural:procedural)
        metro = plan
        // Adjacent squares agree on a crossing without loading one
        // another. Prefer a dry pass. Secondary links avoid open sea.
        let half = Self.width/2
        let worldSeed = UInt32(d.seed)
        func pass(_ side: Point) -> Point? {
            let base = tileCenter+side
            let id = planKey(base,worldSeed)
            let lateral = side.x==0
            if lateral && id%5>2 { return nil }
            let tangent = lateral ? Point(1,0):Point(0,1)
            let limit = lateral ? 9450.0:3670.0
            var best = side
            var bestScore = -Double.infinity
            for j in 0...12 {
                let offset = (Double(j)-6)*limit/6
                let p = base+tangent*offset
                let height = plan.coastalLevel(p)
                let variation = Double(planKey(p,id))/4294967296
                let score = min(32,height) + 10*variation - 2*abs(offset)/limit
                if score>bestScore { best = side+tangent*offset; bestScore = score }
            }
            if lateral && bestScore<14 { return nil }
            return best
        }
        if let atlas = plan.atlas {
            let routes = WatershedRoutes(seed:worldSeed,tile:tileCenter,atlas:atlas)
            roadWest = routes.west
            roadEast = routes.east
            northPass = routes.north
            southPass = routes.south
            railWest = routes.westRail
            railEast = routes.eastRail
            westPass = routes.west ?? Point(-half,0)
            eastPass = routes.east ?? Point(half,0)
        } else {
            westPass = pass(Point(-half,0))!
            eastPass = pass(Point(half,0))!
            roadWest = westPass
            roadEast = eastPass
            railWest = westPass
            railEast = eastPass
            northPass = pass(Point(0,-half))
            southPass = pass(Point(0,half))
        }
        // Mix both halves of the signed coordinate so flying west and
        // revisiting an evicted square have the same cost and result.
        var state = Self.initialState(key,row,worldSeed)
        func bits() -> UInt32 { Self.advance(&state) }
        seed = bits()
        let candidates = plan.atlas?.towns(around:tileCenter,revision:revision,basins:basins)
        airport = Self.airport(plan:plan,tileCenter:tileCenter,worldSeed:worldSeed,seed:seed,
                               procedural:procedural,hasTowns:candidates?.isEmpty != true,basins:basins)
        if let sites = candidates {
            var counts = [String:Int]()
            for town in sites {
                let i = town.template, site = d.stops[i], p = town.location-tileCenter
                d.stops[i] = .init(name:town.name,geo:site.geo,family:site.family,x:p.x,y:town.elevation,z:p.y,
                                   grade:site.grade,w:site.w,d:site.d,i:i,camera:site.camera)
                counts[town.name] = town.population
            }
            populations = counts
            towns = sites.map { $0.template }
        } else {
            populations = [:]
            // The harbour islands require a ferry connection. This through
            // route uses only settlements with two independent road gateways.
            var templates = d.stops.indices.filter { $0 != 0 && d.stops[$0].geo != "islands" }
            // Retrying an infeasible town never changes neighbouring passes,
            // the airport, the regional shore or the world seed.
            state &+= UInt64(revision) &* 0x3b9a2ace56388357
            let safety = revision>=3
            let count = safety || bits()%5 == 0 ? 1:2
            var indices = [Int]()
            for j in 0..<count {
                let i = safety ? 1:templates.remove(at:Int(bits())%templates.count)
                let site = d.stops[i]
                var x = (count==1 ? 0.0:j==0 ? -7950:7950)+Double(bits()%4801)-2400
                // Keep the authored mountain and desert transects away from
                // the main business district and its low, dense catchment.
                if airport != nil {
                    if count==1 { x = plan.center.x>tileCenter.x ? -8680:8680 }
                    let delta = plan.center.x-tileCenter.x
                    if abs(x-delta)<6100 { x = x<delta ? max(-10250,delta-6100):min(10250,delta+6100) }
                }
                if safety { x = 0 }
                var z = Double(bits()%2701)-1350
                if let airport,abs(x-airport.center.x)<6300 {
                    z = airport.center.y>0 ? -950:950
                }
                if safety { z = 0 }
                d.stops[i] = .init(name:site.name,geo:site.geo,family:site.family,x:x,y:site.y,z:z,
                                   grade:site.grade,w:site.w,d:site.d,i:i,camera:site.camera)
                indices.append(i)
            }
            towns = indices
        }
        townCenters = towns.map { d.stops[$0].center }
        d.development = nil
        d.side = 513
        d.step = 64
        d.tracks = []
        d.traffic = nil
        d.publicSpaces = []
        d.facilities = []
        d.turbines = []
        d.barrages = []
        d.metroRail = nil
        d.streetNetwork = nil
        d.waterfront = nil
        d.inlandWater = nil
        d.regionalRail = nil
        d.farCity = nil
        d.draws = []
        d.patches = []
    }
}

struct TileRejection: Error, CustomStringConvertible {
    let seed: Int
    let key: RegionIndex
    let issues: [String]
    var description: String {
        "Rejected seed \(seed) at (\(key.x), \(key.y)) after \(issues.count) surveys. " +
            issues.joined(separator:" / ")
    }
}

struct CruiseBake {
    let column: CruiseColumn
    let operations: EstuaryAirport?
    let directory: Directory
    let bytes: Data
    let validation: WorldValidation
    let buildings, metroBuildings: Int
    let repairs: [String]

    init(_ key: Int, row: Int = 0, directory source: Directory, procedural: Bool = true, hostAirportTraffic: Bool = false) throws {
        var issues = [String]()
        for revision in 0...3 {
            do {
                let candidate = try Self.attempt(key,row:row,directory:source,procedural:procedural,
                                                 revision:revision,repairs:issues,hostAirportTraffic:hostAirportTraffic)
                if procedural && !candidate.validation.isValid {
                    issues.append(candidate.validation.failures.joined(separator:", "))
                    continue
                }
                self = candidate
                return
            } catch WorldError.invalidScene {
                issues.append("infeasible transport or town survey")
            }
        }
        throw TileRejection(seed:source.seed,key:RegionIndex(key,row),issues:issues)
    }

    private init(column: CruiseColumn, operations: EstuaryAirport?, directory: Directory, bytes: Data, validation: WorldValidation,
                 buildings: Int, metroBuildings: Int, repairs: [String]) {
        self.column = column
        self.operations = operations
        self.directory = directory
        self.bytes = bytes
        self.validation = validation
        self.buildings = buildings
        self.metroBuildings = metroBuildings
        self.repairs = repairs
    }

    private static func attempt(_ key:Int,row:Int,directory source: Directory,procedural:Bool,
                                revision:Int,repairs:[String],hostAirportTraffic:Bool) throws -> Self {
        var d = source
        var region = CruiseColumn(key,row:row,revision:revision,directory:&d,procedural:procedural)
        var terrain = Landscape(directory:d,cruise:region)
        // Reuse the tile's flood survey. The atlas and neighbouring tiles
        // need only the cheaper demand model to agree on crossing points.
        if let basins = terrain.hydrology {
            let world = WorldGeography(seed:UInt32(d.seed))
            let flooded = region.towns.contains { !basins.canSettle(region.origin+d.stops[$0].center,world:world) }
            if flooded || (region.airport != nil && region.airport?.reclamation == nil &&
                           !basins.canSettle(region.metro.airport,world:world)) {
                d = source
                region = CruiseColumn(key,row:row,revision:revision,directory:&d,procedural:procedural,basins:basins)
                terrain = Landscape(directory:d,cruise:region)
            }
        }
        let profiles = Dictionary(uniqueKeysWithValues:terrain.activeSites.map { site in
            let base = SettlementProfile.defaults(site,seed:region.seed)
            let population = region.populations[site.name] ?? base.population
            return (site.name,SettlementProfile(population:population,density:base.density))
        })
        let builder = Settlements(map:terrain,profiles:profiles)
        var bytes = Data()
        bytes.reserveCapacity(18_000_000)
        var clear = try builder.corridor(region,to:&bytes,directory:&d)
        var operations:EstuaryAirport?
        if let field=region.airport {
            let net=Airfield(field).build(to:&bytes,directory:&d,hostAirportTraffic:hostAirportTraffic)
            if hostAirportTraffic {
                // Keep the same surveyed lanes as the rendered tile. Reject
                // a failed bank before publishing any scenery to the host.
                operations=EstuaryAirport(plan:field,origin:region.origin,site:net)
                guard operations != nil else { throw WorldError.invalidScene }
            }
        }
        let cityStart = d.draws.count
        let metroBuildings = UrbanFabric.emit(region,terrain,roads:builder.roads,addresses:builder.addresses,
                                          to:&bytes,directory:&d)
        // Plant after accepting the city. Fixed-town reservations are
        // already in clear. Include metropolitan sports fields and stations.
        for park in d.publicSpaces + d.facilities.map(\.pad) where park.town==nil {
            for x in stride(from:-park.width/2,through:park.width/2,by:14) {
                for z in stride(from:-park.depth/2,through:park.depth/2,by:14) {
                    clear.reserve(park.point(x,z),18)
                }
            }
        }
        if procedural {
            var mask = PlantingMask()
            mask.protect(d.draws,bytes)
            let before = d.draws.count
            EnergySites.emit(region,terrain,mask:mask,clear:&clear,to:&bytes,directory:&d)
            let coast = Waterfront.emit(region,terrain,clear:&clear,to:&bytes,directory:&d)
            d.waterfront = coast
            mask.protect(Array(d.draws.dropFirst(before)),bytes)
            UrbanGroves.plant(region,terrain,clear,mask:mask,to:&bytes,directory:&d)
        }
        _ = Woodlands.plant(map:terrain,clear:clear,to:&bytes,directory:&d)
        let first = procedural ? RoadsideTrees.fit(&d.draws,cityStart:cityStart,bytes:&bytes) : cityStart
        // Woodland batches have nil skyline and stay outside the city atlas.
        FarCity.bake(from:first,bytes:&bytes,directory:&d)
        terrain.write(to:&bytes,directory:&d)
        d.bytes = bytes.count
        let report = procedural ? WorldValidation.inspect(region,terrain,roads:builder.roads,
            addresses:builder.addresses,directory:d,bytes:bytes,plots:builder.buildingsByLot) : WorldValidation()
        return Self(column:region,operations:operations,directory:d,bytes:bytes,validation:report,
                    buildings:builder.buildings+metroBuildings,metroBuildings:metroBuildings,repairs:repairs)
    }
}

struct CruiseTile {
    let column: CruiseColumn
    let operations: EstuaryAirport?
    let directory: Directory
    let buffer: MTLBuffer
    let buildings: Int
    let generationTime: TimeInterval
    let metroBuildings: Int

    let validation: WorldValidation
    let repairs: [String]

    init(_ key: Int, row: Int = 0, scene: EstuaryScene, procedural: Bool = false, hostAirportTraffic:Bool = false) throws {
        let start = ProcessInfo.processInfo.systemUptime
        let bake = try CruiseBake(key,row:row,directory:scene.directory,procedural:procedural,hostAirportTraffic:hostAirportTraffic)
        let bytes = bake.bytes
        guard let gpu = bytes.withUnsafeBytes({ raw in
            scene.buffer.device.makeBuffer(bytes:raw.baseAddress!,length:raw.count,options:.storageModeShared)
        }) else { throw WorldError.allocationFailed }
        gpu.label = "Cruise \(key), \(row)"
        buffer = gpu
        column = bake.column
        operations = bake.operations
        validation = bake.validation
        repairs = bake.repairs
        buildings = bake.buildings
        metroBuildings = bake.metroBuildings
        directory = bake.directory
        generationTime = ProcessInfo.processInfo.systemUptime-start
    }
}

/// A bounded moving window. Build nearby squares in order of arrival and
/// release CPU references on eviction. Submitted commands retain their buffers.
public final class EstuaryCruise {
    private let worker = DispatchQueue(label:"Estuary.Cruise",qos:.userInitiated)
    private let lock = NSLock()
    let scene: EstuaryScene
    private var tiles = [RegionIndex:CruiseTile]()
    private var wanted = [RegionIndex]()
    private var building = false
    private var failure: (RegionIndex,Error)?
    private var released = 0

    public enum Generation { case procedural, reference }
    public let generation: Generation
    public let hostAirportTraffic: Bool
    public init(scene: EstuaryScene, generation: Generation = .procedural, hostAirportTraffic: Bool = false) {
        self.hostAirportTraffic = hostAirportTraffic
        self.scene = scene
        self.generation = generation
    }

    static let horizon = 13800.0
    static func index(_ p: Point) -> RegionIndex {
        let q = p/CruiseColumn.width+0.5
        return RegionIndex(Int(floor(q.x)),Int(floor(q.y)))
    }

    /// Euclidean distance to a tile's rectangle, including diagonal corners.
    static func distance(_ key: RegionIndex, _ p: Point) -> Double {
        let c = Point(Double(key.x),Double(key.y))*CruiseColumn.width
        let delta = simd_max(simd_abs(p-c)-CruiseColumn.width/2,Point.zero)
        return simd_length(delta)
    }

    private static func check(_ p: Point,_ v: Point) throws {
        guard p.x.isFinite && p.y.isFinite && v.x.isFinite && v.y.isFinite &&
              max(abs(p.x),abs(p.y))<=1e12 && max(abs(v.x),abs(v.y))<=1e6
        else { throw WorldError.invalidScene }
    }

    /// Keep the old straight-track contract for existing east-only hosts.
    public func prefetch(east: Double, velocity: Double = 250) throws {
        try Self.check(Point(east,0),Point(velocity,0))
        let k = Self.index(Point(east,0)), ahead = RegionIndex(velocity<0 ? -1:1,0)
        try request([k,k &+ ahead,k &- ahead])
    }

    /// Coordinates in metres and velocity in m/s, both east, south.
    /// A guard band covers a turn even when the prediction was wrong.
    public func prefetch(east: Double, south: Double, velocity: SIMD2<Double> = .zero) throws {
        let p = Point(east,south)
        try Self.check(p,velocity)
        let current = Self.index(p)
        let lead = p+velocity*min(22,12000/max(1,simd_length(velocity)))
        var priorities = [(RegionIndex,Double)]()
        for z in -1...1 {
            for x in -1...1 {
                let k = current &+ RegionIndex(x,z)
                let d = Self.distance(k,p), ahead = Self.distance(k,lead)
                if d <= Self.horizon+3400 || ahead <= Self.horizon+1800 {
                    let score = k==current ? -1:d<=Self.horizon ? d:Self.horizon+min(ahead,d+3000)
                    priorities.append((k,score))
                }
            }
        }
        try request(priorities.sorted { $0.1<$1.1 }.map(\.0))
    }

    private func request(_ keys: [RegionIndex]) throws {
        lock.lock()
        defer { lock.unlock() }
        if let (bad,error) = failure {
            failure = nil
            wanted.removeAll()
            if keys.contains(bad) { throw error }
        }
        if keys == wanted { return }
        wanted = keys
        let previous = tiles.count
        tiles = tiles.filter { keys.contains($0.key) }
        released += previous-tiles.count
        if !building && tiles.count<keys.count {
            building = true
            worker.async { [weak self] in self?.fill() }
        }
    }

    /// Suspend generation when switching to the high-altitude renderer.
    /// Already submitted frames retain what they need. The current bake,
    /// if any, can finish but is no longer admitted to the cache.
    public func suspend() {
        lock.lock()
        defer { lock.unlock() }
        wanted.removeAll()
        released += tiles.count
        tiles.removeAll()
        failure = nil
    }

    private func fill() {
        while true {
            lock.lock()
            guard let k = wanted.first(where:{tiles[$0]==nil}) else {
                building = false
                lock.unlock()
                return
            }
            lock.unlock()
            do {
                let tile = try autoreleasepool { try CruiseTile(k.x,row:k.y,scene:scene,procedural:generation == .procedural,hostAirportTraffic:hostAirportTraffic) }
                lock.lock()
                if wanted.contains(k) { tiles[k] = tile }
                lock.unlock()
            } catch {
                lock.lock()
                if !wanted.contains(k) { lock.unlock(); continue }
                failure = (k,error)
                building = false
                lock.unlock()
                return
            }
        }
    }

    private func waitUntilReady() throws {
        worker.sync {}
        lock.lock()
        defer { lock.unlock() }
        if let (_,error) = failure { throw error }
    }

    /// Synchronous preparation is for offline captures or loading screens.
    public func prepare(east: Double) throws {
        try prefetch(east:east)
        try waitUntilReady()
    }

    public func prepare(east: Double, south: Double, velocity: SIMD2<Double> = .zero) throws {
        try prefetch(east:east,south:south,velocity:velocity)
        try waitUntilReady()
    }

    func snapshot() -> [CruiseTile] {
        lock.lock()
        defer { lock.unlock() }
        return wanted.compactMap { tiles[$0] }
    }

    func visible(at p: Point) -> [CruiseTile]? {
        let c = Self.index(p)
        lock.lock()
        defer { lock.unlock() }
        var visible = [CruiseTile]()
        for z in -1...1 {
            for x in -1...1 {
                let k = c &+ RegionIndex(x,z)
                if Self.distance(k,p)>Self.horizon { continue }
                guard let tile = tiles[k] else { return nil }
                visible.append(tile)
            }
        }
        return visible
    }

    /// Find a connected path through the currently streamed regional and
    /// metropolitan street centrelines. Coordinates are east/south metres.
    /// Returns nil on gaps, distant endpoints or a trip outside loaded tiles.
    /// This builds an adjacency index on demand. Call off the render thread.
    public func streetRoute(from: SIMD2<Double>, to: SIMD2<Double>,
                            maxSnap: Double = 200) -> [SIMD2<Double>]? {
        let graphs = snapshot().compactMap { tile in
            tile.directory.streetNetwork.map { (origin:tile.column.origin,network:$0) }
        }
        guard let path = StreetNetworkMap.route(from:from,to:to,tiles:graphs),
              let start = path.first, let end = path.last,
              simd_distance(from,start)<=maxSnap, simd_distance(to,end)<=maxSnap else { return nil }
        return path
    }

    public var statistics: (resident:Int, bytes:Int, evicted:Int) {
        lock.lock()
        defer { lock.unlock() }
        return (tiles.count,tiles.values.reduce(0) { $0+$1.buffer.length },released)
    }

    /// Local camera offset from the double-precision aircraft origin.
    /// Heading is clockwise from north. Positive look angle looks right.
    public static func camera(heading: Double, altitude: Float = 3200, lookAngle: Float = -1.17) -> WorldCamera {
        WorldCamera(eye:SIMD3(0,altitude,0),azimuth:Float(heading)+lookAngle,tilt:max(0.68,atan2(altitude,7600)),fov:54)
    }

    public static func camera(east: Double) -> WorldCamera {
        let t = east/6100
        return WorldCamera(eye:SIMD3(0,2480+Float(360*sin(t)),2250+Float(300*sin(t*0.53))),
                           azimuth:0.33+Float(0.15*cos(t)),tilt:0.71,fov:54)
    }
}

extension EstuaryCruise {
    /// Metres above the world datum, or nil until this square is ready.
    public func elevation(east: Double, south: Double) -> Float? {
        let point = Point(east,south)
        guard (try? Self.check(point,.zero)) != nil else { return nil }
        lock.lock()
        let square = tiles[Self.index(point)]
        lock.unlock()
        guard let square else { return nil }
        let p = point-square.column.origin
        let d = square.directory
        let a = (p+CruiseColumn.width/2)/Double(d.step)
        let i = min(d.side-2,Int(a.x)), j = min(d.side-2,Int(a.y))
        let u = Float(a.x-Double(i)), v = Float(a.y-Double(j))
        let h = square.buffer.contents().advanced(by:d.vertices).assumingMemoryBound(to:Float.self)
        let k = (j*d.side+i)*7+1, row = d.side*7
        if u+v<=1 { return h[k]*(1-u-v)+h[k+7]*u+h[k+row]*v }
        return h[k+row+7]*(u+v-1)+h[k+7]*(1-v)+h[k+row]*(1-u)
    }
}

extension MetroScale {
    static func destinations(seed: UInt32) -> [MetroScale] {
        var found = [Int:MetroScale]()
        for radius in 0...32 {
            for x in -radius...radius {
                for z in -radius...radius where max(abs(x),abs(z))==radius {
                    let m = MetroScale(seed:seed,around:Point(Double(x),Double(z))*span)
                    if found[m.profile]==nil { found[m.profile] = m }
                    if found.count==9 { return found.values.sorted { $0.profile<$1.profile } }
                }
            }
        }
        return found.values.sorted { $0.profile<$1.profile }
    }
}
