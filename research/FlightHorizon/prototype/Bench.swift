import Foundation
import Metal
@testable import EstuaryKit

// Offscreen scenery only. Alternate variants on one warmed stream and wait
// per command. Report CPU encoding separately from command-buffer GPU time.
@main enum Bench {
    private enum Mode { case stock, combined, farOnly }
    private static func now() -> Double { ProcessInfo.processInfo.systemUptime }
    private static func times(_ seconds: [Double]) -> String {
        let ms = seconds.sorted().map { $0 * 1000 }
        let mid = ms.count / 2
        return String(format:"%.3f/%.3f", (ms[mid]+ms[(ms.count-1)/2])/2, ms[Int(ceil(Double(ms.count)*0.95))-1])
    }

    static func main() throws {
        guard let gpu = MTLCreateSystemDefaultDevice(), let queue = gpu.makeCommandQueue()
        else { throw WorldError.deviceUnavailable }
        let assets = URL(fileURLWithPath:"Native/Assets",isDirectory:true)
        let scene = try EstuaryScene(device:gpu,cruiseAssets:assets.appendingPathComponent("Port.esk"),seed:93_180_043)
        let stream = EstuaryCruise(scene:scene)
        let velocity = SIMD2(251.0,-28.943693893811197)
        let stock = try EstuaryRenderer(scene:scene,shader:assets.appendingPathComponent("World.metal"))
        let raw = try EstuaryRenderer(scene:scene,shader:assets.appendingPathComponent("World.metal"))
        raw.rendersAtmosphere = false
        let horizon = try Horizon(scene:scene)
        let radius = 150_000.0
        print(gpu.name, "seed",scene.seed,"mesh bytes",scene.buffer.length)
        try stream.prepare(east:0,south:0,velocity:velocity)
        for t in stream.snapshot() {
            let atlas = t.directory.farCity.map { $0.width*$0.height } ?? 0
            let towers = t.directory.draws.filter { $0.skyline == true }.reduce(0) { $0+$1.count*64 }
            let detail = t.directory.draws.filter { $0.level > 0 }.reduce(0) { $0+$1.count*64 }
            print("Near",t.column.index,"seconds",t.generationTime,"bytes",t.buffer.length,
                  "atlas",atlas,"skyline",towers,"detail",detail)
        }
        print("Near",stream.statistics)
        try horizon.prepare(eye:.zero,range:radius)
        print("Far cold",horizon.baked,"seconds",horizon.bakeTime,"bytes",horizon.bytes)

        func run(_ name:String, _ camera:WorldCamera, _ origin:SIMD2<Double> = .zero, _ h:Int = 1080) throws {
            let w = h*16/9
            let eye = origin + SIMD2(Double(camera.eye.x),Double(camera.eye.z))
            try stream.prepare(east:eye.x,south:eye.y,velocity:velocity)
            try horizon.prepare(eye:eye,range:radius)
            func texture(_ format:MTLPixelFormat) throws -> MTLTexture {
                let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:w,height:h,mipmapped:false)
                d.storageMode = .private
                d.usage = [.renderTarget,.shaderRead]
                guard let t = gpu.makeTexture(descriptor:d) else { throw WorldError.allocationFailed }
                return t
            }
            let target = MTLRenderPassDescriptor()
            target.colorAttachments[0].texture = try texture(.bgra8Unorm)
            target.colorAttachments[0].storeAction = .store
            target.depthAttachment.texture = try texture(.depth32Float)
            target.depthAttachment.storeAction = .store
            let modes:[Mode] = camera.eye.y > 10_000 ? [.stock,.combined,.farOnly] : [.stock,.combined]
            var cpu = [Mode:[Double]](), device = [Mode:[Double]]()
            for frame in -5..<30 {
                for mode in modes {
                    try autoreleasepool {
                        guard let cmd = queue.makeCommandBuffer() else { throw WorldError.renderFailed }
                        target.colorAttachments[0].loadAction = .dontCare
                        target.depthAttachment.loadAction = .clear
                        target.depthAttachment.clearDepth = 1
                        let start = now()
                        if mode != .farOnly {
                            let renderer = mode == .stock ? stock : raw
                            let pass = mode == .stock ? target : try horizon.nearPass(width:w,height:h)
                            guard try renderer.encodeCruise(stream,command:cmd,target:pass,east:origin.x,south:origin.y,
                                seconds:0,velocity:velocity,camera:camera) else { throw WorldError.renderFailed }
                        }
                        if mode != .stock {
                            try horizon.prepare(eye:eye,range:radius)
                            try horizon.encode(cmd,target:target,camera:camera,eye:eye,farOnly:mode == .farOnly)
                        }
                        let elapsed = now()-start
                        cmd.commit()
                        cmd.waitUntilCompleted()
                        if let error = cmd.error { throw error }
                        guard cmd.status == .completed, cmd.gpuEndTime > cmd.gpuStartTime else { throw WorldError.renderFailed }
                        if frame >= 0 {
                            cpu[mode,default:[]].append(elapsed)
                            device[mode,default:[]].append(cmd.gpuEndTime-cmd.gpuStartTime)
                        }
                    }
                }
            }
            print(name,h,"p, near",stream.statistics,"far",horizon.count,"bytes",horizon.bytes,
                  "draws",horizon.draws,"triangles",horizon.triangles)
            for mode in modes {
                print(mode,"median/p95 ms (30) CPU",times(cpu[mode]!),"GPU",times(device[mode]!))
            }
        }

        // Window Seat b789 replay, including the local seat offset.
        let opening = WorldCamera(eye:SIMD3(-9.220224,6405.849,3.7492633),azimuth:2.888849,tilt:0.42448628,fov:66.60864)
        var high = opening
        high.eye.y = 10673.05
        let day = WorldCamera(eye:SIMD3(-9.223023,6405.8335,3.8229256),azimuth:2.2564278,tilt:0.6334469,fov:39.876053)
        try run("Opening 21k",opening)
        try run("Opening 35k",high)
        try run("Opening 35k",high,.zero,720)
        try run("Day 21k",day,SIMD2(2000,-1900))

        try horizon.prepare(eye:.zero,range:radius)
        var baked = 0, peak = horizon.bytes, total = 0.0, longest = 0.0
        for i in 1...32 {
            try horizon.prepare(eye:SIMD2(Double(i*1024),0),range:radius)
            baked += horizon.baked
            peak = max(peak,horizon.bytes)
            total += horizon.bakeTime
            longest = max(longest,horizon.bakeTime)
        }
        print("Far 32 × 1024 m east, builds",baked,"peak bytes",peak,"total seconds",total,"max step",longest)
    }
}
