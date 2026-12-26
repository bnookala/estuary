import Foundation
import Metal
import simd

/// One independent square of the east-west cruise corridor. The world coordinate
/// is Double. All vertex positions and instance origins stay local to the square.
struct CruiseColumn {
    static let width = 32768.0
    let key: Int
    let seed: UInt32
    let towns: [Int]
    var east: Double { Double(key)*Self.width }

    init(_ key: Int, directory d: inout Directory) {
        self.key = key
        // Mix both halves of the signed coordinate so flying west and
        // revisiting an evicted square have the same cost and result.
        var state = UInt64(bitPattern:Int64(key)) ^ UInt64(d.seed)
        func bits() -> UInt32 {
            state &+= 0x9e3779b97f4a7c15
            var h = state
            h = (h ^ (h >> 30)) &* 0xbf58476d1ce4e5b9
            h = (h ^ (h >> 27)) &* 0x94d049bb133111eb
            return UInt32(truncatingIfNeeded:h ^ (h >> 31))
        }
        seed = bits()
        // The harbour islands require a ferry connection. This through
        // route uses only settlements with two independent road gateways.
        var templates = d.stops.indices.filter { $0 != 0 && d.stops[$0].geo != "islands" }
        let count = bits()%5 == 0 ? 1:2
        var indices = [Int]()
        for j in 0..<count {
            let i = templates.remove(at:Int(bits())%templates.count)
            let site = d.stops[i]
            let x = (count==1 ? 0.0:j==0 ? -7950:7950)+Double(bits()%5201)-2600
            let z = Double(bits()%2701)-1350
            d.stops[i] = .init(name:site.name,geo:site.geo,family:site.family,x:x,y:site.y,z:z,
                               grade:site.grade,w:site.w,d:site.d,i:i,camera:site.camera)
            indices.append(i)
        }
        towns = indices
        d.side = 513
        d.step = 64
        d.tracks = []
        d.draws = []
        d.patches = []
    }
}

struct CruiseTile {
    let column: CruiseColumn
    let directory: Directory
    let buffer: MTLBuffer
    let buildings: Int
    let generationTime: TimeInterval

    init(_ key: Int, scene: EstuaryScene) throws {
        let start = ProcessInfo.processInfo.systemUptime
        var d = scene.directory
        let region = CruiseColumn(key,directory:&d)
        let terrain = Landscape(directory:d,cruise:region)
        let profiles = Dictionary(uniqueKeysWithValues:terrain.activeSites.map {
            ($0.name,SettlementProfile.defaults($0,seed:region.seed))
        })
        let builder = Settlements(map:terrain,profiles:profiles)
        var bytes = Data()
        bytes.reserveCapacity(18_000_000)
        try builder.corridor(region,to:&bytes,directory:&d)
        terrain.write(to:&bytes,directory:&d)
        guard let gpu = bytes.withUnsafeBytes({ raw in
            scene.buffer.device.makeBuffer(bytes:raw.baseAddress!,length:raw.count,options:.storageModeShared)
        }) else { throw WorldError.allocationFailed }
        gpu.label = "Cruise \(key)"
        buffer = gpu
        column = region
        buildings = builder.buildings
        directory = d
        generationTime = ProcessInfo.processInfo.systemUptime-start
    }
}

/// A three-square moving window. The serial worker never writes live Metal
/// buffers. Dropping an entry leaves only the references held by in-flight frames.
public final class EstuaryCruise {
    private let worker = DispatchQueue(label:"Estuary.Cruise",qos:.userInitiated)
    private let lock = NSLock()
    let scene: EstuaryScene
    private var tiles = [Int:CruiseTile]()
    private var wanted = [Int]()
    private var building = false
    private var failure: Error?
    private var released = 0

    public init(scene: EstuaryScene) { self.scene = scene }

    /// Prepare the current column and both neighbours, favouring the
    /// direction of travel. At 250 m/s one full column lasts 131 seconds.
    public func prefetch(east: Double, velocity: Double = 250) throws {
        guard east.isFinite, abs(east)<=1e12 else { throw WorldError.invalidScene }
        let k = Int(floor(east/CruiseColumn.width+0.5))
        let sign = velocity<0 ? -1:1
        let keys = [k,k+sign,k-sign]
        lock.lock()
        defer { lock.unlock() }
        if let error = failure { throw error }
        if keys == wanted { return }
        wanted = keys
        let previous = tiles.count
        tiles = tiles.filter { keys.contains($0.key) }
        released += previous-tiles.count
        if !building {
            building = true
            worker.async { [weak self] in self?.fill() }
        }
    }

    private func fill() {
        while true {
            lock.lock()
            guard let key = wanted.first(where:{tiles[$0]==nil}) else {
                building = false
                lock.unlock()
                return
            }
            lock.unlock()
            do {
                let tile = try autoreleasepool { try CruiseTile(key,scene:scene) }
                lock.lock()
                if wanted.contains(key) { tiles[key] = tile }
                lock.unlock()
            } catch {
                lock.lock()
                failure = error
                building = false
                lock.unlock()
                return
            }
        }
    }

    /// Only for offline capture, tests or launch on a background queue.
    public func prepare(east: Double) throws {
        try prefetch(east:east)
        worker.sync {}
        lock.lock()
        defer { lock.unlock() }
        if let error = failure { throw error }
    }

    func snapshot() -> [CruiseTile] {
        lock.lock()
        defer { lock.unlock() }
        return wanted.compactMap { tiles[$0] }
    }

    public var statistics: (resident:Int, bytes:Int, evicted:Int) {
        lock.lock()
        defer { lock.unlock() }
        return (tiles.count,tiles.values.reduce(0) { $0+$1.buffer.length },released)
    }

    public static func camera(east: Double) -> WorldCamera {
        let t = east/6100
        return WorldCamera(eye:SIMD3(0,2480+Float(360*sin(t)),2270+Float(360*sin(t*0.53))),
                           azimuth:0.33+Float(0.15*cos(t)),tilt:0.71,fov:54)
    }
}
