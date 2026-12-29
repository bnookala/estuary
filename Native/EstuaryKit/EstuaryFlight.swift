import Foundation
import Metal
import simd

/// A high-altitude procedural renderer. Own one per flight in place of the
/// street-level EstuaryCruise stream. All positions and distances are metres.
/// A coarse surface can draw while the independent water and city jobs finish.
public final class EstuaryFlight {
    public enum Output {
        /// Opaque colour with clear-air haze and a simple sky.
        case daylight
        /// Lit RGB before haze, with approximate nocturnal emission in alpha.
        case surface
        /// Lit RGB including current emissions, without atmospheric haze.
        /// Alpha still contains the unscaled night light estimate.
        case litSurface
    }

    public struct Frame {
        /// Horizontal clear-air fade limits for this frame.
        public let fadeStart, fadeEnd: Float
        /// D32 reversed Z. Zero means no hit, otherwise forward metres = depthScale / depth.
        public let depthScale: Float = 5
        /// Approximate bare surface or water elevation under the camera, above datum.
        public let elevation: Float
        public let terrainDraws, triangles, towers: Int
    }

    public struct Statistics {
        public let bases, surveys, cities, evicted: Int
        /// Resident flight buffers, mipmapped textures and shared indices. Excludes
        /// caller targets, generation temporaries and resources held by in-flight commands.
        public let bytes: Int
    }

    /// Change between requests on the render thread. Full and adaptive use
    /// the aerial lot map. Automatic restores the initializer's foregroundLots
    /// preference. The next request updates the city cache without a terrain reset.
    public var cityDetail: EstuaryCityDetail
    /// Set before encoding on the render thread. The legacy surface output
    /// keeps its separate unscaled emission mask for host-side compositing.
    public var lighting: EstuaryLighting = .daylight
    private let automaticLots: Bool

    private struct Uniforms {
        var right, up, forward, tile, lod, pattern, fade, cityAxis: SIMD4<Float>
        var cityLOD: SIMD2<Float>
        var island: SIMD4<Float> = .zero
        var shore: SIMD4<Float> = .zero
        var deckBounds: SIMD4<Float> = .zero
        var lighting: EstuaryLighting.Uniforms
        var airfield = FlightCity.Airfield()
    }
    private struct Grid {
        let indices: MTLBuffer
        let count: Int
    }

    private let stream: FlightStream
    private let terrain, skyline: MTLRenderPipelineState
    private let depth: MTLDepthStencilState
    private let output: Output
    private let format: MTLPixelFormat
    private let limit: Float
    private let grids: [Int:Grid]

    #if SWIFT_PACKAGE
    public convenience init(scene: EstuaryScene, format: MTLPixelFormat = .bgra8Unorm,
                            output: Output = .daylight, maximumRange: Float = 150000,
                            foregroundLots: Bool = false, cityDetail: EstuaryCityDetail = .automatic) throws {
        guard let url = Bundle.module.url(forResource:"Flight",withExtension:"metal",subdirectory:"Assets")
        else { throw WorldError.invalidScene }
        try self.init(scene:scene,shader:url,format:format,output:output,maximumRange:maximumRange,
                      foregroundLots:foregroundLots,cityDetail:cityDetail)
    }
    #endif

    /// Compile pipelines once, off the frame loop. Use a cruise-only scene to
    /// avoid retaining a reference world. maximumRange is a horizontal cap.
    /// foregroundLots adds a sparse 8 m material map to developed city tiles,
    /// up to 4 MiB plus a 4 KiB page table per tile, with no extra draws.
    public init(scene: EstuaryScene, shader: URL, format: MTLPixelFormat = .bgra8Unorm,
                output: Output = .daylight, maximumRange: Float = 150000,
                foregroundLots: Bool = false, cityDetail: EstuaryCityDetail = .automatic) throws {
        guard (20000...150000).contains(maximumRange) else { throw WorldError.invalidScene }
        self.output = output
        self.format = format
        limit = maximumRange
        self.cityDetail = cityDetail
        automaticLots = foregroundLots
        stream = FlightStream(scene:scene)
        let device = scene.buffer.device
        let library = try device.makeLibrary(source:String(contentsOf:shader,encoding:.utf8),options:nil)
        func pipeline(_ vertex: String,_ fragment: String) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name:vertex)
            d.fragmentFunction = library.makeFunction(name:fragment)
            d.colorAttachments[0].pixelFormat = format
            d.depthAttachmentPixelFormat = .depth32Float
            return try device.makeRenderPipelineState(descriptor:d)
        }
        terrain = try pipeline("flightVertex","flightSurface")
        skyline = try pipeline("towerVertex","towerSurface")
        let state = MTLDepthStencilDescriptor()
        state.depthCompareFunction = .greaterEqual
        state.isDepthWriteEnabled = true
        guard let depth = device.makeDepthStencilState(descriptor:state) else { throw WorldError.allocationFailed }
        self.depth = depth
        // One strip per row. Restart avoids both tile-specific index buffers
        // and the threefold storage cost of independent triangles.
        var meshes = [Int:Grid]()
        for pitch in [128,256,512] {
            let n = 16384/pitch
            var indices = [UInt16]()
            for j in 0..<n {
                if j != 0 { indices.append(UInt16.max) }
                for i in 0...n {
                    let a = UInt16(j*(n+1)+i)
                    indices.append(a)
                    indices.append(a+UInt16(n+1))
                }
            }
            guard let buffer = device.makeBuffer(bytes:indices,length:indices.count*2,options:.storageModeShared)
            else { throw WorldError.allocationFailed }
            meshes[pitch] = Grid(indices:buffer,count:indices.count)
        }
        grids = meshes
    }

    public var statistics: Statistics {
        let s = stream.statistics
        return Statistics(bases:s.bases,surveys:s.surveys,cities:s.cities,evicted:s.evicted,
                          bytes:s.bytes+grids.values.reduce(0) { $0+$1.indices.allocatedSize })
    }

    /// Release tile products and stop queued work, retaining only the shared
    /// indices and pipelines. A subsequent prefetch or encode resumes streaming.
    public func suspend() { stream.suspend() }

    private func update(_ east: Double,_ south: Double,_ velocity: Point,_ view: WorldCamera,
                        _ wait: Bool) throws -> (Point,Float,FlightPlan) {
        guard view.azimuth.isFinite, view.tilt.isFinite, (1...155).contains(view.fov),
              (1...100000).contains(view.eye.y) else { throw WorldError.invalidScene }
        let eye = Point(east,south)+Point(Double(view.eye.x),Double(view.eye.z))
        let range = min(limit,max(20000,view.eye.y*14))
        let plan = try FlightPlan(eye:eye,velocity:velocity,range:Double(range),
                                  lotRadius:cityDetail.lotRadius(altitude:view.eye.y,automaticLots:automaticLots))
        try stream.request(plan,wait:wait)
        return (eye,range,plan)
    }

    public func prefetch(east: Double, south: Double, velocity: SIMD2<Double> = .zero,
                         camera: WorldCamera) throws {
        _ = try update(east,south,velocity,camera,false)
    }

    /// Blocking, deterministic preparation for offline captures only.
    public func prepare(east: Double, south: Double, velocity: SIMD2<Double> = .zero,
                        camera: WorldCamera) throws {
        _ = try update(east,south,velocity,camera,true)
    }

    /// Encode into a single colour + D32 pass. A nil result means a cold start
    /// or seek lacks base coverage. Poll at the same position without committing.
    public func encode(command: MTLCommandBuffer, target: MTLRenderPassDescriptor,
                       east: Double, south: Double, velocity: SIMD2<Double> = .zero,
                       camera: WorldCamera) throws -> Frame? {
        guard let result = target.colorAttachments[0].texture, result.pixelFormat == format,
              let z = target.depthAttachment.texture, z.pixelFormat == .depth32Float,
              result.width == z.width, result.height == z.height, result.sampleCount == 1,
              z.sampleCount == 1, result.device === terrain.device, z.device === terrain.device,
              command.device === terrain.device else { throw WorldError.renderFailed }
        let (eye,range,plan) = try update(east,south,velocity,camera,false)
        let now = ProcessInfo.processInfo.systemUptime
        guard let data = stream.snapshot(for:plan,eye:eye,radius:Double(range),now:now) else { return nil }
        let scale = 1/tan(camera.fov * .pi/360)
        let pixels = Float(result.height)*scale/2
        let forward = camera.forward, height = camera.eye.y
        let right = camera.right * (scale*Float(result.height)/Float(result.width))
        let up = simd_cross(camera.right,forward)*scale
        let planes = [forward+right,forward-right,forward+up,forward-up]
        let middle = min(data.survey,max(30000,min(72000,64*pixels)))
        let fine = min(data.fine,middle/2,max(15000,32*pixels))
        let start = min(85000,range*8/14)
        // Round once before forming Float deltas to match projected edges.
        let centre = (eye*64).rounded(.toNearestOrEven)/64
        var u = Uniforms(right:SIMD4(right,height),up:SIMD4(up,range),
                         forward:SIMD4(forward,output == .daylight ? 1 : output == .litSurface ? 2 : 0),tile:.zero,
                         lod:SIMD4(fine,middle,pixels,data.survey),pattern:.zero,
                         fade:SIMD4(start,0,0,0),cityAxis:.zero,cityLOD:cityDetail.distances,lighting:lighting.uniforms)
        // Do not leak the reversed depth clear into another renderer.
        guard let pass = target.copy() as? MTLRenderPassDescriptor else { throw WorldError.renderFailed }
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 0
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = output == .daylight
            ? MTLClearColorMake(Double(u.lighting.horizon.x),Double(u.lighting.horizon.y),Double(u.lighting.horizon.z),1) : MTLClearColorMake(0,0,0,0)
        guard let enc = command.makeRenderCommandEncoder(descriptor:pass) else { throw WorldError.renderFailed }
        enc.setDepthStencilState(depth)
        var draws = 0, triangles = 0, towers = 0
        var elevation: Float = 0
        for tile in data.tiles {
            let delta = SIMD2<Float>(tile.origin-centre)
            let surface = tile.terrain ?? tile.base
            if tile.distance == 0 { elevation = surface.elevation(at: -delta) }
            let c = SIMD3(delta.x,-height,delta.y)
            if planes.contains(where:{ simd_dot($0,c) + 16384*(abs($0.x)+abs($0.z)) + EstuaryCityDetail.elevationLimit*abs($0.y) < 0 }) { continue }
            u.tile = SIMD4(delta.x,delta.y,Float(surface.pitch),0)
            func fold(_ k: Int) -> (Float,Float) {
                let i = k & 31
                return (Float(min(i,31-i)-8)*32768,i < 16 ? 1 : -1)
            }
            let a = fold(tile.key.x), b = fold(tile.key.y)
            u.pattern = SIMD4(a.0,b.0,a.1,b.1)
            let city = tile.distance < 15400 ? tile.city : nil
            u.fade.y = city.map { Float(fade(0,0.65,now-$0.ready)) } ?? 0
            let axis = city?.axis ?? SIMD2(1,0)
            u.cityAxis = SIMD4(axis.x,axis.y,-axis.y,axis.x)
            u.island = tile.base.island
            u.shore = tile.base.shoreTransform
            u.deckBounds = tile.base.deckBounds
            u.airfield = city?.airfield ?? FlightCity.Airfield()
            // In the fragment stage tile.w weights the optional lot buffer.
            // The vertex stage sets its own copy to the pitch below.
            if let city, city.lots != nil, let ready = city.lotsReady {
                // When upgrading an already visible city, ease in the new
                // markings without restarting the tower or base atlas fade.
                u.tile.w = ready == city.ready ? 1 : Float(fade(0,0.65,now-ready))
            }
            enc.setFragmentBuffer(city?.lots ?? tile.base.nodes,offset:0,index:2)
            enc.setRenderPipelineState(terrain)
            enc.setFragmentBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
            enc.setVertexBuffer(surface.nodes,offset:0,index:0)
            enc.setVertexBuffer(tile.base.nodes,offset:0,index:2)
            enc.setFragmentBuffer(surface.water ?? tile.base.nodes,offset:0,index:0)
            enc.setFragmentTexture(city?.atlas,index:0)
            enc.setFragmentTexture(tile.base.shore,index:1)
            enc.setFragmentBuffer(tile.base.decks ?? tile.base.nodes,offset:0,index:3)
            // A 16 km quadrant fits 16-bit strip indices at all three
            // resolutions. Only the part nearest the eye pays for dense
            // geometry. A whole city still uses a single draw.
            var visible = false
            for i in 0..<4 {
                let offset = SIMD2<Float>(Float(i & 1),Float(i >> 1))*16384
                let q = SIMD2<Float>(tile.origin - eye + SIMD2<Double>(offset) - 8192)
                let flat = simd_length(simd_max(.zero,simd_abs(q)-8192))
                if flat > range { continue }
                let box = SIMD3(q.x,-height,q.y)
                if planes.contains(where:{ simd_dot($0,box) + 8192*(abs($0.x)+abs($0.z)) + EstuaryCityDetail.elevationLimit*abs($0.y) < 0 }) { continue }
                let slant = hypot(flat,max(0,height-2500))
                let pitch = max(surface.pitch,slant >= middle ? 512 : slant >= fine ? 256 : 128)
                let grid = grids[pitch]!
                u.tile.w = Float(pitch)
                u.fade.z = offset.x
                u.fade.w = offset.y
                enc.setVertexBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
                enc.drawIndexedPrimitives(type:.triangleStrip,indexCount:grid.count,indexType:.uint16,
                                          indexBuffer:grid.indices,indexBufferOffset:0)
                draws += 1
                triangles += 2*(16384/pitch)*(16384/pitch)
                visible = true
            }
            if visible, let city, city.towerCount > 0 {
                enc.setRenderPipelineState(skyline)
                enc.setVertexBuffer(city.nodes,offset:0,index:0)
                enc.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:30,instanceCount:city.towerCount)
                towers += city.towerCount
            }
        }
        enc.endEncoding()
        return Frame(fadeStart:start,fadeEnd:range,elevation:elevation,terrainDraws:draws,
                     triangles:triangles+towers*10,towers:towers)
    }
}

private extension FlightStream.Product {
    func elevation(at local: SIMD2<Float>) -> Float {
        guard let nodes else { return 0 }
        let n = 32768/pitch
        let q = simd_clamp((local+16384)/Float(pitch),.zero,SIMD2(repeating:Float(n)))
        let x = min(n-1,Int(q.x)), y = min(n-1,Int(q.y))
        let u = q.x-Float(x), v = q.y-Float(y)
        let p = nodes.contents().assumingMemoryBound(to:FlightTerrain.Node.self).advanced(by:y*(n+1)+x)
        if u+v<=1 { return p[0].height*(1-u-v)+p[1].height*u+p[n+1].height*v }
        return p[n+2].height*(u+v-1)+p[1].height*(1-v)+p[n+1].height*(1-u)
    }
}
