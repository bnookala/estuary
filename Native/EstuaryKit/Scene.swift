import Foundation
import Metal
import simd

enum WorldError: Error {
    case invalidScene, deviceUnavailable, allocationFailed, renderFailed
}

public struct WorldCamera {
    public var eye: SIMD3<Float>
    public var azimuth, tilt, fov: Float

    public init(eye: SIMD3<Float>, azimuth: Float, tilt: Float, fov: Float) {
        self.eye = eye
        self.azimuth = azimuth
        self.tilt = tilt
        self.fov = fov
    }
    init(_ v: [Float]) {
        eye = SIMD3(v[0], v[1], v[2])
        azimuth = v[3]
        tilt = v[4]
        fov = v[5]
    }
    var forward: SIMD3<Float> {
        SIMD3(sin(azimuth) * cos(tilt), -sin(tilt), -cos(azimuth) * cos(tilt))
    }
    var right: SIMD3<Float> { SIMD3(cos(azimuth), 0, sin(azimuth)) }
}

struct Directory: Decodable {
    struct Slice: Decodable { let offset, count: Int }
    struct Stop: Decodable {
        let name, geo, family: String
        let x, y, z, grade, w, d: Double
        let i: Int
        var camera: [Float]
        var relief: StreetRelief? = nil
        enum CodingKeys: CodingKey { case name, geo, family, x, y, z, grade, w, d, i, camera }
    }
    struct Patch: Decodable {
        let x, z: Float
        let start, len: Int
    }
    struct Batch: Decodable {
        let x, z: Float
        let mesh: String
        let level, offset, count: Int
        let global: Bool
        var skyline: Bool? = nil
        // Extra horizontal extent beyond the standard 720 m culling prism.
        // Airport paving can span multiple bins in either direction.
        var overhang: Float? = nil
    }
    struct Track: Decodable {
        let mesh: String
        let tint, offset, count: Int
        let w, h, d, period: Float
        // A car's position belongs to one tile at a time. Timed segments
        // include the shared endpoint to interpolate the last second.
        var departure: Float? = nil
        // An airport turnaround enters on final and disappears after
        // climbing out. Never interpolate across the off-field interval.
        var flightStart: Float? = nil
        func playback(_ seconds: Float) -> (time:Float,period:Float)? {
            if let flightStart {
                let relative = seconds-flightStart
                let tick = (relative-floor(relative/period)*period)*2
                return tick < Float(count-1) ? (tick,Float(count)):nil
            }
            guard let departure else { return (seconds,period) }
            let relative = seconds-departure
            let t = relative-floor(relative/period)*period
            return t < Float(count-1) ? (t,Float(count)):nil
        }
    }
    let version: Int
    var land: Int
    var seed, bytes: Int
    let phase: Double
    var development: PortPlan?
    let gates: [[Double]]
    var side = 1153, vertices = 0, vertexCount = 0, indices = 0, indexCount = 0
    var step: Float = 48
    let crossingTime: Float
    var meshes: [String: Slice]
    var patches: [Patch] = []
    var farCity: FarCity? = nil
    var regionalRail: RegionalRail? = nil
    var metroRail: MetroRail? = nil
    var traffic: RoadTraffic? = nil
    var streetNetwork: StreetNetworkMap? = nil
    var waterfront: Waterfront.Summary? = nil
    var inlandWater: InlandWater? = nil
    var publicSpaces = [PublicSpace]()
    var facilities = [FacilitySite]()
    var turbines = [WindSite]()
    var barrages = [BarrageSurvey]()
    var draws: [Batch]
    var tracks: [Track]
    var stops: [Stop]
    let channel: [Float]
    var tour = Slice(offset:0,count:0)
    let city: Slice
    enum CodingKeys: CodingKey {
        case version, seed, land, phase, gates, development, bytes, crossingTime, meshes, draws, tracks, stops, channel, city
    }

    func validate(length: Int) throws {
        func fits(_ offset: Int, _ count: Int, _ stride: Int) -> Bool {
            offset >= 0 && offset % 256 == 0 && offset < length &&
                count > 0 && count <= (length - offset) / stride
        }
        guard version == 1, bytes == length, (2...8192).contains(side),
              step > 0, side * side == vertexCount, !stops.isEmpty, channel.count == 6,
              stops.allSatisfy({ $0.camera.count == 6 }),
              fits(vertices, vertexCount, 28), fits(indices, indexCount, 4), fits(land, 1, 64),
              fits(tour.offset, tour.count, 24), fits(city.offset, city.count, 24),
              meshes.values.allSatisfy({ fits($0.offset, $0.count, 28) }),
              patches.allSatisfy({ $0.start >= 0 && $0.len > 0 && $0.start <= indexCount - $0.len }),
              draws.allSatisfy({ fits($0.offset, $0.count, 64) && meshes[$0.mesh] != nil && (0...3).contains($0.level) }),
              tracks.allSatisfy({ fits($0.offset, $0.count, 16) && meshes[$0.mesh] != nil && $0.period > 0 })
        else { throw WorldError.invalidScene }
    }
}

extension Directory {
    static func load(url: URL, seed: UInt32) throws -> (Directory,Data,Int) {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        guard data.count >= 8, data.prefix(4) == Data("ESK1".utf8) else { throw WorldError.invalidScene }
        let end = 8 + data.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset: 4, as: UInt32.self)) }
        let offset = (end + 255) & ~255
        guard offset <= data.count else { throw WorldError.invalidScene }
        var dir = try JSONDecoder().decode(Directory.self, from: data[8..<end])
        guard dir.version == 1, dir.bytes == data.count-offset, dir.bytes % 256 == 0,
              dir.stops.count == 13, dir.gates.count == 3, dir.gates.allSatisfy({ $0.count == 2 }),
              dir.stops.enumerated().allSatisfy({ $0.offset == $0.element.i && $0.element.camera.count == 6 })
            else { throw WorldError.invalidScene }
        dir.seed = Int(seed)
        return (dir,data,offset)
    }

    /// Retain the reusable mesh library and the terrain material only.
    /// There are no preplaced roads, buildings, camera paths or port batches
    /// in this GPU buffer. Terrain and instances are owned by streamed tiles.
    static func cruiseAssets(url: URL, seed: UInt32) throws -> (Directory,Data) {
        let (asset,source,offset) = try load(url:url,seed:seed)
        var dir = asset
        var bytes = Data()
        func copy(_ start:Int,_ count:Int,_ stride:Int) throws -> Int {
            guard start>=0, start<=asset.bytes, count>0, count<=(asset.bytes-start)/stride else {
                throw WorldError.invalidScene
            }
            let at = bytes.count
            bytes.append(source[(offset+start)..<(offset+start+count*stride)])
            bytes.append(contentsOf:repeatElement(UInt8(0),count:(256-bytes.count%256)%256))
            return at
        }
        dir.land = try copy(asset.land,1,64)
        for name in asset.meshes.keys.sorted() {
            let mesh = asset.meshes[name]!
            dir.meshes[name] = .init(offset:try copy(mesh.offset,mesh.count,28),count:mesh.count)
        }
        AirportPlan.installMeshes(to:&bytes,directory:&dir)
        RegionalRail.installMeshes(to:&bytes,directory:&dir)
        UrbanFabric.installMeshes(to:&bytes,directory:&dir)
        StreetLighting.installMeshes(to:&bytes,directory:&dir)
        TrafficJunctions.installMeshes(to:&bytes,directory:&dir)
        TrafficVehicle.installMeshes(to:&bytes,directory:&dir)
        SiteModel.installRoofMeshes(to:&bytes,directory:&dir)
        SiteModel.installFacadeMeshes(to:&bytes,directory:&dir)
        SiteModel.installWindMeshes(to:&bytes,directory:&dir)
        Waterfront.installMeshes(to:&bytes,directory:&dir)
        let fir = Woodlands.firMesh()
        dir.meshes["conifer"] = .init(offset:bytes.store(fir),count:fir.count/7)
        dir.development = nil
        dir.draws = []
        dir.tracks = []
        dir.bytes = bytes.count
        return (dir,bytes)
    }
}

// Scene creation is CPU work. The host may prepare a seed on a worker queue.
public final class EstuaryScene {
    let directory: Directory
    let buffer: MTLBuffer

    public let profiles: [String:SettlementProfile]
    public let forestTreeCount: Int
    let referenceAirport: AirportPlan?
    public var cruiseOnly: Bool { referenceAirport == nil }
    let creeks: [Creek]
    let roads: [RoadEdge]
    let addresses: [Address]
    let buildingsByLot: [BuildingPlan]
    var parcels: [Parcel] { buildingsByLot.map(\.lot) }
    public let regionalBuildingCount, regionalStreetCount: Int
    public var seed: Int { directory.seed }
    public var destinations: [String] { cruiseOnly ? [] : directory.stops.map(\.name) }
    public var duration: Float { Float(directory.tour.count) / 10 }
    public func overlook(at index: Int) -> WorldCamera? {
        guard !cruiseOnly, directory.stops.indices.contains(index) else { return nil }
        return WorldCamera(directory.stops[index].camera)
    }
    /// Start a procedural flight without constructing the reference world.
    public convenience init(device: MTLDevice, cruiseAssets url: URL, seed: UInt32) throws {
        try self.init(device:device,cruiseAssets:url,seed:seed,models:nil)
    }

    init(device: MTLDevice, cruiseAssets url: URL, seed: UInt32,models:CivicBatch?) throws {
        var (dir,bytes) = try Directory.cruiseAssets(url:url,seed:seed)
        models?.write(to:&bytes,directory:&dir)
        dir.bytes = bytes.count
        directory = dir
        referenceAirport = nil
        profiles = [:]
        forestTreeCount = 0
        creeks = []
        roads = []
        addresses = []
        buildingsByLot = []
        regionalBuildingCount = 0
        regionalStreetCount = 0
        guard let gpu = bytes.withUnsafeBytes({ raw in
            device.makeBuffer(bytes:raw.baseAddress!,length:raw.count,options:.storageModeShared)
        }) else { throw WorldError.allocationFailed }
        buffer = gpu
    }

    public init(device: MTLDevice, url: URL, seed: UInt32 = 1847, profiles overrides: [String:SettlementProfile] = [:]) throws {
        let (asset,data,offset) = try Directory.load(url:url,seed:seed)
        var dir = asset
        var bytes = data.subdata(in:offset..<data.count)
        bytes.reserveCapacity(84_000_000)
        let map = Landscape(directory:dir)
        guard let field = map.airport else { throw WorldError.invalidScene }
        referenceAirport = field
        AirportPlan.installMeshes(to:&bytes,directory:&dir)
        RegionalRail.installMeshes(to:&bytes,directory:&dir)
        UrbanFabric.installMeshes(to:&bytes,directory:&dir)
        StreetLighting.installMeshes(to:&bytes,directory:&dir)
        TrafficJunctions.installMeshes(to:&bytes,directory:&dir)
        TrafficVehicle.installMeshes(to:&bytes,directory:&dir)
        SiteModel.installRoofMeshes(to:&bytes,directory:&dir)
        SiteModel.installFacadeMeshes(to:&bytes,directory:&dir)
        SiteModel.installWindMeshes(to:&bytes,directory:&dir)
        Waterfront.installMeshes(to:&bytes,directory:&dir)
        profiles = Dictionary(uniqueKeysWithValues:dir.stops.map { site in
            let defaults = SettlementProfile.defaults(site,seed:seed)
            return (site.name,site.i==0 ? defaults:overrides[site.name] ?? defaults)
        })
        let port = try PortGround(directory:dir,data:bytes)
        let builder = Settlements(map:map,profiles:profiles,port:port)
        try builder.generate(to:&bytes,directory:&dir)
        field.emit(to:&bytes,directory:&dir)
        map.write(to:&bytes,directory:&dir)
        forestTreeCount = builder.forestCount
        creeks = map.creeks
        roads = builder.roads
        addresses = builder.addresses
        buildingsByLot = builder.buildingsByLot
        regionalBuildingCount = builder.buildings
        regionalStreetCount = builder.streets
        dir.bytes = bytes.count
        try dir.validate(length: bytes.count)
        buffer = try bytes.withUnsafeBytes { raw in
            let payload = raw.baseAddress!
            let indices = payload.advanced(by: dir.indices).assumingMemoryBound(to: UInt32.self)
            for i in 0..<dir.indexCount where indices[i] >= UInt32(dir.vertexCount) {
                throw WorldError.invalidScene
            }
            guard let b = device.makeBuffer(bytes: payload, length: dir.bytes, options: .storageModeShared)
                else { throw WorldError.allocationFailed }
            return b
        }
        directory = dir
    }

    public func ground(x: Float, z: Float) -> Float {
        if cruiseOnly { return Float(WorldGeography(seed:UInt32(seed)).height(Point(Double(x),Double(z)))) }
        let d = directory, n = d.side
        let data = buffer.contents().advanced(by: d.vertices).assumingMemoryBound(to: Float.self)
        func sample(_ x: Int, _ z: Int) -> Float { data[(x + z * n) * 7 + 1] }
        func coord(_ x: Float) -> Float { min(Float(n - 1), max(0, x / d.step + Float(n - 1) / 2)) }
        let a = coord(x), b = coord(z)
        let i = min(n - 2, Int(a)), j = min(n - 2, Int(b)), u = a - Float(i), v = b - Float(j)
        let q = sample(i+1,j), r = sample(i,j+1)
        if u + v <= 1 { return sample(i,j) * (1-u-v) + q*u + r*v }
        return sample(i+1,j+1) * (u+v-1) + q*(1-v) + r*(1-u)
    }

    // Interpolate across the yaw branch cut as well as the loop boundary.
    func sample(offset: Int, count: Int, time: Float, period: Float, stride: Int, source: MTLBuffer? = nil) -> [Float] {
        let p = (source ?? buffer).contents().advanced(by: offset).assumingMemoryBound(to: Float.self)
        let pos = (time / period - floor(time / period)) * Float(count)
        let a = Int(pos) % count, b = (a + 1) % count, f = pos - floor(pos)
        return (0..<stride).map { j in
            let v = p[a*stride+j], delta = p[b*stride+j] - v
            // A through train owns paired samples on opposite sides of
            // its square. Complete its last metre on the outgoing tangent.
            if stride==4 && source != nil && p[a*4]-p[b*4]>32700 {
                return j==0 ? v+f*(Float(CruiseColumn.width)+delta):v
            }
            // A vehicle wrapping back to the approach must not fly across the river.
            if stride == 4 && (abs(p[a*stride] - p[b*stride]) > 100 || abs(p[a*stride+2] - p[b*stride+2]) > 100) { return v }
            return v + f * (j == 3 ? atan2(sin(delta),cos(delta)) : delta)
        }
    }

    /// Eastbound window view of the forest and north fork above Col du Lys.
    public func creekCamera(seconds: Float) -> WorldCamera {
        if cruiseOnly { return EstuaryCruise.camera(heading:0) }
        let creek = creeks[4]
        let t = max(0,min(1,Double(seconds)/42))
        let run = 365.0 + 4090*t
        let center = creek.point(run)
        let ahead = creek.point(run+385)
        let p = Point(center.x,0.22*center.y+0.78*creek.origin.y-95)
        let bearing = Double.pi/2+0.33+0.12*sin(t*6.28)+0.14*(ahead.y-center.y)/170
        let h = 155+92*sin(.pi*t)+95*t
        var altitude = creek.level(run)+h
        for j in -4...6 {
            let y = ground(x:Float(p.x)+Float(20*j),z:Float(p.y))
            altitude = max(altitude,Double(y)+85-Double(abs(j))*4)
        }
        return WorldCamera(eye:SIMD3(Float(p.x),Float(altitude),Float(p.y)),azimuth:Float(bearing),
                           tilt:Float(0.43+0.12*t),fov:55)
    }

    public func camera(seconds: Float, city: Bool = false) -> WorldCamera {
        if cruiseOnly { return EstuaryCruise.camera(heading:0) }
        let path = city ? directory.city : directory.tour
        return WorldCamera(sample(offset: path.offset, count: path.count, time: seconds,
                                  period: Float(path.count) / 10, stride: 6))
    }
}

#if SWIFT_PACKAGE
public extension EstuaryScene {
    convenience init(device: MTLDevice, cruiseSeed: UInt32) throws {
        guard let asset = Bundle.module.url(forResource:"Port",withExtension:"esk",subdirectory:"Assets") else {
            throw WorldError.invalidScene
        }
        try self.init(device:device,cruiseAssets:asset,seed:cruiseSeed)
    }
    convenience init(device: MTLDevice, seed: UInt32 = 1847, profiles: [String:SettlementProfile] = [:]) throws {
        guard let asset = Bundle.module.url(forResource:"Port",withExtension:"esk",subdirectory:"Assets") else {
            throw WorldError.invalidScene
        }
        try self.init(device:device,url:asset,seed:seed,profiles:profiles)
    }
}
public extension EstuaryRenderer {
    convenience init(scene: EstuaryScene, format: MTLPixelFormat = .bgra8Unorm,
                     cityDetail: EstuaryCityDetail = .automatic) throws {
        guard let shader = Bundle.module.url(forResource:"World",withExtension:"metal",subdirectory:"Assets") else {
            throw WorldError.invalidScene
        }
        try self.init(scene:scene,shader:shader,format:format,cityDetail:cityDetail)
    }
}
#endif
