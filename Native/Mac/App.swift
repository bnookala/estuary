import AppKit
import MetalKit

private final class FlightView: MTKView {
    enum Mode { case world, city, channel, creek, cruise, free }
    private var renderer: EstuaryRenderer
    private var explorationSeed: UInt32
    private var preset = LightPreset.initial
    private var streetView = false
    private var previousAltitude: Float = 0
    private let queue: MTLCommandQueue
    private var world: EstuaryScene { renderer.scene }
    private var camera: WorldCamera
    private var cruise: EstuaryCruise?
    private var flight: EstuaryFlight?
    private let aerial = ProcessInfo.processInfo.environment["ESTUARY_AERIAL"] == "1"
    private var flyingHigh = false
    private var aircraft = Point(-4800,3100)
    private var heading = Double.pi/2, look: Float = -1.17
    private var altitude: Float = 2850, pitch: Float = 0.64
    private var metros = [MetroScale]()
    private var stationView = false
    private var pendingStation: Point?
    private var mode: Mode = .world {
        didSet {
            if mode != .cruise { streetView = false; cruise = nil; flight = nil; flyingHigh = false; stationView = false; pendingStation = nil }
        }
    }
    private var last = CACurrentMediaTime()
    private var elapsed: Float = 0, seconds: Float = 0, speed: Float = 1
    private var running = true
    private var keys = Set<UInt16>()
    private var selection = 0

    init(_ renderer: EstuaryRenderer, _ queue: MTLCommandQueue) {
        self.renderer = renderer
        explorationSeed = UInt32(renderer.scene.seed)
        self.queue = queue
        camera = renderer.scene.camera(seconds:0)
        super.init(frame: NSRect(x:0,y:0,width:1280,height:720),device:queue.device)
        depthStencilPixelFormat = .depth32Float
        preferredFramesPerSecond = 60
        colorPixelFormat = .bgra8Unorm
        autoResizeDrawable = true
        if world.cruiseOnly { beginExploration(.city) }
    }
    required init(coder: NSCoder) { fatalError("No storyboards") }
    override var acceptsFirstResponder: Bool { true }
    override func resignFirstResponder() -> Bool {
        keys.removeAll()
        return super.resignFirstResponder()
    }
    override func keyUp(with event: NSEvent) { keys.remove(event.keyCode) }
    private func beginExploration(_ subject: Exploration.Subject) {
        do {
            let path = try Exploration(seed:explorationSeed,subject:subject)
            if !world.cruiseOnly || world.seed != Int(explorationSeed) {
                guard let folder = Bundle.main.resourceURL else { throw WorldError.invalidScene }
                let scene = try EstuaryScene(device:queue.device,cruiseAssets:folder.appendingPathComponent("Port.esk"),
                                             seed:explorationSeed)
                renderer = try EstuaryRenderer(scene:scene,shader:folder.appendingPathComponent("World.metal"))
                cruise = nil
                NSApp.mainMenu?.item(withTitle:"Destinations")?.submenu = destinationMenu()
            }
            (aircraft,camera) = path.view(at:-3)
            heading = path.bearing + .pi/2
            look = camera.azimuth-Float(heading)
            altitude = camera.eye.y
            pitch = camera.tilt
            if aerial {
                // Start directly in the high-altitude path, before any
                // street-level bake. Keep the normal viewer unchanged.
                guard let folder = Bundle.main.resourceURL else { throw WorldError.invalidScene }
                flight = try EstuaryFlight(scene:world,shader:folder.appendingPathComponent("Flight.metal"))
                cruise?.suspend()
                renderer.releaseShadowMap()
                altitude = 10668
                pitch = -0.1
                flyingHigh = true
            }
            pendingStation = nil
            streetView = false
            stationView = false
            if cruise?.generation != .procedural { cruise = EstuaryCruise(scene:world) }
            keys.removeAll()
            mode = .cruise
            running = true
        } catch { NSSound.beep() }
    }
    @objc private func explore(_ item: NSMenuItem) {
        beginExploration(Exploration.Subject.allCases[item.tag])
    }
    @objc private func newWorld(_ item: NSMenuItem) {
        explorationSeed = UInt32.random(in:1...UInt32.max)
        beginExploration(.city)
    }

    // The old tour and its regression bookmarks are opt-in. Load their
    // geometry only on demand and keep them independent of the flight seed.
    @objc private func referenceTour(_ item:NSMenuItem) {
        if loadReference() { visit(0) }
    }
    private func loadReference() -> Bool {
        if !world.cruiseOnly { return true }
        do {
            guard let folder = Bundle.main.resourceURL else { throw WorldError.invalidScene }
            let scene = try EstuaryScene(device:queue.device,url:folder.appendingPathComponent("Port.esk"))
            renderer = try EstuaryRenderer(scene:scene,shader:folder.appendingPathComponent("World.metal"))
            cruise = nil
            flight = nil
            flyingHigh = false
            NSApp.mainMenu?.item(withTitle:"Destinations")?.submenu = destinationMenu()
            return true
        } catch { NSApp.presentError(error); return false }
    }
    private func visit(_ i: Int) {
        let stops = world.directory.stops
        selection = (i + stops.count) % stops.count
        camera = WorldCamera(stops[selection].camera)
        keys.removeAll()
        mode = .free
    }
    @objc private func chooseStop(_ item: NSMenuItem) { visit(item.tag) }
    @objc private func flyTo(_ item: NSMenuItem) {
        streetView = false
        if item.tag<0 {
            guard let field = world.referenceAirport else { return }
            camera = field.camera(from:Point(-880,1350),height:520,target:Point(0,220))
            mode = .free
        } else {
            stationView = item.tag>=100
            let m = metros[stationView ? item.tag-100:item.tag/2]
            pendingStation = stationView ? m.center:nil
            heading = m.angle + .pi/2
            look = -1.17
            pitch = 0.66
            altitude = 2950
            aircraft = m.center + Point(-sin(heading+Double(look)),cos(heading+Double(look)))*3550
            if stationView {
                aircraft = m.center
            } else if item.tag%2==1 {
                aircraft = m.airport+Point(-sin(m.airportAngle),cos(m.airportAngle))*1520
                heading = m.airportAngle + .pi/2
                look = -.pi/2
                pitch = 0.52
                altitude = 810
            }
            if cruise?.generation != .reference { cruise = EstuaryCruise(scene:world,generation:.reference) }
            mode = .cruise
        }
        keys.removeAll()
        running = true
    }
    @objc private func chooseCivicSite(_ item:NSMenuItem) {
        guard let site = item.representedObject as? CivicPass.Site else { return }
        camera = site.camera().0
        mode = .free
        keys.removeAll()
        running = true
    }
    @objc private func chooseHarbor(_ item:NSMenuItem) {
        if cruise?.generation != .reference { cruise = EstuaryCruise(scene:world,generation:.reference) }
        aircraft = RailPass.harborRegion
        streetView = false
        pendingStation = aircraft
        stationView = true
        mode = .cruise
        altitude = 2800
        keys.removeAll()
        running = true
    }
    @objc private func chooseRail(_ item:NSMenuItem) {
        let site = RailPass.sites(world.directory,streaming:false)[item.tag]
        camera = site.camera().0
        seconds = RailPass.arrival(site,directory:world.directory,data:world.buffer.contents())
        mode = .free
        keys.removeAll()
        running = true
    }
    @objc private func watchStreet(_ sender:Any?) {
        guard mode == .cruise, let stream = cruise,
              let shot = StreetView.nearest(to:aircraft,in:stream.snapshot()) else { NSSound.beep(); return }
        if !streetView { previousAltitude = altitude }
        stationView = true
        streetView = true
        pendingStation = nil
        aircraft = shot.point
        heading = Double(shot.camera.azimuth)
        look = 0
        altitude = shot.camera.eye.y
        pitch = shot.camera.tilt
        keys.removeAll()
        running = true
    }

    @objc private func changeLighting(_ item:NSMenuItem) {
        preset = LightPreset.allCases[item.tag]
        for choice in item.menu?.items ?? [] { choice.state = choice == item ? .on:.off }
    }

    func lightingMenu() -> NSMenu {
        let menu = NSMenu(title:"Lighting")
        for (index,light) in LightPreset.allCases.enumerated() {
            let item = menu.addItem(withTitle:light.rawValue,action:#selector(changeLighting(_:)),
                                    keyEquivalent:String(index+1))
            item.keyEquivalentModifierMask = [.command,.option]
            item.target = self
            item.tag = index
            item.state = light == preset ? .on:.off
        }
        return menu
    }

    func destinationMenu() -> NSMenu {
        let menu = NSMenu(title:"Destinations")
        menu.addItem(withTitle:"New random world",action:#selector(newWorld(_:)),keyEquivalent:"n").target = self
        menu.addItem(withTitle:"Watch a nearby crossing",action:#selector(watchStreet(_:)),keyEquivalent:"t").target = self
        let labels = ["Metropolis","Waterfront","Mountain range","Airfield","Market town","Unfiltered location"]
        for (index,label) in labels.enumerated() {
            let item = menu.addItem(withTitle:label,action:#selector(explore(_:)),keyEquivalent:"")
            item.target = self
            item.tag = index
        }
        menu.addItem(.separator())
        if world.cruiseOnly {
            menu.addItem(withTitle:"Load reference port and tours",action:#selector(referenceTour(_:)),keyEquivalent:"").target = self
            return menu
        }
        for (i,s) in world.directory.stops.enumerated() {
            let profile = world.profiles[s.name]!
            let label = s.name + "    ·    " + profile.scale.rawValue.capitalized + "  /  " +
                profile.density.rawValue.capitalized + "  /  " + profile.population.formatted()
            let item = menu.addItem(withTitle:label,action:#selector(chooseStop(_:)),keyEquivalent:"")
            item.tag = i
            item.target = self
        }
        menu.addItem(.separator())
        func addSites(_ title:String,_ sites:[CivicPass.Site]) {
            guard !sites.isEmpty else { return }
            let list = NSMenu(title:title)
            for site in sites {
                let item = list.addItem(withTitle:site.name,action:#selector(chooseCivicSite(_:)),keyEquivalent:"")
                item.representedObject = site
                item.target = self
            }
            menu.addItem(withTitle:title,action:nil,keyEquivalent:"").submenu = list
        }
        addSites("Parks and recreation",CivicPass.parks(world.directory,metro:false))
        addSites("Civic buildings and sports",CivicPass.facilities(world.directory,metro:false))
        let freight = NSMenu(title:"Intercity and freight")
        for (i,site) in RailPass.sites(world.directory,streaming:false).enumerated() {
            let item = freight.addItem(withTitle:site.name,action:#selector(chooseRail(_:)),keyEquivalent:"")
            item.tag = i
            item.target = self
        }
        if world.seed==1847 {
            let item = freight.addItem(withTitle:"Cruise harbor",action:#selector(chooseHarbor(_:)),keyEquivalent:"")
            item.target = self
        }
        menu.addItem(withTitle:freight.title,action:nil,keyEquivalent:"").submenu = freight
        let field = menu.addItem(withTitle:"Port region airport",action:#selector(flyTo(_:)),keyEquivalent:"6")
        field.target = self
        field.tag = -1
        // Historic benchmark flights use the reference generator.
        metros = MetroScale.destinations(seed:UInt32(world.seed))
        for (label,offset) in [("Cruise — metro regions",0),("Cruise — airports",1),("Cruise — rail stations",2)] {
            let group = menu.addItem(withTitle:label,action:nil,keyEquivalent:"")
            let list = NSMenu(title:label)
            for (i,m) in metros.enumerated() {
                let item = list.addItem(withTitle:m.reference+" scale",action:#selector(flyTo(_:)),keyEquivalent:"")
                item.tag = offset==2 ? 100+i:i*2+offset
                item.target = self
            }
            group.submenu = list
        }
        return menu
    }
    override func keyDown(with event: NSEvent) {
        if [18,19,20,21,22].contains(event.keyCode) && !loadReference() { return }
        let d = world.directory
        switch event.keyCode {
        case 123,124:
            if mode == .cruise { keys.insert(event.keyCode); return }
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
        case 22: // 6
            if let field = world.referenceAirport {
                camera = field.camera(from:Point(-880,1350),height:520,target:Point(0,220))
                mode = .free
            }
        case 23: // 5 resumes the streamed flight
            if stationView {
                if streetView {
                    altitude = max(700,previousAltitude)
                    pitch = 0.64
                    streetView = false
                }
                stationView = false
                pendingStation = nil
                running = true
                return
            }
            if cruise?.generation != .procedural { beginExploration(.city) }
        case 49: if !event.isARepeat { running.toggle() }
        case 24: speed = min(4,speed*2)
        case 27: speed = max(0.5,speed/2)
        case 0,1,2,13,12,14:
            if mode != .cruise { mode = .free }
            keys.insert(event.keyCode)
        default: super.keyDown(with:event)
        }
    }
    override func mouseDragged(with event: NSEvent) {
        if mode == .cruise {
            look += Float(event.deltaX)*0.004
            pitch = min(1.54,max(-0.25,pitch+Float(event.deltaY)*0.004))
            return
        }
        mode = .free
        camera.azimuth += Float(event.deltaX)*0.004
        camera.tilt = min(1.54,max(-1.45,camera.tilt + Float(event.deltaY)*0.004))
    }
    override func scrollWheel(with event: NSEvent) {
        if mode == .cruise {
            altitude = min(flight == nil ? 11500:12192,max(streetView ? 0:200,altitude-Float(event.scrollingDeltaY)*(streetView ? 0.6:12)))
            return
        }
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
            if let target = pendingStation,
               let tile = cruise?.snapshot().first(where:{ $0.column.index==EstuaryCruise.index(target) }) {
                pendingStation = nil
                if target==RailPass.harborRegion,let site = RailPass.harbor(tile) {
                    let (view,eye) = site.camera()
                    aircraft = tile.column.origin+eye
                    altitude = view.eye.y
                    heading = Double(view.azimuth)
                    look = 0
                    pitch = view.tilt
                    seconds = RailPass.arrival(site,directory:tile.directory,data:tile.buffer.contents())
                } else if let rail = tile.directory.metroRail, let line = rail.lines.first,
                   let site = CivicPass.stations(rail).first(where:{ $0.name=="Central" }) {
                    let (view,eye) = site.camera(0.82)
                    aircraft = tile.column.origin+eye
                    altitude = view.eye.y
                    heading = Double(view.azimuth)
                    look = 0
                    pitch = view.tilt
                    seconds = CivicPass.arrival(line,line.interchange)
                } else {
                    // A seed with no viable line retains the city overview.
                    stationView = false
                }
            }
            func held(_ key: UInt16) -> Float { keys.contains(key) ? 1:0 }
            let rudder = max(held(124),held(2))-max(held(123),held(0))
            heading = (heading+Double(dt*rudder)*0.57).remainder(dividingBy:2 * .pi)
            pitch = min(1.54,max(-0.25,pitch+dt*(held(13)-held(1))*0.64))
            altitude = min(flight == nil ? 11500:12192,max(streetView ? 0:200,altitude+dt*(held(14)-held(12))*(streetView ? 12:max(175,altitude*0.47))))
            let floor = cruise?.elevation(east:aircraft.x,south:aircraft.y) ?? 0
            altitude = max(altitude,floor+(streetView ? 2:135))
            camera = EstuaryCruise.camera(heading:heading,altitude:altitude,lookAngle:look)
            camera.tilt = pitch + max(0,atan2(altitude,7600)-0.64)*(1.54-pitch)/0.90
            let degrees = (Int((heading*180 / .pi).rounded())+360)%360
            label = stationView ? "Rail station · 5 to resume flight" : String(format:"Cruise · %03d° · %.1f km E  %.1f km S · %.0f m",degrees,aircraft.x/1000,aircraft.y/1000,altitude)
            if streetView { camera.fov = 48; label = "Street crossing · 5 to resume flight" }
            if cruise?.generation == .procedural { label = "Seed \(world.seed)  ·  " + label }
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
        let controls = mode == .cruise ? "A / D  Steer     W / S  Look     Q / E  Altitude     Drag  View     1  World" :
            "1  World     2  City     3  Channel     4  Creek     5  Cruise     6  Airport     ←  Towns  →"
        let title = "Estuary    /    \(label)    ·    \(running ? String(format:"%g×", speed) : "Paused")      |      \(controls)     Space  Pause     − / +  Speed"
        if window?.title != title { window?.title = title }
        guard let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let command = queue.makeCommandBuffer() else { return }
        do {
            renderer.lighting = preset.lighting
            flight?.lighting = renderer.lighting
            if let cruise {
                let velocity = stationView ? Point.zero:Point(sin(heading),-cos(heading))*(250*Double(speed))
                if let flight, altitude >= (flyingHigh ? 5200 : 6000) {
                    if !flyingHigh {
                        cruise.suspend()
                        renderer.releaseShadowMap()
                        flyingHigh = true
                    }
                    guard try flight.encode(command:command,target:pass,east:aircraft.x,south:aircraft.y,
                                            velocity:velocity,camera:camera) != nil else { return }
                } else {
                    if flyingHigh { flight?.suspend(); flyingHigh = false }
                    guard try renderer.encodeCruise(cruise,command:command,target:pass,east:aircraft.x,south:aircraft.y,
                        seconds:seconds,velocity:velocity,camera:camera)
                        else { return }
                }
                if running { aircraft += velocity*Double(dt) }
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
    @objc func showViewer(_ sender:Any?) {
        do {
            _ = try ReferenceStudio.shared.get()
            ReferenceViewer.show()
        } catch { NSApp.presentError(error) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let view else {
            showViewer(nil)
            NSApp.activate(ignoringOtherApps:true)
            return
        }
        let window = NSWindow(contentRect:view.bounds,styleMask:[.titled,.closable,.miniaturizable,.resizable],
                              backing:.buffered,defer:false)
        self.window = window
        window.isReleasedWhenClosed = false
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
        let arguments = CommandLine.arguments
        let wild = arguments.count == 1 || ["--streets","--journey","--inspect","--explore","--island","--island-flight","--survey"].contains(arguments[1])
        let raw = ProcessInfo.processInfo.environment["ESTUARY_SEED"] ??
            (wild ? String(UInt32.random(in:1...UInt32.max)):setting.trimmingCharacters(in:.whitespacesAndNewlines))
        guard let seed = UInt32(raw) else { throw WorldError.invalidScene }
        let asset = folder.appendingPathComponent("Port.esk")
        if arguments.count==2 && arguments[1]=="--building-viewer" {
            _ = try ReferenceStudio.shared.get()
            launch(view:nil)
            return
        }
        if arguments.count==3 && arguments[1]=="--airport-ops" {
            let scene = try EstuaryScene(device:device,cruiseAssets:asset,seed:seed)
            let renderer = try EstuaryRenderer(scene:scene,shader:folder.appendingPathComponent("World.metal"))
            let output = URL(fileURLWithPath:arguments[2],isDirectory:true)
            let pass = try AirportPass(renderer:renderer,seed:seed)
            try check(renderer,queue,output,mode:"--airport-ops",models:pass.shots,exhibits:pass.exhibits)
            try pass.write(to:output)
            return
        }
        if arguments.count==3 && arguments[1]=="--terminals" {
            let scene = try EstuaryScene(device:device,cruiseAssets:asset,seed:seed)
            let renderer = try EstuaryRenderer(scene:scene,shader:folder.appendingPathComponent("World.metal"))
            let pass = try TerminalPass(renderer:renderer,seed:seed)
            try check(renderer,queue,URL(fileURLWithPath:arguments[2],isDirectory:true),
                      mode:"--terminals",models:pass.shots,exhibits:pass.exhibits)
            return
        }
        if arguments.count==3 && arguments[1]=="--models" {
            let pass = ModelPass(seed:seed)
            let scene = try EstuaryScene(device:device,cruiseAssets:asset,seed:seed,models:pass.kit)
            let renderer = try EstuaryRenderer(scene:scene,shader:folder.appendingPathComponent("World.metal"))
            try check(renderer,queue,URL(fileURLWithPath:arguments[2],isDirectory:true),
                      mode:"--models",models:pass.shots)
            return
        }
        let scene = try wild ? EstuaryScene(device:device,cruiseAssets:asset,seed:seed) :
            EstuaryScene(device:device,url:asset,seed:seed)
        let renderer = try EstuaryRenderer(scene:scene,shader:folder.appendingPathComponent("World.metal"))
        if arguments.count == 3 && ["--streets","--journey","--inspect","--explore","--island","--island-flight","--survey","--check","--flight","--creek","--approaches","--cruise","--districts","--scout","--compass","--airfields","--ring-flight","--crossing","--turn","--evolution","--proof","--commons","--outings","--rail","--rail-flight","--freight-port"].contains(arguments[1]) {
            try check(renderer,queue,URL(fileURLWithPath:arguments[2],isDirectory:true),mode:arguments[1])
            return
        }
        launch(view:FlightView(renderer,queue))
    }

    @MainActor private static func launch(view:FlightView?) {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let delegate = Application()
        delegate.view = view
        let menu = NSMenu()
        let item = menu.addItem(withTitle:"Estuary",action:nil,keyEquivalent:"")
        item.submenu = NSMenu()
        item.submenu?.addItem(withTitle:"Quit Estuary",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let edit = NSMenu(title:"Edit")
        menu.addItem(withTitle:edit.title,action:nil,keyEquivalent:"").submenu = edit
        edit.addItem(withTitle:"Cut",action:#selector(NSText.cut(_:)),keyEquivalent:"x")
        edit.addItem(withTitle:"Copy",action:#selector(NSText.copy(_:)),keyEquivalent:"c")
        edit.addItem(withTitle:"Paste",action:#selector(NSText.paste(_:)),keyEquivalent:"v")
        edit.addItem(withTitle:"Select All",action:#selector(NSText.selectAll(_:)),keyEquivalent:"a")
        if let view {
            let destinations = menu.addItem(withTitle:"Destinations",action:nil,keyEquivalent:"")
            destinations.submenu = view.destinationMenu()
            menu.addItem(withTitle:"Lighting",action:nil,keyEquivalent:"").submenu = view.lightingMenu()
        }
        let windows = NSMenu(title:"Window")
        menu.addItem(withTitle:windows.title,action:nil,keyEquivalent:"").submenu = windows
        windows.addItem(withTitle:"Model Reference",action:#selector(Application.showViewer(_:)),
                        keyEquivalent:"b").target = delegate
        windows.addItem(withTitle:"Close",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        app.windowsMenu = windows
        app.mainMenu = menu
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    private static func check(_ renderer:EstuaryRenderer,_ queue:MTLCommandQueue,_ output:URL,mode:String,
                              models:[(String,WorldCamera,Float)] = [],
                              exhibits:[String:EstuaryRenderer.Exhibit] = [:]) throws {
        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        let d = renderer.scene.directory
        let hd = ["--streets","--journey","--inspect","--explore","--island","--island-flight","--survey","--districts","--compass","--airfields","--ring-flight","--crossing","--turn","--evolution","--proof","--commons","--outings","--rail","--rail-flight","--freight-port"].contains(mode)
        let w = !exhibits.isEmpty ? 1920:hd ? 1920:1280
        let h = !exhibits.isEmpty ? 1080:!models.isEmpty ? 960:hd ? 1080:720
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
        let wild = mode=="--streets" || mode=="--journey" || mode=="--inspect" || mode=="--explore" || mode=="--survey" || mode=="--island" || mode=="--island-flight"
        var shots = models
        if !wild && models.isEmpty {
            shots = d.stops.enumerated().map { ("Town-\($0.offset)",WorldCamera($0.element.camera),Float(0)) }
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
        let stream = EstuaryCruise(scene:renderer.scene,generation:wild ? .procedural:.reference)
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
        if mode=="--districts" || mode=="--scout" { shots = ReviewPasses.shots(d,scout:mode=="--scout") }
        var coordinates = [String:Point]()
        var journey: IntercityFlight?
        var roads = [(origin:Point,network:StreetNetworkMap)]()
        if mode=="--streets" {
            let target = try Exploration(seed:UInt32(d.seed),subject:.city).target
            try stream.prepare(east:target.x,south:target.y)
            let tiles = stream.snapshot()
            for index in 0..<6 {
                guard let shot = StreetView.nearest(to:target,in:tiles,skipping:index*7) else {
                    throw WorldError.invalidScene
                }
                let name = "Crossing-\(index)"
                shots.append((name,shot.camera,95-shot.phase))
                coordinates[name] = shot.point
                var above = shot.camera
                above.eye.y += 115
                above.tilt = 0.83
                shots.append((name+"-above",above,68-shot.phase))
                coordinates[name+"-above"] = shot.point
            }
        } else if mode=="--journey" {
            let env = ProcessInfo.processInfo.environment
            let trip = try IntercityFlight(seed:UInt32(d.seed),pair:env["ESTUARY_PAIR"])
            journey = trip
            let views = try trip.shots(Int(env["ESTUARY_FRAMES"] ?? "1920") ?? 1920)
            print("Seed",d.seed,trip.a.name,"to",trip.b.name,trip.a.location,trip.b.location)
            try JSONEncoder().encode(views).write(to:output.appendingPathComponent("cameras.json"))
            for view in views {
                shots.append((view.id,view.camera,view.seconds))
                coordinates[view.id] = view.point
            }
        } else if mode=="--inspect" {
            guard let path = ProcessInfo.processInfo.environment["ESTUARY_CAMERAS"] else { throw WorldError.invalidScene }
            for shot in try FlightCapture.load(path) {
                shots.append((shot.id,shot.camera,shot.seconds))
                coordinates[shot.id] = shot.point
            }
        } else if mode=="--island" || mode=="--island-flight" {
            // Use the survey and the production stream, including the
            // mainland approach. The default fixture uses seed 1847.
            let env = ProcessInfo.processInfo.environment
            let x = Int(env["ESTUARY_COLUMN"] ?? "5") ?? 5
            let y = Int(env["ESTUARY_ROW"] ?? "30") ?? 30
            var directory = d
            let column = CruiseColumn(x,row:y,directory:&directory,procedural:true)
            guard let field = column.airport, let project = field.reclamation else { throw WorldError.invalidScene }
            func shot(_ name:String,_ from:Point,_ height:Double,_ aim:Point,_ time:Float = 0) {
                var cam = field.camera(from:from,height:height,target:aim)
                coordinates[name] = column.origin+field.world(from)
                cam.eye = SIMD3(0,Float(field.elevation+height),0)
                shots.append((name,cam,63+time))
            }
            let coast = field.halfSize.y+project.bridgeLength
            if mode=="--island" {
                shot("island-overview",Point(-2390,coast+1320),4750,Point(0,800))
                shot("island-bridge",Point(-530,coast-475),490,Point(0,3000))
                shot("island-shore",Point(4080,-4630),2620,Point(0,525))
                shot("island-access",Point(369,coast-700),436,Point(0,coast+90))
                shot("island-terminal",Point(-670,-1300),970,Point(0,22))
                let mid = (coast-2520)/2
                shot("island-plan",Point(0,mid+3),coast+3750,Point(0,mid))
                shot("island-field",Point(0,-225),5700,Point(0,-228))
                if field.crossingLayout == .parallel {
                    shot("island-channel",Point(1930,-1830),262,Point(760,-1600))
                } else {
                    shot("island-channel",Point(-3390,-3420),1380,Point(-1310,-1150))
                }
            } else {
                for i in 0..<432 {
                    let t = Double(i%144)/144
                    let name = String(format:"Island-%04d",i)
                    let seconds = Float(i)/24
                    switch i/144 {
                    case 0: shot(name,Point(-2690+2710*t,coast+1750-1360*t),4090-1360*t,Point(0,598-275*t),seconds)
                    case 1: shot(name,Point(2410-1450*t,-1940+305*t),562-298*t,Point(560-1150*t,-1510),seconds)
                    default: shot(name,Point(893-1470*t,1780-916*t),1420-728*t,Point(91-270*t,87),seconds)
                    }
                }
            }
        } else if wild {
            let requested = ProcessInfo.processInfo.environment["ESTUARY_SUBJECT"] ?? "city"
            guard let subject = Exploration.Subject(rawValue:requested) else { throw WorldError.invalidScene }
            let path = try Exploration(seed:UInt32(d.seed),subject:subject)
            let key = EstuaryCruise.index(path.target)
            print("Seed",d.seed,subject.rawValue,"aim",path.target,"key",key)
            fflush(stdout)
            for i in mode=="--survey" ? [0,96,191] : Array(0..<192) {
                let (p,cam) = path.view(at:Double(i)/24-4)
                let name = String(format:"World-%04d",i)
                shots.append((name,cam,Float(i)/24+42))
                coordinates[name] = p
            }
        }
        if mode=="--ring-flight" {
            shots.removeAll()
            let regions = MetroScale.destinations(seed:UInt32(d.seed))
            for (index,profile) in [2,1,8].enumerated() {
                guard let m = regions.first(where:{ $0.profile == profile }) else { throw WorldError.invalidScene }
                let key = EstuaryCruise.index(m.airport)
                var directory = d
                let column = CruiseColumn(key.x,row:key.y,directory:&directory)
                guard let field = column.airport, field.family.isRing else { throw WorldError.invalidScene }
                // Three eight-second passes. Use the surveyed field transform
                // in the streamed city, with regular moving ground traffic.
                for frame in 0..<192 {
                    let t = Double(frame)/192
                    let name = String(format:"Ring-%04d",index*192+frame)
                    let from = [Point(-1120+1460*t,-1140+380*t), Point(-1310+1590*t,1100-360*t),
                                Point(-1750+1970*t,-1540+530*t)][index]
                    let aim = [Point(-315+465*t,-64),Point(-467+614*t,-117),Point(-460+665*t,-166)][index]
                    let height = [1120-465*t,1170-500*t,1710-839*t][index]
                    var cam = field.camera(from:from,height:height,target:aim)
                    coordinates[name] = column.origin+field.world(from)
                    cam.eye = SIMD3(0,Float(field.elevation+height),0)
                    shots.append((name,cam,Float(frame)/24+63))
                }
            }
        }
        if mode=="--compass" || mode=="--airfields" || mode=="--crossing" || mode=="--turn" {
            shots.removeAll()
            guard let airport = renderer.scene.referenceAirport else { throw WorldError.invalidScene }
            if mode=="--compass" {
                for (index,shot) in [(Point(-920,1330),530.0),(Point(500,3090),1880),
                                     (Point(100,625),157),(Point(-2120,-840),223)].enumerated() {
                    shots.append(("Airport-"+String(index),airport.camera(from:shot.0,height:shot.1,target:Point(0,155)),77))
                }
                for i in [1,5,8] {
                    shots.append((d.stops[i].name,WorldCamera(d.stops[i].camera),47))
                }
                for m in MetroScale.destinations(seed:UInt32(d.seed)) {
                    let name = m.reference
                    let yaw = m.angle+0.42
                    coordinates[name] = m.center+Point(-sin(yaw),cos(yaw))*3600
                    shots.append((name,WorldCamera(eye:SIMD3(0,2120,0),azimuth:Float(yaw),tilt:0.54,fov:56),48))
                    if (2...4).contains(m.profile) {
                        let name = "Airfield-"+m.reference
                        let theta = m.airportAngle
                        coordinates[name] = m.airport+Point(-sin(theta),cos(theta))*2150
                        shots.append((name,WorldCamera(eye:SIMD3(0,1280,0),azimuth:Float(theta),tilt:0.545,fov:57),87))
                    }
                }
                for (name,p,h,azimuth,pitch) in [("Corner",Point(16384,-16384),4650.0,0.58,0.84),
                    ("Airport-Cruise",Point(-7525,11600),1300,-0.29,0.51),
                    ("Neighborhood",Point(4890,-7040),685,0.64,0.66),
                    ("Downtown",Point(-1080,1480),590,0.66,0.32)] {
                    coordinates[name] = p
                    shots.append((name,WorldCamera(eye:SIMD3(0,Float(h),0),azimuth:Float(azimuth),tilt:Float(pitch),fov:54),42))
                }
            } else if mode=="--turn" {
                for i in 0..<288 {
                    // A quartering flight at 250 m/s. The aircraft reaches
                    // a four-square corner six seconds into its bank.
                    let t = Double(i)/24-6, name = String(format:"Turn-%04d",i)
                    let start = Double.pi/4, yaw = start-0.096*t
                    let arc = Point(cos(yaw)-cos(start),sin(yaw)-sin(start))*(250/0.096)
                    coordinates[name] = Point(16384,-16384)+arc
                    let cam = WorldCamera(eye:SIMD3(0,3460,0),azimuth:Float(yaw-0.35),tilt:0.87,fov:57)
                    shots.append((name,cam,Float(t)+117))
                }
            } else if mode=="--airfields" {
                for i in 0..<288 {
                    let t = Double(i)/24
                    let pos = Point(-1480+178*t,1010-19*t)
                    let target = Point(-440+78*t,108)
                    shots.append((String(format:"Airport-%04d",i),airport.camera(from:pos,height:396-14*t,target:target),Float(t)+76))
                }
            } else {
                for i in 0..<288 {
                    let t = Double(i)/24, name = String(format:"Metro-%04d",i)
                    coordinates[name] = Point(-1750,1900)+Point(209,-108)*t
                    shots.append((name,WorldCamera(eye:SIMD3(0,1080,0),azimuth:Float(0.67-t*0.111),tilt:0.44,fov:55),Float(t)+32))
                }
            }
        }
        if mode=="--evolution" || mode=="--proof" {
            try EvolutionPass.prepare(d,scout:mode=="--proof",path:output,shots:&shots,coordinates:&coordinates)
        }
        if ["--commons","--outings","--rail","--rail-flight"].contains(mode) {
            try stream.prepare(east:0,south:0)
            guard let core = stream.snapshot().first(where:{ $0.column.index == .zero }) else {
                throw WorldError.invalidScene
            }
            if mode.hasPrefix("--rail") {
                RailPass.prepare(renderer.scene,tile:core,movie:mode=="--rail-flight",shots:&shots,coordinates:&coordinates)
            } else {
                CivicPass.prepare(d,metro:core.directory,movie:mode=="--outings",shots:&shots,coordinates:&coordinates)
            }
        }
        if mode=="--freight-port" {
            let point = RailPass.harborRegion
            try stream.prepare(east:point.x,south:point.y)
            guard let tile = stream.snapshot().first(where:{ $0.column.origin==point }),
                  let site = RailPass.harbor(tile) else { throw WorldError.invalidScene }
            let time = RailPass.arrival(site,directory:tile.directory,data:tile.buffer.contents())
            shots.removeAll()
            for k in 0..<168 {
                let name = String(format:"Harbor-%04d",k)
                let (camera,eye) = site.camera(Double(k)/167)
                coordinates[name] = point+eye
                shots.append((name,camera,time+Float(k)/24))
            }
        }
        if !wild && models.isEmpty {
            print(renderer.scene.forestTreeCount,"conifers,",renderer.scene.creeks.count,"creeks")
            for site in d.stops.dropFirst() {
                let a = renderer.scene.addresses.filter { $0.site==site.i }
                print(site.name,a.count,"addresses, up to",a.map(\.floors).max() ?? 0,"floors")
            }
            print(renderer.scene.regionalBuildingCount,"regional building volumes,",renderer.scene.regionalStreetCount,"streets")
        }
        var reported = Set<RegionIndex>()
        let aerial = mode == "--inspect" && ProcessInfo.processInfo.environment["ESTUARY_AERIAL"] == "1"
        let flight = aerial ? try EstuaryFlight(scene:renderer.scene,
            shader:Bundle.main.resourceURL!.appendingPathComponent("Flight.metal")) : nil
        let lighting = LightPreset.initial.lighting
        renderer.lighting = lighting
        flight?.lighting = lighting
        for (name,cam,t) in shots {
            try autoreleasepool {
                guard let command = queue.makeCommandBuffer() else { throw WorldError.renderFailed }
                if let exhibit = exhibits[name] {
                    renderer.lighting = name.hasSuffix("-dusk") ? .dusk:lighting
                    try renderer.encode(exhibit,command:command,target:target,camera:cam,seconds:t)
                } else if let flight, let p = coordinates[name] {
                    try flight.prepare(east:p.x,south:p.y,camera:cam)
                    guard let frame = try flight.encode(command:command,target:target,east:p.x,south:p.y,camera:cam)
                    else { throw WorldError.renderFailed }
                    print(name,frame,flight.statistics)
                } else if let p = coordinates[name] {
                    try stream.prepare(east:p.x,south:p.y)
                    if wild {
                        for tile in stream.snapshot() where reported.insert(tile.column.index).inserted {
                            if let trip = journey, let network = tile.directory.streetNetwork,
                               tile.column.index==EstuaryCruise.index(trip.a.location) ||
                               tile.column.index==EstuaryCruise.index(trip.b.location) {
                                roads.append((tile.column.origin,network))
                                print("Street graph",tile.column.index,network.regionalJunctions,"junctions",
                                      network.connectors,"links",network.bridgeConnectors,"elevated links",network.crossTownLinks,"shortcuts",
                                      network.servedMetres,"of",network.metroMetres,"metres served")
                            }
                            print("Loaded",tile.column.index,tile.buildings,"buildings",tile.column.populations,
                                  "airport",tile.column.airport != nil,"repairs",tile.repairs,"warnings",tile.validation.warnings)
                        }
                    }
                    if mode=="--compass",let tile = stream.snapshot().first {
                        print(name,tile.column.index,tile.metroBuildings,"metro buildings",tile.generationTime,"s",stream.statistics)
                    }
                    guard try renderer.encodeCruise(stream,command:command,target:target,east:p.x,south:p.y,
                        seconds:t,velocity:.zero,camera:cam) else { throw WorldError.renderFailed }
                } else if name.hasPrefix("Cruise-") {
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
                      let jpeg = NSBitmapImageRep(cgImage:cg).representation(using:.jpeg,properties:[.compressionFactor:exhibits.isEmpty ? 0.94:0.83])
                    else { throw WorldError.renderFailed }
                try jpeg.write(to:output.appendingPathComponent(name+".jpg"))
            }
        }
        if let trip = journey {
            guard let path = StreetNetworkMap.route(from:trip.a.location,to:trip.b.location,tiles:roads),
                  let first = path.first, let last = path.last,
                  simd_distance(first,trip.a.location)<250, simd_distance(last,trip.b.location)<250
            else { throw WorldError.invalidScene }
            let length = zip(path,path.dropFirst()).reduce(0.0) { $0+simd_distance($1.0,$1.1) }
            print("Road route",path.count,"vertices",length,"metres. Cache",stream.statistics)
            try JSONEncoder().encode(path).write(to:output.appendingPathComponent("road.json"))
        }
        print("Verified",shots.count,"frames on",queue.device.name,"for seed",d.seed)
    }
}

extension AirportPlan {
    func camera(from point: Point,height: Double,target: Point) -> WorldCamera {
        let p = world(point), delta = world(target)-p
        return WorldCamera(eye:SIMD3(Float(p.x),Float(elevation+height),Float(p.y)),
                           azimuth:Float(atan2(delta.x,-delta.y)),tilt:Float(atan2(height,simd_length(delta))),fov:51)
    }
}
