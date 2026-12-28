import Foundation
import Darwin
import Metal
@testable import EstuaryKit

// Run from the repository root. Build EstuaryKit with -O -enable-testing
// and link this executable against it with -O -parse-as-library.
// Both paths render scenery alone into the same offscreen colour and depth.
@main enum FlightBench {
    private enum Mode: CaseIterable { case cruise, flight }
    private static func now() -> Double { ProcessInfo.processInfo.systemUptime }
    private static func times(_ seconds: [Double]) -> String {
        let ms = seconds.sorted().map { $0 * 1000 }
        let median = (ms[ms.count/2]+ms[(ms.count-1)/2])/2
        return String(format:"%.3f/%.3f",median,ms[Int(ceil(Double(ms.count)*0.95))-1])
    }

    private static func submit(_ cmd: MTLCommandBuffer) throws -> Double {
        cmd.commit()
        cmd.waitUntilCompleted()
        if let error = cmd.error { throw error }
        guard cmd.status == .completed, cmd.gpuEndTime > cmd.gpuStartTime else { throw WorldError.renderFailed }
        return cmd.gpuEndTime-cmd.gpuStartTime
    }

    private static func report(_ label: String, _ stats: EstuaryRenderer.DrawStatistics) {
        func pair(_ c: EstuaryRenderer.DrawStatistics.Count) -> String { "\(c.groups)/\(c.instances)" }
        print(label,"groups/instances (overlapping): all",pair(stats.colour),"level0",pair(stats.level0),
              "detail",pair(stats.detail),"ordinary atlas",pair(stats.ordinary),"skyline",pair(stats.skyline),
              "residences",pair(stats.residences),"forest",pair(stats.forest),"global",pair(stats.global))
    }

    private static func inventory(_ stream: EstuaryCruise) {
        var resident = EstuaryRenderer.DrawStatistics()
        var allocated = 0, buildings = 0, terrain = 0, water = 0, atlas = 0, tracks = 0
        for tile in stream.snapshot() {
            let d = tile.directory
            allocated += tile.buffer.allocatedSize
            buildings += tile.buildings
            terrain += d.vertexCount*28 + d.indexCount*4
            water += d.inlandWater.map { $0.count*28+64 } ?? 0
            atlas += d.farCity.map { $0.width*$0.height } ?? 0
            tracks += d.tracks.reduce(0) { $0+$1.count*16 }
            for (i,g) in d.draws.enumerated() {
                let inAtlas = d.farCity.map { i >= $0.firstDraw && i < $0.endDraw && g.skyline == false } ?? false
                resident.record(g,sun:false,inAtlas:inAtlas)
            }
        }
        let level0 = resident.level0.instances*64, detail = resident.detail.instances*64
        let other = stream.statistics.bytes - level0 - detail - terrain - water - atlas - tracks
        print("Cruise resident",stream.statistics,"allocated bytes",allocated,"generated buildings",buildings)
        print("Cruise payload bytes: level0",level0,"levels 1–3",detail,"terrain",terrain,"water",water,
              "atlas",atlas,"tracks",tracks,"other and padding",other)
        report("Cruise resident",resident)
    }

    /// Matched 07:00 frame from the 20,000 ft cabin replay. Alternate order
    /// every pair to keep clock and thermal changes from favouring one path.
    private static func compareLots(scene: EstuaryScene, assets: URL, queue: MTLCommandQueue) throws {
        let origin = Point(9420,-16841.76777964795), velocity = Point(251,3.476416545894484)
        let camera = WorldCamera(eye:SIMD3(-9.62836,6101.0303,2.572578),
                                 azimuth:3.014456,tilt:0.48364016,fov:66.83984)
        let flights = try [false,true].map { lots in
            try EstuaryFlight(scene:scene,shader:assets.appendingPathComponent("Flight.metal"),
                              output:.surface,foregroundLots:lots)
        }
        for (i,flight) in flights.enumerated() {
            let start = now()
            try flight.prepare(east:origin.x,south:origin.y,velocity:velocity,camera:camera)
            print("Lots",i,"prepare seconds",now()-start,"resident",flight.statistics)
        }
        for height in [1080,720] {
            func texture(_ format: MTLPixelFormat) throws -> MTLTexture {
                let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,
                    width:height*16/9,height:height,mipmapped:false)
                d.storageMode = .private
                d.usage = [.renderTarget,.shaderRead]
                guard let t = queue.device.makeTexture(descriptor:d) else { throw WorldError.allocationFailed }
                return t
            }
            let target = MTLRenderPassDescriptor()
            target.colorAttachments[0].texture = try texture(.bgra8Unorm)
            target.colorAttachments[0].storeAction = .store
            target.depthAttachment.texture = try texture(.depth32Float)
            target.depthAttachment.storeAction = .store
            var gpu = [[Double](),[Double]()], cpu = gpu
            for round in -10..<80 {
                for i in [round & 1,1-(round & 1)] {
                    try autoreleasepool {
                        guard let command = queue.makeCommandBuffer() else { throw WorldError.renderFailed }
                        let start = now()
                        guard let frame = try flights[i].encode(command:command,target:target,
                              east:origin.x,south:origin.y,velocity:velocity,camera:camera)
                        else { throw WorldError.renderFailed }
                        let elapsed = now()-start
                        let time = try submit(command)
                        if round==0 { print("Lots",i,height,"p",frame) }
                        if round>=0 {
                            cpu[i].append(elapsed)
                            gpu[i].append(time)
                        }
                    }
                }
            }
            for i in flights.indices {
                print("Lots",i,height,"p median/p95 ms CPU",times(cpu[i]),"GPU",times(gpu[i]))
            }
        }
    }

    static func main() throws {
        guard let gpu = MTLCreateSystemDefaultDevice(), let queue = gpu.makeCommandQueue()
        else { throw WorldError.deviceUnavailable }
        func memory(_ phase:String) {
            var vm = task_vm_info_data_t()
            var count = mach_msg_type_number_t(MemoryLayout.size(ofValue:vm)/MemoryLayout<integer_t>.size)
            let result = withUnsafeMutablePointer(to:&vm) { ptr in
                ptr.withMemoryRebound(to:integer_t.self,capacity:Int(count)) {
                    task_info(mach_task_self_,task_flavor_t(TASK_VM_INFO),$0,&count)
                }
            }
            if result == KERN_SUCCESS {
                print(phase,"Metal allocated",gpu.currentAllocatedSize,"RSS",vm.resident_size,
                      "physical footprint",vm.phys_footprint,"peak",vm.ledger_phys_footprint_peak,
                      "graphics ledger",vm.ledger_tag_graphics_footprint)
            }
        }
        memory("Device")
        let assets = URL(fileURLWithPath:"Native/Assets",isDirectory:true)
        let scene = try EstuaryScene(device:gpu,cruiseAssets:assets.appendingPathComponent("Port.esk"),seed:93_180_043)
        if CommandLine.arguments.contains("--lots") {
            print(gpu.name,"seed",scene.seed,"07:00, 80 pairs per resolution, 10 warmups")
            return try compareLots(scene:scene,assets:assets,queue:queue)
        }
        let stream = EstuaryCruise(scene:scene)
        memory("Seed")
        let velocity = SIMD2(251.0,-28.943693893811197)
        let renderer = try EstuaryRenderer(scene:scene,shader:assets.appendingPathComponent("World.metal"))
        let initStart = now()
        let flight = try EstuaryFlight(scene:scene,shader:assets.appendingPathComponent("Flight.metal"))
        print(gpu.name,"seed",scene.seed,"shared mesh bytes",scene.buffer.length,"flight init seconds",now()-initStart)
        memory("Pipelines")

        func run(_ name:String, _ camera:WorldCamera, _ origin:SIMD2<Double> = .zero,
                 _ h:Int = 1080, cold:Bool = false) throws {
            let w = h*16/9
            let eye = origin + SIMD2(Double(camera.eye.x),Double(camera.eye.z))
            func texture(_ format:MTLPixelFormat) throws -> MTLTexture {
                let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:w,height:h,mipmapped:false)
                d.storageMode = .private
                d.usage = [.renderTarget,.shaderRead]
                guard let t = gpu.makeTexture(descriptor:d) else { throw WorldError.allocationFailed }
                return t
            }
            let target = MTLRenderPassDescriptor()
            target.colorAttachments[0].texture = try texture(.bgra8Unorm)
            target.colorAttachments[0].loadAction = .dontCare
            target.colorAttachments[0].storeAction = .store
            target.depthAttachment.texture = try texture(.depth32Float)
            target.depthAttachment.loadAction = .clear
            target.depthAttachment.clearDepth = 1
            target.depthAttachment.storeAction = .store
            print("\n\(name) \(w)×\(h)", "shared target bytes",
                  target.colorAttachments[0].texture!.allocatedSize + target.depthAttachment.texture!.allocatedSize)

            func encodeFlight(_ cmd:MTLCommandBuffer) throws -> EstuaryFlight.Frame? {
                try flight.encode(command:cmd,target:target,east:origin.x,south:origin.y,velocity:velocity,camera:camera)
            }
            if CommandLine.arguments.contains("--cruise") {
                try stream.prepare(east:eye.x,south:eye.y,velocity:velocity)
                inventory(stream)
                memory("Cruise prepared")
                for _ in 0..<30 {
                    try autoreleasepool {
                        guard let cmd = queue.makeCommandBuffer(),
                              try renderer.encodeCruise(stream,command:cmd,target:target,east:origin.x,
                                  south:origin.y,seconds:0,velocity:velocity,camera:camera)
                        else { throw WorldError.renderFailed }
                        _ = try submit(cmd)
                    }
                }
                memory("Cruise warm")
                Thread.sleep(forTimeInterval:3)
                memory("Idle")
                stream.suspend()
                Thread.sleep(forTimeInterval:1)
                memory("Cruise suspended")
                return
            }
            // Run in a separate process to isolate render-pass overhead.
            if CommandLine.arguments.contains("--clear") {
                memory("Before clear")
                target.colorAttachments[0].loadAction = .clear
                for _ in 0..<9 {
                    try autoreleasepool {
                        guard let cmd = queue.makeCommandBuffer(),
                              let enc = cmd.makeRenderCommandEncoder(descriptor:target)
                        else { throw WorldError.renderFailed }
                        enc.endEncoding()
                        _ = try submit(cmd)
                    }
                    Thread.sleep(forTimeInterval:0.02)
                }
                memory("Clear only")
                Thread.sleep(forTimeInterval:3)
                memory("Idle")
                return
            }
            // Poll only on a fresh stream. The full preparation time includes
            // the first frame, measured before starting any Cruise workers.
            let start = now()
            if cold {
                while true {
                    let ready = try autoreleasepool { () -> Bool in
                        guard let cmd = queue.makeCommandBuffer() else { throw WorldError.renderFailed }
                        guard let info = try encodeFlight(cmd) else { return false }
                        let encoded = now()-start
                        _ = try submit(cmd)
                        print("Flight cold seconds to first encode",encoded,"to completion",now()-start,
                              "terrain draws",info.terrainDraws,"triangles",info.triangles,"towers",info.towers)
                        return true
                    }
                    if ready { break }
                    guard now()-start < 120 else { throw WorldError.renderFailed }
                    Thread.sleep(forTimeInterval:0.002)
                }
                memory("First frame")
            }
            try flight.prepare(east:origin.x,south:origin.y,velocity:velocity,camera:camera)
            print("Flight fully prepared seconds",now()-start,"resident",flight.statistics)
            memory("Flight prepared")
            if CommandLine.arguments.contains("--stream") {
                // Simulate 256 seconds of eastward flight with about 20 ms
                // of real time between samples. No synchronous catch-up.
                var encode = [Double](), gpuTime = [Double]()
                var high = flight.statistics.bytes, missed = 0
                let moving = now()
                for i in 1...256 {
                    try autoreleasepool {
                        let pos = velocity*Double(i)
                        guard let cmd = queue.makeCommandBuffer() else { throw WorldError.renderFailed }
                        let t = now()
                        let frame = try flight.encode(command:cmd,target:target,east:pos.x,south:pos.y,
                                                      velocity:velocity,camera:camera)
                        encode.append(now()-t)
                        if frame == nil { missed += 1 }
                        else { gpuTime.append(try submit(cmd)) }
                        high = max(high,flight.statistics.bytes)
                    }
                    if i % 32 == 0 { memory("Step \(i)") }
                    Thread.sleep(forTimeInterval:0.02)
                }
                guard !gpuTime.isEmpty else { throw WorldError.renderFailed }
                print("256 steps in",now()-moving,"seconds. Missing",missed,"peak sampled bytes",high)
                print("Median/p95 ms CPU",times(encode),"GPU",times(gpuTime),"final",flight.statistics)
                flight.suspend()
                print("Suspended",flight.statistics)
                Thread.sleep(forTimeInterval:0.3)
                memory("After suspend")
                return
            }
            let nearStart = now()
            try stream.prepare(east:eye.x,south:eye.y,velocity:velocity)
            print("Cruise fully prepared seconds",now()-nearStart)
            inventory(stream)
            memory("Both prepared")

            var cpu = [Mode:[Double]](), device = [Mode:[Double]]()
            var latest: EstuaryFlight.Frame?
            for frame in -5..<30 {
                // Count submissions once during warmup, outside the timing sample.
                renderer.collectDrawStatistics = frame == -5
                for mode in Mode.allCases {
                    try autoreleasepool {
                        guard let cmd = queue.makeCommandBuffer() else { throw WorldError.renderFailed }
                        let begin = now()
                        switch mode {
                        case .cruise:
                            guard try renderer.encodeCruise(stream,command:cmd,target:target,east:origin.x,south:origin.y,
                                seconds:0,velocity:velocity,camera:camera) else { throw WorldError.renderFailed }
                        case .flight:
                            guard let info = try encodeFlight(cmd) else { throw WorldError.renderFailed }
                            latest = info
                        }
                        let elapsed = now()-begin
                        let gpuTime = try submit(cmd)
                        if frame >= 0 {
                            cpu[mode,default:[]].append(elapsed)
                            device[mode,default:[]].append(gpuTime)
                        }
                    }
                }
            }
            let stats = renderer.lastDrawStatistics
            report("Cruise submitted",stats)
            print("Cruise shadow groups/instances \(stats.shadows.groups)/\(stats.shadows.instances)",
                  "strength",stats.shadowStrength,"bytes",stats.shadowBytes)
            if let info = latest {
                print("Flight terrain draws",info.terrainDraws,"triangles",info.triangles,
                      "towers",info.towers,"fade end m",info.fadeEnd)
            }
            for mode in Mode.allCases {
                print(mode,"median/p95 ms (30) CPU encode",times(cpu[mode]!),"GPU",times(device[mode]!))
            }
            memory("After warm frames")
        }

        // Window Seat b789 replay, including the local seat offset.
        let opening = WorldCamera(eye:SIMD3(-9.220224,6405.849,3.7492633),azimuth:2.888849,tilt:0.42448628,fov:66.60864)
        var high = opening
        high.eye.y = 10673.05
        if CommandLine.arguments.contains(where:{ ["--stream","--clear","--cruise"].contains($0) }) {
            try run("Streaming 35k",high,cold:true)
            return
        }
        let day = WorldCamera(eye:SIMD3(-9.223023,6405.8335,3.8229256),azimuth:2.2564278,tilt:0.6334469,fov:39.876053)
        try run("Opening 21k",opening,cold:true)
        try run("Opening 35k",high)
        try run("Opening 35k",high,.zero,720)
        try run("Day 21k",day,SIMD2(2000,-1900))
    }
}
