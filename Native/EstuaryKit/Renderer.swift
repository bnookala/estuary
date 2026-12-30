import Metal
import simd
import Foundation

private typealias Vector = SIMD4<Float>
private struct Uniforms {
    var eye, right, up, forward, shadow, pattern: Vector
    var lighting: EstuaryLighting.Uniforms
    var atlas: Vector = .zero
    var cityLOD: Vector = .zero   // mapped geometry ramp, optional mesh tier ramp
    var turf = AirportTurf()
}
private struct Instance {
    var origin, size, color, skew: Vector
}

/// Encodes into a caller-supplied command buffer and render target. The host
/// owns the drawable, clock and camera so the renderer can run without AppKit.
public final class EstuaryRenderer {
    public let scene: EstuaryScene
    /// Change on the render thread. Atmosphere can be supplied by a host
    /// compositing the lit RGB surface with its own sky, weather and haze.
    public var lighting: EstuaryLighting = .daylight
    public var rendersAtmosphere = true
    /// Fraction of scheduled metropolitan street traffic to display (0...1).
    public var trafficDensity: Float = 1
    /// Change between frames on the render thread. Full detail can be expensive
    /// in dense cities. It does not change which tiles the stream retains.
    public var cityDetail: EstuaryCityDetail
    private let sky, material, shadow: MTLRenderPipelineState
    private let airportGrain: MTLTexture
    private let depth: MTLDepthStencilState
    private let shadowLock = NSLock()
    private var cachedShadowMap: MTLTexture?

    // Optional benchmark counters for submitted instance batches. Colour
    // categories overlap. Exclude terrain, inland water and moving actors.
    struct DrawStatistics {
        struct Count {
            var groups = 0, instances = 0
            mutating func add(_ n: Int) { groups += 1; instances += n }
        }
        var colour = Count(), shadows = Count(), ordinary = Count(), skyline = Count()
        var forest = Count(), residences = Count(), level0 = Count(), detail = Count(), global = Count()
        var roadVehicles = 0
        var shadowBytes = 0
        var shadowStrength: Float = 1

        mutating func record(_ g: Directory.Batch, sun: Bool, inAtlas: Bool) {
            if sun { shadows.add(g.count); return }
            colour.add(g.count)
            if inAtlas { ordinary.add(g.count) }
            if g.skyline == true { skyline.add(g.count) }
            if g.mesh == "conifer" { forest.add(g.count) }
            if g.mesh == "residence" { residences.add(g.count) }
            if g.level == 0 { level0.add(g.count) } else { detail.add(g.count) }
            if g.global { global.add(g.count) }
        }
    }
    var collectDrawStatistics = false
    private(set) var lastDrawStatistics = DrawStatistics()

    public init(scene: EstuaryScene, shader: URL, format: MTLPixelFormat = .bgra8Unorm,
                cityDetail: EstuaryCityDetail = .automatic) throws {
        self.cityDetail = cityDetail
        self.scene = scene
        let device = scene.buffer.device
        let library = try device.makeLibrary(source: String(contentsOf: shader, encoding: .utf8), options: nil)
        func pipeline(_ vertex: String, _ fragment: String?) throws -> MTLRenderPipelineState {
            let desc = MTLRenderPipelineDescriptor()
            desc.vertexFunction = library.makeFunction(name: vertex)
            if let fragment {
                desc.fragmentFunction = library.makeFunction(name: fragment)
                desc.colorAttachments[0].pixelFormat = format
            }
            desc.depthAttachmentPixelFormat = .depth32Float
            return try device.makeRenderPipelineState(descriptor: desc)
        }
        sky = try pipeline("skyVS","skyFS")
        material = try pipeline("worldVS","worldFS")
        airportGrain = try AirportGrain.make(device:device)
        shadow = try pipeline("sunVS",nil)
        let descriptor = MTLDepthStencilDescriptor()
        descriptor.depthCompareFunction = .lessEqual
        descriptor.isDepthWriteEnabled = true
        guard let d = device.makeDepthStencilState(descriptor: descriptor) else { throw WorldError.allocationFailed }
        depth = d
    }

    // The local sun camera follows at most 1.9 km along the view ray.
    // Fade out its ground shadows before entering the high cruise band.
    static func cruiseShadowStrength(altitude: Float) -> Float {
        Float(fade(6000,4500,Double(altitude)))
    }

    func releaseShadowMap() {
        shadowLock.lock()
        cachedShadowMap = nil
        shadowLock.unlock()
    }

    private func shadowTexture(needed: Bool) throws -> MTLTexture? {
        shadowLock.lock()
        defer { shadowLock.unlock() }
        // Previously submitted command buffers retain their own resources.
        guard needed else { cachedShadowMap = nil; return nil }
        if let cachedShadowMap { return cachedShadowMap }
        let tex = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float,
                            width: 3072, height: 3072, mipmapped: false)
        tex.usage = [.renderTarget,.shaderRead]
        tex.storageMode = .private
        guard let map = scene.buffer.device.makeTexture(descriptor:tex) else { throw WorldError.allocationFailed }
        cachedShadowMap = map
        return map
    }

    public func encode(command: MTLCommandBuffer, target: MTLRenderPassDescriptor,
                camera: WorldCamera, seconds: Float) throws {
        guard !scene.cruiseOnly || !scene.directory.draws.isEmpty else { throw WorldError.invalidScene }
        try render(command,target,camera,seconds,[],.zero)
    }

    /// Return false at cold start or after a long jump until the complete
    /// visible area is ready. In that case the host keeps the last drawable.
    public func encodeCruise(_ stream: EstuaryCruise, command: MTLCommandBuffer,
                             target: MTLRenderPassDescriptor, east: Double, seconds: Float,
                             velocity: Double = 250, camera: WorldCamera? = nil) throws -> Bool {
        guard stream.scene === scene else { throw WorldError.invalidScene }
        let view = camera ?? EstuaryCruise.camera(east:east)
        let position = east+Double(view.eye.x)
        try stream.prefetch(east:position,velocity:velocity)
        let tiles = stream.snapshot().filter { abs($0.column.east-position)<CruiseColumn.width/2+13800 }
        let reach = CruiseColumn.width/2
        guard tiles.contains(where:{abs($0.column.east-(position-13800))<=reach}),
              tiles.contains(where:{abs($0.column.east-(position+13800))<=reach}) else { return false }
        try render(command,target,view,seconds,tiles,Point(east,0))
        return true
    }

    /// A two-axis cruise camera. Subtract the aircraft position in Double
    /// before converting to Metal coordinates. The view contains local offsets.
    public func encodeCruise(_ stream: EstuaryCruise, command: MTLCommandBuffer,
                             target: MTLRenderPassDescriptor, east: Double, south: Double,
                             seconds: Float, velocity: SIMD2<Double> = SIMD2(250,0),
                             camera: WorldCamera? = nil) throws -> Bool {
        guard stream.scene === scene else { throw WorldError.invalidScene }
        let heading = simd_length_squared(velocity)>0 ? atan2(velocity.x,-velocity.y):Double.pi/2
        let view = camera ?? EstuaryCruise.camera(heading:heading)
        let origin = Point(east,south), eye = origin+Point(Double(view.eye.x),Double(view.eye.z))
        try stream.prefetch(east:eye.x,south:eye.y,velocity:velocity)
        guard let tiles = stream.visible(at:eye) else { return false }
        let strength = stream.generation == .procedural ? Self.cruiseShadowStrength(altitude:view.eye.y) : 1
        try render(command,target,view,seconds,tiles,origin,shadowStrength:strength)
        return true
    }

    /// A reference model owns only its instances. Camera moves reuse them
    /// and design changes reuse the scene's geometry, pipelines and sun map.
    struct Exhibit {
        fileprivate let directory: Directory
        fileprivate let instances: MTLBuffer
        fileprivate let radius: Float
    }

    func exhibit(_ kit:CivicBatch, radius:Float,
                 traffic: ((inout Data,inout Directory)->Void)? = nil) throws -> Exhibit {
        var directory = scene.directory, data = Data()
        directory.draws = []
        directory.tracks = []
        traffic?(&data,&directory)
        kit.write(to:&data,directory:&directory)
        guard scene.cruiseOnly, !data.isEmpty,
              directory.tracks.allSatisfy({ directory.meshes[$0.mesh] != nil }),
              directory.draws.allSatisfy({ directory.meshes[$0.mesh] != nil }) else { throw WorldError.invalidScene }
        guard let gpu = data.withUnsafeBytes({ raw in
            scene.buffer.device.makeBuffer(bytes:raw.baseAddress!,length:raw.count,options:.storageModeShared)
        }) else { throw WorldError.allocationFailed }
        return Exhibit(directory:directory,instances:gpu,radius:radius)
    }

    func encode(_ exhibit:Exhibit, command:MTLCommandBuffer,target:MTLRenderPassDescriptor,
                camera:WorldCamera,seconds:Float = 11) throws {
        try render(command,target,camera,seconds,[],.zero,exhibit:exhibit)
    }

    private func render(_ command: MTLCommandBuffer,_ target: MTLRenderPassDescriptor,
                        _ camera: WorldCamera,_ seconds: Float,_ tiles: [CruiseTile],_ origin: Point,
                        exhibit:Exhibit? = nil, shadowStrength:Float = 1) throws {
        guard let color = target.colorAttachments[0].texture else { throw WorldError.renderFailed }
        let lights = lighting.uniforms
        let shadowMap = try shadowTexture(needed:shadowStrength > 0 && lights.direct != .zero)
        var stats = collectDrawStatistics ? DrawStatistics(shadowBytes:shadowMap?.allocatedSize ?? 0,
                                                          shadowStrength:shadowStrength) : nil
        let d = scene.directory, source = scene.buffer
        let eye = camera.eye, look = camera.forward
        let scale = 1 / tan(camera.fov * .pi / 360)
        let aspect = Float(color.width) / Float(color.height)
        let distance = min(1900, max(150, eye.y * 1.32))
        let center = exhibit == nil ? eye + look * distance:.zero
        let radius = exhibit?.radius ?? min(4100, max(480, distance * 1.89))
        // Positive up.w selects the exhibit backdrop. Negative values
        // attenuate local shadows without changing the camera layout.
        var u = Uniforms(eye: Vector(eye, seconds), right: Vector(camera.right * scale / aspect, 0),
                         up: Vector(simd_cross(camera.right,look) * scale,exhibit == nil ? shadowStrength-1:1),
                         forward: Vector(look,0),shadow: Vector(center, radius),pattern: Vector(0,0,1,0),lighting:lights)
        u.lighting.accent.z = rendersAtmosphere ? 1 : 0
        if tiles.isEmpty && exhibit == nil { u.turf = AirportTurf(scene.referenceAirport) }
        // Keep silhouettes at the horizon. Budget small fixtures by
        // projected size, accounting for zoom, resolution and altitude.
        let pixels = Float(color.height)*scale*0.5
        let zoom = min(1.9,max(0.74,pixels/1120))
        let rise = max(0,eye.y-720)
        func range(_ radius: Float) -> Float {
            let slant = radius*zoom
            guard rise<slant else { return 0 }
            return 500+sqrt(slant*slant-rise*rise)
        }
        let detail = cityDetail
        let bands = (0...3).map { detail.band(level:$0) }
        u.cityLOD = Vector(bands[0].x,bands[0].y,0,0)
        let adaptive = bands[0].y > 0
        // The CPU only rejects entire batches. Include the roughly 725 m
        // bin half-diagonal and overhang, then let Metal evaluate each origin.
        let visible = Float(EstuaryCruise.horizon)+900
        func batchRange(_ level: Int) -> Float {
            guard adaptive else { return visible }
            let reach = EstuaryCityDetail.horizontalReach(slant:bands[level].y,
                                                         altitude:tiles.isEmpty ? 0 : eye.y)
            return reach > 0 ? min(visible,reach+900) : 0
        }
        let ranges: [Float] = detail == .automatic ? [11000,range(2450),range(1180),range(650)] :
            [visible,batchRange(1),batchRange(2),batchRange(3)]
        let needles = range(625)
        // At normal zoom all ordinary mesh footprints have switched to
        // filtered coverage by 10.1 km. The extra 900 m encloses a whole
        // kilometre batch, including its longest diagonal overhang.
        let proxyEnd: Float = min(10100,max(7550,10100*zoom-0.043*rise))
        let mappedLimit = detail == .automatic ? proxyEnd+900 : batchRange(0)
        var localEye = eye
        func near(_ x: Float, _ z: Float, _ limit: Float) -> Bool {
            let a = x-localEye.x, b = z-localEye.z
            return a*a+b*b < limit*limit
        }
        // Cull whole kilometre batches before submitting their instance
        // buffers. Test all four view planes against a conservative prism
        // around the terrain plus towers. The shadow pass has its own view.
        let axes = [look+camera.right*(scale/aspect),look-camera.right*(scale/aspect),
                    look+simd_cross(camera.right,look)*scale,look-simd_cross(camera.right,look)*scale]
        let planes = axes.map { n in
            Vector(n,720*(abs(n.x)+abs(n.z))+1350*abs(n.y))
        }
        func inView(_ x:Float,_ z:Float,_ extra:Float) -> Bool {
            let p = Vector(x-localEye.x,1180-localEye.y,z-localEye.z,1)
            return planes.allSatisfy { simd_dot($0,p) + extra*(abs($0.x)+abs($0.z)) >= 0 }
        }
        // Keep a single snapshot for colour and shadow passes. Group
        // repeated models so traffic does not cost one draw per vehicle.
        var actors = [String:[Instance]]()
        struct Beam {
            let origin, axis: Vector
        }
        var beams = [Beam]()
        let palette = [0xe7e8e2,0x737d83,0x30465b,0xe1dfd9,0xbac1c6,0x393d40,0x8c3026,
                       0xe4d6bf,0x40494e,0x34656c,0x242736,0x887c6d,0x526d91,0xe3b03f]
        func collectTracks(_ directory: Directory,_ buffer: MTLBuffer,_ delta: Point) {
            for t in directory.tracks {
                guard let clock = t.playback(seconds) else { continue }
                let s = scene.sample(offset:t.offset,count:t.count,time:clock.time,period:clock.period,
                                     stride:4,source:buffer)
                let x = s[0]+Float(delta.x), z = s[2]+Float(delta.y)
                guard exhibit != nil || near(x,z,t.mesh=="airliner" ? 9100:4300) else { continue }
                let rgb = Vector(Float(t.tint >> 16),Float(t.tint >> 8 & 255),Float(t.tint & 255),0) / 255
                var pitch:Float = 0
                if t.flightStart != nil {
                    // The motion samples are half a second apart. Average the
                    // slope over two seconds for the flare and rotation.
                    let positions = buffer.contents().advanced(by:t.offset).assumingMemoryBound(to:SIMD4<Float>.self)
                    let i = Int(clock.time)
                    let v = positions[min(i+2,t.count-1)]-positions[max(i-2,0)]
                    pitch = atan2(abs(v.y),max(1,hypot(v.x,v.z)))
                }
                // Legacy ships use slot 8 for hull paint, road and rail
                // vehicles use it for the rear lamp cluster.
                let roadOrRail = ["saloon","van","coach","railcar","express"].contains(t.mesh)
                actors[t.mesh,default:[]].append(Instance(origin: Vector(x,s[1],z,s[3]),
                               size: Vector(t.w,t.h,t.d,t.flightStart == nil ? (roadOrRail ? 73:74):69),
                               color: rgb,skew:Vector(0,0,pitch,0)))
            }
            let reach = min(4300,max(1250,3.2*pixels))
            guard trafficDensity > 0, eye.y < reach+EstuaryCityDetail.elevationLimit,
                  let traffic = directory.traffic else { return }
            let shift = SIMD3(Float(delta.x),0,Float(delta.y))
            traffic.sample(seconds:Double(seconds),eye:eye-shift,range:Double(reach),
                           density:Double(min(1,trafficDensity))) { pose in
                let model = pose.vehicle
                let center = SIMD3(Float(pose.point.x),Float(pose.level),Float(pose.point.y))+shift
                let relative = center-eye
                // A nearby car can cast light into view from off screen.
                // Keep beams in camera space so adjoining tiles agree.
                if lights.emit.z > 0 && simd_length_squared(relative) < 190*190 {
                    let yaw = Float(pose.yaw)
                    let forward = SIMD3(-sin(yaw),Float(pose.rise/model.length),cos(yaw))
                    let nose = relative+forward*Float(model.length/2)
                    beams.append(Beam(origin:Vector(nose,simd_length_squared(relative)),axis:Vector(forward,0)))
                }
                guard axes.allSatisfy({ simd_dot(relative,$0) >= -10*simd_length($0) }) else { return }
                let mesh = simd_length(relative) < max(125,pixels*0.41) ? model.mesh : model.mediumMesh
                let paint = model == .bus ? 0xd78b32 : palette[Int(pose.seed>>8)%palette.count]
                let rgb = Vector(Float(paint>>16),Float(paint>>8 & 255),Float(paint & 255),
                                 pose.braking ? 255:0)/255
                let base = center-SIMD3(0,Float(pose.rise/2),0)
                let part = Instance(origin:Vector(base,Float(pose.yaw)),
                    size:Vector(Float(model.width),Float(model.height),Float(model.length),76),
                    color:rgb,skew:Vector(0,0,Float(pose.rise),0))
                actors[mesh,default:[]].append(part)
                stats?.roadVehicles += 1
            }
        }
        if let exhibit { collectTracks(exhibit.directory,exhibit.instances,.zero) }
        else if tiles.isEmpty { collectTracks(d,source,.zero) }
        for tile in tiles { collectTracks(tile.directory,tile.buffer,tile.column.origin-origin) }
        // Bound the fragment cost in dense intersections and keep the
        // buffer argument valid even on a day frame without any beams.
        if beams.count > 12 {
            beams.sort { $0.origin.w < $1.origin.w }
            beams.removeLast(beams.count-12)
        }
        u.lighting.direct.w = Float(beams.count)
        if beams.isEmpty { beams.append(Beam(origin:.zero,axis:.zero)) }
        func draw(_ encoder: MTLRenderCommandEncoder, sun: Bool) {
            encoder.setVertexBytes(&u,length:MemoryLayout<Uniforms>.stride,index:2)
            if !sun {
                encoder.setFragmentBytes(&u,length:MemoryLayout<Uniforms>.stride,index:2)
                encoder.setRenderPipelineState(sky)
                encoder.drawPrimitives(type:.triangle, vertexStart:0, vertexCount:3)
                encoder.setFragmentTexture(shadowMap,index:0)
                encoder.setFragmentTexture(airportGrain,index:1)
                beams.withUnsafeBytes { bytes in
                    encoder.setFragmentBytes(bytes.baseAddress!,length:bytes.count,index:4)
                }
            }
            encoder.setRenderPipelineState(sun ? shadow : material)
            encoder.setDepthStencilState(depth)
            func region(_ d: Directory,_ buf: MTLBuffer,_ uniforms: Uniforms) {
                var batch = uniforms
                if !sun {
                    encoder.setFragmentBuffer(buf,offset:d.farCity?.offset ?? 0,index:3)
                    encoder.setVertexBuffer(buf,offset:d.vertices,index:0)
                    encoder.setVertexBuffer(source,offset:d.land,index:1)
                    for p in d.patches where near(p.x,p.z,15400) {
                        encoder.drawIndexedPrimitives(type:.triangle,indexCount:p.len,indexType:.uint32,
                                                    indexBuffer:buf,indexBufferOffset:d.indices+p.start*4)
                    }
                }
                if !sun, let water = d.inlandWater {
                    encoder.setVertexBuffer(buf,offset:water.vertices,index:0)
                    encoder.setVertexBuffer(buf,offset:water.instance,index:1)
                    encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:water.count)
                }
                for (i,g) in d.draws.enumerated() {
                    // In the studio a kilometre-scale plot can fit in one
                    // view. Keep the detail visible through optical zoom.
                    var limit = exhibit == nil ? ranges[g.level] : Float.infinity
                    var inAtlas = false
                    if !tiles.isEmpty && g.skyline != nil {
                        // Keep tower silhouettes until fully hidden by haze,
                        // including ordinary meshes on sparse, unbaked tiles.
                        if let atlas = d.farCity, i>=atlas.firstDraw, i<atlas.endDraw, g.skyline != true {
                            limit = mappedLimit
                            inAtlas = true
                        } else { limit = detail == .automatic ? 14600 : visible }
                    }
                    if sun {
                        if g.global || !near(g.x,g.z,min(limit,radius*2.4+920)+(g.overhang ?? 0)) { continue }
                    } else if !g.global && !near(g.x,g.z,limit+(g.overhang ?? 0)) { continue }
                    if !sun && !tiles.isEmpty && !g.global && !inView(g.x,g.z,g.overhang ?? 0) { continue }
                    let forest = g.mesh=="conifer"
                    if forest && !near(g.x,g.z,5100) { continue }
                    let detailed = forest && near(g.x,g.z,needles)
                    guard let mesh = d.meshes[detailed ? "spruce":g.mesh] else { continue }
                    if adaptive {
                        let ramp = g.level == 0 || g.global ? SIMD2<Float>.zero : bands[g.level]
                        if batch.cityLOD.z != ramp.x || batch.cityLOD.w != ramp.y {
                            batch.cityLOD.z = ramp.x
                            batch.cityLOD.w = ramp.y
                            encoder.setVertexBytes(&batch,length:MemoryLayout<Uniforms>.stride,index:2)
                        }
                    }
                    stats?.record(g,sun:sun,inAtlas:inAtlas)
                    encoder.setVertexBuffer(source,offset:mesh.offset,index:0)
                    encoder.setVertexBuffer(buf,offset:g.offset,index:1)
                    encoder.drawPrimitives(type:.triangle, vertexStart:0, vertexCount:mesh.count, instanceCount:g.count)
                }
            }
            if tiles.isEmpty {
                localEye = eye
                if let exhibit { region(exhibit.directory,exhibit.instances,u) }
                else { region(d,source,u) }
            } else {
                for tile in tiles {
                    var local = u
                    let shift = tile.column.origin-origin
                    local.eye.x -= Float(shift.x)
                    local.eye.z -= Float(shift.y)
                    local.shadow.x -= Float(shift.x)
                    local.shadow.z -= Float(shift.y)
                    localEye = SIMD3(local.eye.x,local.eye.y,local.eye.z)
                    // Fold both axes continuously at distant seams to keep
                    // single-precision shader noise stable on long flights.
                    func fold(_ coordinate: Int) -> (Float,Float) {
                        let k = coordinate & 31
                        return (Float(min(k,31-k)-8)*Float(CruiseColumn.width),k<16 ? 1:-1)
                    }
                    let a = fold(tile.column.key), b = fold(tile.column.row)
                    local.pattern = Vector(a.0,b.0,a.1,b.1)
                    local.right.w = tile.column.procedural ? 1 : 0
                    local.turf = AirportTurf(tile.column.airport)
                    if let atlas = tile.directory.farCity {
                        local.atlas = atlas.bounds
                        local.forward.w = proxyEnd
                    }
                    encoder.setVertexBytes(&local,length:MemoryLayout<Uniforms>.stride,index:2)
                    if !sun { encoder.setFragmentBytes(&local,length:MemoryLayout<Uniforms>.stride,index:2) }
                    region(tile.directory,tile.buffer,local)
                }
            }
            if (!tiles.isEmpty || adaptive) && !actors.isEmpty {
                encoder.setVertexBytes(&u,length:MemoryLayout<Uniforms>.stride,index:2)
                if !sun { encoder.setFragmentBytes(&u,length:MemoryLayout<Uniforms>.stride,index:2) }
            }
            for name in actors.keys.sorted() {
                guard let mesh = d.meshes[name], let instances = actors[name] else { continue }
                encoder.setVertexBuffer(source,offset:mesh.offset,index:0)
                // Stay below Metal's 4 KiB inline argument limit.
                let stride = MemoryLayout<Instance>.stride
                let batch = 4095/stride
                instances.withUnsafeBytes { bytes in
                    var i = 0
                    while i < instances.count {
                        let count = min(batch,instances.count-i)
                        encoder.setVertexBytes(bytes.baseAddress!.advanced(by:i*stride),length:count*stride,index:1)
                        encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:mesh.count,instanceCount:count)
                        i += count
                    }
                }
            }
            encoder.endEncoding()
        }
        if let shadowMap {
            let pass = MTLRenderPassDescriptor()
            pass.depthAttachment.texture = shadowMap
            pass.depthAttachment.loadAction = .clear
            pass.depthAttachment.clearDepth = 1
            pass.depthAttachment.storeAction = .store
            guard let a = command.makeRenderCommandEncoder(descriptor:pass) else { throw WorldError.renderFailed }
            draw(a,sun:true)
        }
        guard let b = command.makeRenderCommandEncoder(descriptor:target) else { throw WorldError.renderFailed }
        draw(b,sun:false)
        if let stats { lastDrawStatistics = stats }
    }
}
