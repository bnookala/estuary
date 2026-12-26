import AppKit
import MetalKit

private final class FlightView: MTKView {
    enum Mode { case world, city, channel, creek, cruise, free }
    private let renderer: EstuaryRenderer
    private let queue: MTLCommandQueue
    private var world: EstuaryScene { renderer.scene }
    private var camera: WorldCamera
    private var cruise: EstuaryCruise?
    private var east = -12000.0
    private var mode: Mode = .world {
        didSet { if mode != .cruise { cruise = nil } }
    }
    private var last = CACurrentMediaTime()
    private var elapsed: Float = 0, seconds: Float = 0, speed: Float = 1
    private var running = true
    private var keys = Set<UInt16>()
    private var selection = 0

    init(_ renderer: EstuaryRenderer, _ queue: MTLCommandQueue) {
        self.renderer = renderer
        self.queue = queue
        camera = renderer.scene.camera(seconds:0)
        super.init(frame: NSRect(x:0,y:0,width:1280,height:720),device:queue.device)
        depthStencilPixelFormat = .depth32Float
        preferredFramesPerSecond = 60
        colorPixelFormat = .bgra8Unorm
        autoResizeDrawable = true
    }
    required init(coder: NSCoder) { fatalError("No storyboards") }
    override var acceptsFirstResponder: Bool { true }
    override func resignFirstResponder() -> Bool {
        keys.removeAll()
        return super.resignFirstResponder()
    }
    override func keyUp(with event: NSEvent) { keys.remove(event.keyCode) }
    private func visit(_ i: Int) {
        let stops = world.directory.stops
        selection = (i + stops.count) % stops.count
        camera = WorldCamera(stops[selection].camera)
        keys.removeAll()
        mode = .free
    }
    @objc private func chooseStop(_ item: NSMenuItem) { visit(item.tag) }
    func destinationMenu() -> NSMenu {
        let menu = NSMenu(title:"Destinations")
        for (i,s) in world.directory.stops.enumerated() {
            let profile = world.profiles[s.name]!
            let label = s.name + "    ·    " + profile.scale.rawValue.capitalized + "  /  " +
                profile.density.rawValue.capitalized + "  /  " + profile.population.formatted()
            let item = menu.addItem(withTitle:label,action:#selector(chooseStop(_:)),keyEquivalent:"")
            item.tag = i
            item.target = self
        }
        return menu
    }
    override func keyDown(with event: NSEvent) {
        let d = world.directory
        switch event.keyCode {
        case 123,124:
            visit(selection + (event.keyCode == 124 ? 1 : -1))
        case 18: // 1 resumes over the selected town
            elapsed = Float(selection) * Float(d.tour.count) / Float(10*d.stops.count)
            mode = .world
            running = true
        case 19:
            elapsed = 0
            mode = .city
            running = true
        case 20:
            seconds = d.crossingTime - 12
            camera = WorldCamera(d.channel)
            mode = .channel
            running = true
        case 21:
            elapsed = 0
            selection = 5
            mode = .creek
            running = true
        case 23: // 5 continues east along a streamed corridor
            guard mode != .cruise else { return }
            keys.removeAll()
            cruise = EstuaryCruise(scene:world)
            mode = .cruise
            running = true
        case 49: if !event.isARepeat { running.toggle() }
        case 24: speed = min(4,speed*2)
        case 27: speed = max(0.5,speed/2)
        case 0,1,2,13,12,14:
            if mode == .cruise { return }
            mode = .free
            keys.insert(event.keyCode)
        default: super.keyDown(with:event)
        }
    }
    override func mouseDragged(with event: NSEvent) {
        if mode == .cruise { return }
        mode = .free
        camera.azimuth += Float(event.deltaX)*0.004
        camera.tilt = min(1.54,max(-1.45,camera.tilt + Float(event.deltaY)*0.004))
    }
    override func scrollWheel(with event: NSEvent) {
        if mode == .cruise { return }
        mode = .free
        camera.eye += camera.forward * (Float(event.scrollingDeltaY) * (event.hasPreciseScrollingDeltas ? 1 : 12))
    }

    override func draw(_ dirtyRect: NSRect) {
        let now = CACurrentMediaTime(), dt = Float(min(0.1, now-last))
        last = now
        let d = world.directory
        if running {
            elapsed += dt*speed
            seconds += dt*speed
        }
        var label: String
        switch mode {
        case .world:
            camera = world.camera(seconds:elapsed)
            let step = Float(d.tour.count) / Float(10*d.stops.count)
            selection = Int(round(elapsed/step)) % d.stops.count
            label = d.stops[selection].name
        case .city:
            camera = world.camera(seconds:elapsed,city:true)
            label = "Estuary flyover"
        case .channel:
            label = "Shipping channel"
        case .creek:
            label = "Col du Lys · North fork"
            camera = world.creekCamera(seconds:elapsed)
            if elapsed>=42 { mode = .free }
        case .cruise:
            label = "Cruise · \(Int((east+12000)/1000)) km"
        case .free:
            func axis(_ a:UInt16,_ b:UInt16) -> Float {
                (keys.contains(a) ? 1:0) - (keys.contains(b) ? 1:0)
            }
            let velocity = camera.forward * axis(13,1) + camera.right * axis(2,0) + SIMD3(0,axis(14,12),0)
            let gain: Float = NSEvent.modifierFlags.contains(.shift) ? 3:1
            camera.eye += velocity * (max(35, min(490,camera.eye.y*0.5)) * gain * dt)
            camera.eye.x = max(-25500,min(25500,camera.eye.x))
            camera.eye.z = max(-25500,min(25500,camera.eye.z))
            let floor = world.ground(x:camera.eye.x,z:camera.eye.z)
            camera.eye.y = min(8500,max(3,floor+4,camera.eye.y))
            func distance(_ s: Directory.Stop) -> Float {
                let x = s.camera[0]-camera.eye.x, z = s.camera[2]-camera.eye.z
                return x*x + z*z
            }
            selection = d.stops.indices.min { distance(d.stops[$0]) < distance(d.stops[$1]) } ?? 0
            label = d.stops[selection].name + " · Free flight"
        }
        let title = "Estuary    /    \(label)    ·    \(running ? String(format:"%g×", speed) : "Paused")      |      1  World     2  City     3  Channel     4  Creek     5  Cruise     ←  Towns  →     Space  Pause     − / +  Speed"
        if window?.title != title { window?.title = title }
        guard let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let command = queue.makeCommandBuffer() else { return }
        do {
            if let cruise {
                guard try renderer.encodeCruise(cruise,command:command,target:pass,east:east,seconds:seconds)
                    else { return }
                if running { east += 250*Double(speed*dt) }
            } else {
                try renderer.encode(command:command,target:pass,camera:camera,seconds:seconds)
            }
            command.present(drawable)
            command.commit()
        } catch { NSLog("Render error %@", String(describing:error)) }
    }
}

@MainActor
private final class Application: NSObject, NSApplicationDelegate {
    var window: NSWindow?
    var view: FlightView?
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let view else { return }
        let window = NSWindow(contentRect:view.bounds,styleMask:[.titled,.closable,.miniaturizable,.resizable],
                              backing:.buffered,defer:false)
        self.window = window
        window.minSize = NSSize(width:820,height:500)
        window.contentView = view
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
        NSApp.activate(ignoringOtherApps:true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { true }
}

@main
enum Main {
    @MainActor static func main() {
        do { try run() } catch {
            let description = "Estuary could not start. " + String(describing:error)
            FileHandle.standardError.write(Data((description+"\n").utf8))
            if CommandLine.arguments.count == 1 {
                _ = NSApplication.shared
                let alert = NSAlert()
                alert.messageText = description
                alert.runModal()
            }
            exit(1)
        }
    }

    @MainActor private static func run() throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let folder = Bundle.main.resourceURL else { throw WorldError.deviceUnavailable }
        let setting = try String(contentsOf:folder.appendingPathComponent("Seed.txt"),encoding:.utf8)
        let raw = ProcessInfo.processInfo.environment["ESTUARY_SEED"] ?? setting.trimmingCharacters(in:.whitespacesAndNewlines)
        guard let seed = UInt32(raw), seed > 0 else { throw WorldError.invalidScene }
        let scene = try EstuaryScene(device:device,url:folder.appendingPathComponent("Port.esk"),seed:seed)
        let renderer = try EstuaryRenderer(scene:scene,shader:folder.appendingPathComponent("World.metal"))
        let arguments = CommandLine.arguments
        if arguments.count == 3 && ["--check","--flight","--creek","--approaches","--cruise"].contains(arguments[1]) {
            try check(renderer,queue,URL(fileURLWithPath:arguments[2],isDirectory:true),mode:arguments[1])
            return
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let delegate = Application()
        delegate.view = FlightView(renderer,queue)
        let menu = NSMenu()
        let item = menu.addItem(withTitle:"Estuary",action:nil,keyEquivalent:"")
        item.submenu = NSMenu()
        item.submenu?.addItem(withTitle:"Quit Estuary",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let destinations = menu.addItem(withTitle:"Destinations",action:nil,keyEquivalent:"")
        destinations.submenu = delegate.view?.destinationMenu()
        app.mainMenu = menu
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    private static func check(_ renderer:EstuaryRenderer,_ queue:MTLCommandQueue,_ output:URL,mode:String) throws {
        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        let d = renderer.scene.directory
        let w = 1280, h = 720
        func texture(_ format:MTLPixelFormat,_ mode:MTLStorageMode) throws -> MTLTexture {
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:w,height:h,mipmapped:false)
            desc.storageMode = mode
            desc.usage = .renderTarget
            guard let tex = queue.device.makeTexture(descriptor:desc) else { throw WorldError.allocationFailed }
            return tex
        }
        let color = try texture(.bgra8Unorm,.shared), depth = try texture(.depth32Float,.private)
        let target = MTLRenderPassDescriptor()
        target.colorAttachments[0].texture = color
        target.colorAttachments[0].loadAction = .clear
        target.colorAttachments[0].storeAction = .store
        target.depthAttachment.texture = depth
        target.depthAttachment.loadAction = .clear
        target.depthAttachment.clearDepth = 1
        var shots = d.stops.enumerated().map { ("Town-\($0.offset)",WorldCamera($0.element.camera),Float(0)) }
        shots.append(("Channel",WorldCamera(d.channel),d.crossingTime))
        shots.append(("Passage",renderer.scene.camera(seconds:135),135))
        shots.append(("City",renderer.scene.camera(seconds:21,city:true),21))
        for t: Float in [0,8,16,25,36] {
            shots.append(("Creek-\(Int(t))",renderer.scene.creekCamera(seconds:t),t))
        }
        // Fixed flight positions for comparing both port fringes and Reedbank.
        for index in [32,36,853,861,1401] {
            let t = Float(index)*renderer.scene.duration/1440
            shots.append(("Approach-\(index)",renderer.scene.camera(seconds:t),t+16))
        }
        if mode=="--approaches" {
            shots.removeAll()
            // Two twelve-second windows at the normal viewer speed.
            for (name,index) in [("Port",34),("Reedbank",853)] {
                let center = Float(index)*renderer.scene.duration/1440
                for i in 0..<288 {
                    let t = center-6+Float(i)/24
                    shots.append((String(format:"%@-%04d",name,i),renderer.scene.camera(seconds:t),t+16))
                }
            }
        }
        if mode=="--creek" {
            shots.removeAll()
            for i in 0..<1008 {
                let t = Float(i)/24
                shots.append((String(format:"Creek-%04d",i),renderer.scene.creekCamera(seconds:t),t))
            }
        }
        if mode=="--flight" {
            shots.removeAll()
            for i in 0..<1440 {
                let t = Float(i)*renderer.scene.duration/1440
                shots.append((String(format:"World-%04d",i),renderer.scene.camera(seconds:t),t+16))
            }
            for i in 0..<432 {
                let t = Float(i)/24
                var camera = WorldCamera(d.channel)
                let delta = Float(0.32)-0.42*t/18
                camera.eye += SIMD3(63*delta,4.8-t*0.39,68*delta)
                camera.tilt = 0.016-t*0.0046
                shots.append((String(format:"Channel-%04d",i),camera,d.crossingTime-13+t*1.42))
            }
        }
        let stream = EstuaryCruise(scene:renderer.scene)
        if mode=="--cruise" {
            shots.removeAll()
            for i in 0..<1152 {
                shots.append((String(format:"Cruise-%04d",i),WorldCamera(d.channel),Float(i)/24))
            }
        } else if mode=="--check" {
            for i in [0,340,341,740,1120] {
                shots.append(("Cruise-\(i)",WorldCamera(d.channel),Float(i)/24))
            }
        }
        print(renderer.scene.forestTreeCount,"conifers,",renderer.scene.creeks.count,"creeks")
        for site in d.stops.dropFirst() {
            let a = renderer.scene.addresses.filter { $0.site==site.i }
            print(site.name,a.count,"addresses, up to",a.map(\.floors).max() ?? 0,"floors")
        }
        print(renderer.scene.regionalBuildingCount,"regional building volumes,",renderer.scene.regionalStreetCount,"streets")
        for (name,cam,t) in shots {
            try autoreleasepool {
                guard let command = queue.makeCommandBuffer() else { throw WorldError.renderFailed }
                if name.hasPrefix("Cruise-") {
                    let east = -12000+2000*Double(t)
                    try stream.prepare(east:east)
                    guard try renderer.encodeCruise(stream,command:command,target:target,east:east,seconds:t)
                        else { throw WorldError.renderFailed }
                } else {
                    try renderer.encode(command:command,target:target,camera:cam,seconds:t)
                }
                command.commit()
                command.waitUntilCompleted()
                if let error = command.error { throw error }
                var bytes = Data(count:w*h*4)
                bytes.withUnsafeMutableBytes { ptr in
                    color.getBytes(ptr.baseAddress!,bytesPerRow:w*4,from:MTLRegionMake2D(0,0,w,h),mipmapLevel:0)
                }
                guard let provider = CGDataProvider(data:bytes as CFData),
                      let cg = CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,
                                      space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:[.byteOrder32Little,
                                      CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedFirst.rawValue)],
                                      provider:provider,decode:nil,shouldInterpolate:false,intent:.defaultIntent),
                      let jpeg = NSBitmapImageRep(cgImage:cg).representation(using:.jpeg,properties:[.compressionFactor:0.94])
                    else { throw WorldError.renderFailed }
                try jpeg.write(to:output.appendingPathComponent(name+".jpg"))
            }
        }
        print("Verified",shots.count,"frames on",queue.device.name,"for seed",d.seed)
    }
}
