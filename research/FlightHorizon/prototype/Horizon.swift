import Foundation
import Metal
import simd
@testable import EstuaryKit

// Offline experiment. Preparation is deliberately synchronous so cold work,
// resident bytes and steady-state frame times can be measured separately.
final class Horizon {
    private struct Node {
        var height: Float
        var land, city: SIMD4<UInt8>
    }
    private struct Square {
        let origin: SIMD2<Double>
        let pitch: Int
        let vertices: MTLBuffer
        let water: MTLTexture
    }
    private struct Uniforms {
        var right, up, forward, tile, lod, pattern: SIMD4<Float>
    }
    private struct Grid {
        let indices: MTLBuffer
        let count: Int
    }

    private let device: MTLDevice
    private let pipeline: MTLRenderPipelineState
    private let depth: MTLDepthStencilState
    private let seed: UInt32
    private var grids = [Int:Grid]()
    private var squares = [RegionIndex:Square]()
    private var color, z: MTLTexture?
    private(set) var draws = 0, triangles = 0, baked = 0
    private(set) var bakeTime = 0.0
    private(set) var radius = 0.0
    var count: Int { squares.count }
    var bytes: Int {
        grids.values.reduce(0) { $0+$1.indices.length } + squares.values.reduce(0) { $0+$1.vertices.length+$1.water.allocatedSize }
    }
    static let root = URL(fileURLWithPath: "research/FlightHorizon/prototype", isDirectory: true)

    init(scene: EstuaryScene) throws {
        let gpu = scene.buffer.device
        device = gpu
        seed = UInt32(scene.seed)
        let source = try String(contentsOf: Self.root.appendingPathComponent("Horizon.metal"), encoding: .utf8)
        let library = try gpu.makeLibrary(source: source, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "horizonVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "horizonSurface")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        descriptor.depthAttachmentPixelFormat = .depth32Float
        pipeline = try gpu.makeRenderPipelineState(descriptor: descriptor)
        let state = MTLDepthStencilDescriptor()
        state.depthCompareFunction = .greaterEqual
        state.isDepthWriteEnabled = true
        guard let depth = gpu.makeDepthStencilState(descriptor: state) else { throw WorldError.allocationFailed }
        self.depth = depth
        precondition(MemoryLayout<Node>.stride == 12)
        for pitch in [128,256,512] {
            let n = 32768/pitch
            var indices = [UInt32]()
            indices.reserveCapacity(n*n*6)
            for row in 0..<n {
                for col in 0..<n {
                    let a = UInt32(row*(n+1)+col), b = a+UInt32(n+1)
                    indices.append(contentsOf: [a,b,a+1,a+1,b,b+1])
                }
            }
            guard let buffer = gpu.makeBuffer(bytes:indices,length:indices.count*4,options:.storageModeShared)
            else { throw WorldError.allocationFailed }
            grids[pitch] = Grid(indices:buffer,count:indices.count)
        }
    }

    private func build(_ origin: SIMD2<Double>, _ pitch: Int) throws -> Square {
        let world = WorldGeography(seed:seed)
        let plan = MetroScale(seed:seed,around:origin,procedural:true)
        let basins = Hydrology(seed:seed,around:origin)
        let towns = plan.atlas?.towns(around:origin,basins:basins) ?? []
        let n = 32768/pitch
        guard let buffer = device.makeBuffer(length:(n+1)*(n+1)*12,options:.storageModeShared)
        else { throw WorldError.allocationFailed }
        let out = buffer.contents().bindMemory(to:Node.self,capacity:(n+1)*(n+1))
        func byte(_ x: Double) -> UInt8 { UInt8((255*min(1,max(0,x))).rounded()) }
        // Decouple water from tessellation. Common 128 m samples line up
        // on every square, with extra 64 m samples in the inner survey.
        let stride = pitch/2
        let size = 32768/stride+1
        var mask = [UInt8](repeating:0,count:size*size)
        for y in 0..<size {
            for x in 0..<size {
                let p = origin + SIMD2(Double(x*stride-16384),Double(y*stride-16384))
                let land = world.sample(p)
                let w = basins.sample(p,ground:land.level)
                mask[y*size+x] = w.surface == nil ? 0:255
                if (x|y)&1 != 0 { continue }
                let i = x/2, j = y/2
                let m = plan.sample(p,elevation:w.bed)
                var built = m.density
                for site in towns {
                    let r = max(480,sqrt(Double(site.population))*12)
                    built = max(built,0.82*fade(r*1.5,0,simd_distance(p,site.location)))
                }
                let farm = fade(0.22,0.72,land.fertility)*(1-max(land.river,w.bank))
                let moisture = land.moisture+0.16*land.river+0.38*w.bank
                out[j*(n+1)+i] = Node(height:Float(w.surface ?? w.bed),
                    land:SIMD4(byte(moisture),byte(land.arid),byte(land.snow),byte(w.bank)),
                    city:SIMD4(byte(built),byte(m.jobs),byte(m.corridor),byte(farm)))
            }
        }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.r8Unorm,width:size,height:size,mipmapped:false)
        d.storageMode = .shared
        d.usage = .shaderRead
        guard let water = device.makeTexture(descriptor:d) else { throw WorldError.allocationFailed }
        mask.withUnsafeBytes { water.replace(region:MTLRegionMake2D(0,0,size,size),mipmapLevel:0,
                                             withBytes:$0.baseAddress!,bytesPerRow:size) }
        return Square(origin:origin,pitch:pitch,vertices:buffer,water:water)
    }

    // A guard covers ~24 s of travel at 250 m/s. Retain fine tiles until
    // eviction. The shader finishes the 128 -> 256 morph by 36 km.
    func prepare(eye: SIMD2<Double>, range: Double) throws {
        let start = ProcessInfo.processInfo.systemUptime
        radius = range
        baked = 0
        let center = EstuaryCruise.index(eye)
        let extent = Int(ceil((range+6000)/32768))+1
        squares = squares.filter { EstuaryCruise.distance($0.key,eye) <= range+9000 }
        for j in -extent...extent {
            for i in -extent...extent {
                let key = center &+ RegionIndex(i,j)
                let d = EstuaryCruise.distance(key,eye)
                if d > range+6000 { continue }
                let pitch = d < 42000 ? 128 : 256
                if let old = squares[key], old.pitch <= pitch { continue }
                let origin = SIMD2(Double(key.x),Double(key.y))*CruiseColumn.width
                squares[key] = try build(origin,pitch)
                baked += 1
            }
        }
        bakeTime = ProcessInfo.processInfo.systemUptime-start
    }

    // Keep the existing near pass, including its own 26 km projection.
    // Bench disables the detailed pass’s atmosphere before compositing.
    func nearPass(width: Int, height: Int) throws -> MTLRenderPassDescriptor {
        func texture(_ format: MTLPixelFormat) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:width,height:height,mipmapped:false)
            d.usage = [.shaderRead,.renderTarget]
            d.storageMode = .private
            guard let t = device.makeTexture(descriptor:d) else { throw WorldError.allocationFailed }
            return t
        }
        if color?.width != width || color?.height != height || z == nil {
            color = try texture(.bgra8Unorm)
            z = try texture(.depth32Float)
        }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = color
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = z
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .store
        return pass
    }

    func encode(_ command: MTLCommandBuffer, target: MTLRenderPassDescriptor, camera: WorldCamera,
                eye: SIMD2<Double>, preview: Bool = false, farOnly: Bool = false) throws {
        guard let result = target.colorAttachments[0].texture, let color, let z else { throw WorldError.renderFailed }
        let scale = 1/tan(camera.fov * .pi/360)
        let pixels = Float(result.height)*scale/2
        let forward = camera.forward
        let right = camera.right * (scale*Float(result.height)/Float(result.width))
        let up = simd_cross(camera.right,forward)*scale
        // Projected pitch of ~4–6 px. Cap refinement by the available survey.
        let fine = min(36000,max(15000,32*pixels))
        let middle = 2*fine
        let planes = [forward+right,forward-right,forward+up,forward-up]
        let height = camera.eye.y
        // Quantize once in Double. Adjacent tiles project bit-identical
        // boundary vertices even at 150 km (a Float ULP is 1/64 m there).
        let centre = (eye*64).rounded(.toNearestOrEven)/64
        var u = Uniforms(right:SIMD4(right,height),up:SIMD4(up,Float(radius)),
                         forward:SIMD4(forward,preview ? 1:0),tile:.zero,
                         lod:SIMD4(fine,middle,pixels,farOnly ? 1:0),pattern:.zero)
        target.depthAttachment.loadAction = .clear
        target.depthAttachment.clearDepth = 0
        target.colorAttachments[0].loadAction = .clear
        target.colorAttachments[0].clearColor = preview ? MTLClearColorMake(0.82,0.88,0.95,1) : MTLClearColorMake(0,0,0,0)
        guard let enc = command.makeRenderCommandEncoder(descriptor:target) else { throw WorldError.renderFailed }
        enc.setRenderPipelineState(pipeline)
        enc.setDepthStencilState(depth)
        enc.setFragmentTexture(color,index:0)
        enc.setFragmentTexture(z,index:1)
        draws = 0
        triangles = 0
        for (key,square) in squares {
            let d = Float(EstuaryCruise.distance(key,eye))
            if d > Float(radius) { continue }
            let delta = SIMD2<Float>(square.origin-centre)
            let c = SIMD3(delta.x,-height,delta.y)
            if planes.contains(where:{ simd_dot($0,c) + 16384*(abs($0.x)+abs($0.z)) + 3500*abs($0.y) < 0 }) { continue }
            let slant = hypot(d,max(0,height-2500))
            let pitch = slant >= middle ? 512 : slant >= fine ? 256 : 128
            let grid = grids[pitch]!
            precondition(pitch >= square.pitch)
            u.tile = SIMD4(delta.x,delta.y,Float(square.pitch),Float(pitch))
            func fold(_ k: Int) -> (Float,Float) {
                let i = k & 31
                return (Float(min(i,31-i)-8)*32768,i < 16 ? 1 : -1)
            }
            let a = fold(key.x), b = fold(key.y)
            u.pattern = SIMD4(a.0,b.0,a.1,b.1)
            enc.setVertexBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
            enc.setFragmentBytes(&u,length:MemoryLayout<Uniforms>.stride,index:1)
            enc.setFragmentTexture(square.water,index:2)
            enc.setVertexBuffer(square.vertices,offset:0,index:0)
            enc.drawIndexedPrimitives(type:.triangle,indexCount:grid.count,indexType:.uint32,
                                      indexBuffer:grid.indices,indexBufferOffset:0)
            draws += 1
            triangles += grid.count/3
        }
        enc.endEncoding()
    }
}
