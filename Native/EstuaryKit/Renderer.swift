import Metal
import simd
import Foundation

private typealias Vector = SIMD4<Float>
private struct Uniforms {
    var eye, right, up, forward, shadow: Vector
}
private struct Instance {
    var origin, size, color, skew: Vector
}

/// Encodes into a caller-supplied command buffer and render target. The host
/// owns the drawable, clock and camera so the renderer can run without AppKit.
public final class EstuaryRenderer {
    public let scene: EstuaryScene
    private let sky, material, shadow: MTLRenderPipelineState
    private let depth: MTLDepthStencilState
    private let shadowMap: MTLTexture

    public init(scene: EstuaryScene, shader: URL, format: MTLPixelFormat = .bgra8Unorm) throws {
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
        shadow = try pipeline("sunVS",nil)
        let descriptor = MTLDepthStencilDescriptor()
        descriptor.depthCompareFunction = .lessEqual
        descriptor.isDepthWriteEnabled = true
        let tex = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float,
                            width: 3072, height: 3072, mipmapped: false)
        tex.usage = [.renderTarget,.shaderRead]
        tex.storageMode = .private
        guard let d = device.makeDepthStencilState(descriptor: descriptor),
              let map = device.makeTexture(descriptor: tex) else { throw WorldError.allocationFailed }
        shadowMap = map
        depth = d
    }

    public func encode(command: MTLCommandBuffer, target: MTLRenderPassDescriptor,
                camera: WorldCamera, seconds: Float) throws {
        guard let color = target.colorAttachments[0].texture else { throw WorldError.renderFailed }
        let d = scene.directory, buf = scene.buffer
        let eye = camera.eye, look = camera.forward
        let scale = 1 / tan(camera.fov * .pi / 360)
        let aspect = Float(color.width) / Float(color.height)
        let distance = min(1900, max(150, eye.y * 1.32))
        let center = eye + look * distance
        let radius = min(4100, max(480, distance * 1.89))
        var u = Uniforms(eye: Vector(eye, seconds), right: Vector(camera.right * scale / aspect, 0),
                         up: Vector(simd_cross(camera.right,look) * scale,0), forward: Vector(look,0),
                         shadow: Vector(center, radius))
        let ranges: [Float] = [11000,2775,1445,950]
        func near(_ x: Float, _ z: Float, _ limit: Float) -> Bool {
            let a = x-eye.x, b = z-eye.z
            return a*a+b*b < limit*limit
        }
        var actors: [(Directory.Slice,Instance)] = []
        for t in d.tracks {
            let s = scene.sample(offset:t.offset, count:t.count, time:seconds, period:t.period, stride:4)
            guard near(s[0],s[2],4200), let mesh = d.meshes[t.mesh] else { continue }
            let rgb = Vector(Float(t.tint >> 16),Float(t.tint >> 8 & 255),Float(t.tint & 255),0) / 255
            actors.append((mesh,Instance(origin: Vector(s[0],s[1],s[2],s[3]),
                            size: Vector(t.w,t.h,t.d,0),color: rgb,skew: .zero)))
        }
        func draw(_ encoder: MTLRenderCommandEncoder, sun: Bool) {
            encoder.setVertexBytes(&u,length:MemoryLayout<Uniforms>.stride,index:2)
            if !sun {
                encoder.setFragmentBytes(&u,length:MemoryLayout<Uniforms>.stride,index:2)
                encoder.setRenderPipelineState(sky)
                encoder.drawPrimitives(type:.triangle, vertexStart:0, vertexCount:3)
                encoder.setFragmentTexture(shadowMap,index:0)
            }
            encoder.setRenderPipelineState(sun ? shadow : material)
            encoder.setDepthStencilState(depth)
            if !sun {
                encoder.setVertexBuffer(buf,offset:d.vertices,index:0)
                encoder.setVertexBuffer(buf,offset:d.land,index:1)
                for p in d.patches where near(p.x,p.z,15000) {
                    encoder.drawIndexedPrimitives(type:.triangle,indexCount:p.len,indexType:.uint32,
                                                indexBuffer:buf,indexBufferOffset:d.indices+p.start*4)
                }
            }
            for g in d.draws {
                if sun {
                    if g.global || !near(g.x,g.z,min(ranges[g.level],radius*2.4+920)) { continue }
                } else if !g.global && !near(g.x,g.z,ranges[g.level]) { continue }
                let forest = g.mesh=="conifer"
                if forest && !near(g.x,g.z,5100) { continue }
                let detailed = forest && near(g.x,g.z,880)
                guard let mesh = d.meshes[detailed ? "spruce":g.mesh] else { continue }
                encoder.setVertexBuffer(buf,offset:mesh.offset,index:0)
                encoder.setVertexBuffer(buf,offset:g.offset,index:1)
                encoder.drawPrimitives(type:.triangle, vertexStart:0, vertexCount:mesh.count, instanceCount:g.count)
            }
            for (mesh,actor) in actors {
                var v = actor
                encoder.setVertexBuffer(buf,offset:mesh.offset,index:0)
                encoder.setVertexBytes(&v,length:MemoryLayout<Instance>.stride,index:1)
                encoder.drawPrimitives(type:.triangle, vertexStart:0, vertexCount:mesh.count)
            }
            encoder.endEncoding()
        }
        let pass = MTLRenderPassDescriptor()
        pass.depthAttachment.texture = shadowMap
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .store
        guard let a = command.makeRenderCommandEncoder(descriptor:pass) else { throw WorldError.renderFailed }
        draw(a,sun:true)
        guard let b = command.makeRenderCommandEncoder(descriptor:target) else { throw WorldError.renderFailed }
        draw(b,sun:false)
    }
}
