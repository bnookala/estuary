import AppKit
import SwiftUI

// Use the property wrapper on both macro-based and older SwiftUI SDKs.
private typealias ViewState<Value> = State<Value>
private let teal = Color(red:0.02,green:0.39,blue:0.38)
private let ink = Color(red:0.10,green:0.18,blue:0.20)
private let paper = Color(red:0.96,green:0.97,blue:0.97)

@MainActor
enum ReferenceViewer {
    private static let selection = ReferenceSelection()
    private static var window: NSWindow?

    @discardableResult static func show() -> NSWindow {
        if let window {
            window.makeKeyAndOrderFront(nil)
            return window
        }

        let screen = NSScreen.main?.visibleFrame.size ?? NSSize(width:1360,height:840)
        let size = NSSize(width:min(1360,screen.width-32),height:min(820,screen.height-64))
        let window = NSWindow(contentRect:NSRect(origin:.zero,size:size),
                              styleMask:[.titled,.closable,.miniaturizable,.resizable],
                              backing:.buffered,defer:false)
        window.title = "Estuary — Model Reference"
        window.appearance = NSAppearance(named:.aqua)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView:ReferencePanel(selection:selection))
        host.sizingOptions = []
        window.contentView = host
        window.contentMinSize = NSSize(width:980,height:560)
        window.center()
        window.setFrameAutosaveName("EstuaryModelReference")
        window.makeKeyAndOrderFront(nil)
        self.window = window
        return window
    }
}

private enum ReferenceMode: String, CaseIterable {
    case base = "Base"
    case composed = "Composed"
    case compare = "Compare"
}

@MainActor
private final class ReferenceSelection: ObservableObject {
    @Published var design = ReferenceDesign()
    @Published var mode = ReferenceMode.composed
    private var lastSite: ReferenceSite?
    private var otherSeed: UInt32?

    var showingSites: Bool {
        get { design.site != nil }
        set {
            guard newValue != showingSites else { return }
            let current = design.seed
            design.seed = otherSeed ?? (current == 1847 ? 5279:current)
            otherSeed = current
            if newValue {
                design.site = lastSite ?? .house
            } else {
                lastSite = design.site
                design.site = nil
            }
        }
    }

    func updateVariation(_ update:(inout ReferenceDesign) -> Void) {
        update(&design)
        if mode == .base { mode = .composed }
    }
}

private struct ReferencePanel: View {
    @ObservedObject var selection: ReferenceSelection

    var body: some View {
        HStack(spacing:0) {
            VStack(spacing:0) {
                Picker("Model type",selection:$selection.showingSites) {
                    Text("Buildings").tag(false)
                    Text("Sites").tag(true)
                }
                .labelsHidden().pickerStyle(.segmented).padding(16)
                if selection.showingSites {
                    SiteList(site:$selection.design.site)
                    if selection.design.field(base:false) != nil {
                        Divider()
                        VStack(alignment:.leading,spacing:10) {
                            Picker("Flow",selection:Binding(
                                get:{ selection.design.reversedFlow },
                                set:{ value in selection.updateVariation { $0.reversedFlow = value } }
                            )) {
                                Text("Auto").tag(Bool?.none)
                                Text("East").tag(Bool?.some(false))
                                Text("West").tag(Bool?.some(true))
                            }
                            Stepper(value:Binding(
                                get:{ selection.design.declination },
                                set:{ value in selection.updateVariation { $0.declination = value } }
                            ),in:-45...45,step:1) {
                                let v = selection.design.declination
                                Text("Variation \(Int(abs(v)))° \(v < 0 ? "W":"E")").monospacedDigit()
                            }.help("Magnetic declination, measured east from map north")
                        }.padding(14)
                    }
                    if selection.design.site?.airport(seed:selection.design.seed)?.family.largeSite == true {
                        Divider()
                        Toggle("Reclaimed island",isOn:Binding(
                            get:{ selection.design.island },
                            set:{ value in selection.updateVariation { $0.island = value } }
                        )).padding([.top,.horizontal],14)
                        Picker("Runways",selection:Binding(
                            get:{ selection.design.crossing },
                            set:{ value in selection.updateVariation { $0.crossing = value } }
                        )) {
                            Text("Default").tag(AirportPlan.CrossingLayout?.none)
                            Text("Parallel").tag(AirportPlan.CrossingLayout?.some(.parallel))
                            Text("Grid").tag(AirportPlan.CrossingLayout?.some(.grid))
                            Text("Diagonal").tag(AirportPlan.CrossingLayout?.some(.diagonal))
                            Text("Offset").tag(AirportPlan.CrossingLayout?.some(.offset))
                        }
                        .padding(14)
                    }
                } else {
                    BuildingList(building:$selection.design.building)
                }
                Divider()
                SeedControl(seed:selection.design.seed) { value in
                    selection.updateVariation { $0.seed = value }
                }
                .id(selection.showingSites).padding(16)
            }
            .frame(width:226).background(paper)
            Divider()
            ReferenceStage(design:selection.design,mode:$selection.mode).id(selection.showingSites)
            if !selection.showingSites {
                Divider()
                Inspector(design:Binding(get:{ selection.design },set:{ value in
                    selection.updateVariation { $0 = value }
                }))
                .frame(width:300)
            }
        }
        .background(.white).tint(teal)
    }
}

private struct BuildingList: View {
    @Binding var building: BuildingUse

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:2) {
                section("Housing",[.house,.townhouse,.apartment])
                section("Commercial",[.shop,.office,.hotel,.workshop])
                section("Public services",[.school,.university,.library,.civic,.fire,.police,.hospital])
            }.padding(.horizontal,10).padding(.bottom,12)
        }
        .accessibilityLabel("Building models")
    }

    private func section(_ title:String,_ buildings:[BuildingUse]) -> some View {
        VStack(alignment:.leading,spacing:1) {
            Text(title).font(.callout.weight(.semibold)).foregroundStyle(ink.opacity(0.68))
                .padding(.leading,9).padding(.top,8).padding(.bottom,4)
            ForEach(buildings,id:\.self) { item in
                ReferenceRow(title:item.rawValue,icon:icon(item),selected:building==item) { building=item }
            }
        }
    }

    private func icon(_ item:BuildingUse) -> String {
        switch item {
        case .house: return "house"
        case .townhouse: return "building"
        case .apartment: return "building.2"
        case .shop: return "bag"
        case .office: return "briefcase"
        case .hotel: return "bed.double"
        case .workshop: return "hammer"
        case .school: return "backpack"
        case .university: return "graduationcap"
        case .library: return "books.vertical"
        case .civic: return "building.columns"
        case .fire: return "flame"
        case .police: return "shield"
        case .hospital: return "cross.case"
        }
    }
}

private struct ReferenceRow: View {
    let title: String
    var icon: String?
    let selected: Bool
    let choose: () -> Void

    var body: some View {
        Button(action:choose) {
            HStack(spacing:9) {
                if let icon { Image(systemName:icon).frame(width:17).foregroundStyle(selected ? Color.white:teal) }
                Text(title).fontWeight(selected ? .semibold:.regular)
                Spacer(minLength:0)
            }
            .foregroundStyle(selected ? .white:ink)
            .padding(.horizontal,9).frame(height:32)
            .background(selected ? teal:.clear,in:RoundedRectangle(cornerRadius:7))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected:[])
    }
}

private struct SiteList: View {
    @Binding var site: ReferenceSite?
    @ViewState private var query = ""

    var body: some View {
        let matches = ReferenceSite.allCases.filter { query.isEmpty || $0.rawValue.localizedStandardContains(query) }
        HStack {
            Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
            TextField("Find a site",text:$query)
                .textFieldStyle(.plain)
                .onExitCommand { query = "" }
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName:"xmark.circle.fill") }
                    .buttonStyle(.plain).accessibilityLabel("Clear search")
            }
        }
        .padding(7).background(.white,in:RoundedRectangle(cornerRadius:7)).padding(.horizontal,16)
        ScrollView {
            LazyVStack(spacing:1) {
                ForEach(matches,id:\.self) { item in
                    ReferenceRow(title:item.rawValue,selected:site==item) { site=item }
                }
            }.padding(10)
        }
        .accessibilityLabel("Assembled sites")
        .overlay { if matches.isEmpty { Text("No matching sites").foregroundStyle(.secondary) } }
    }
}

/// Keep partial input out of the scene. Applying a seed or shuffling should
/// trigger just one rebuild, even when a ten-digit seed is typed by hand.
private struct SeedControl: View {
    let seed: UInt32
    let apply: (UInt32) -> Void
    @ViewState private var draft: String?
    @FocusState private var focused: Bool

    private var entry: String { draft ?? String(seed) }
    private var number: UInt32? { UInt32(entry.trimmingCharacters(in:.whitespacesAndNewlines)) }

    private func commit(_ value:UInt32) {
        draft = nil
        focused = false
        apply(value)
    }

    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack(spacing:8) {
                Text("Seed")
                TextField("Seed",text:Binding(get:{ entry },set:{ draft = $0 }))
                    .font(.system(.body,design:.monospaced))
                    .textFieldStyle(.roundedBorder)
                    .focused($focused)
                    .onSubmit { if let number { commit(number) } }
                    .onExitCommand { draft = nil; focused = false }
                Button("Apply") { if let number { commit(number) } }
                    .disabled(number == nil || draft == nil)
            }
            if number == nil {
                Text("Enter a seed from 0 to 4294967295.")
                    .font(.callout).foregroundStyle(.red)
            }
            Button {
                var next = UInt32.random(in:0...UInt32.max)
                if next == seed { next &+= 1 }
                commit(next)
            } label: {
                Label("New variation",systemImage:"shuffle")
                    .fontWeight(.semibold).frame(maxWidth:.infinity).padding(.vertical,9)
                    .foregroundStyle(.white).background(teal,in:RoundedRectangle(cornerRadius:8))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut("r")
            .help("Choose a new seed and keep pinned components (⌘R)")
        }
    }
}

private struct ReferenceStage: View {
    let design: ReferenceDesign
    @Binding var mode: ReferenceMode
    @ViewState private var airfieldView = AirfieldView.whole
    @ViewState private var light = LightPreset.initial
    @ViewState private var yaw = 0.43
    @ViewState private var pitch: Double
    @ViewState private var zoom = 1.0
    @ViewState private var cue = FlightCue()
    @ViewState private var speed = 1.0

    init(design:ReferenceDesign,mode:Binding<ReferenceMode>) {
        self.design = design
        _mode = mode
        _pitch = ViewState(initialValue:design.site == nil ? 0.24:0.55)
    }

    private var title: String { design.site?.rawValue ?? design.building.rawValue }

    private var airport: AirportPlan? {
        design.field(base:mode == .base)
    }

    private var heading: some View {
        VStack(alignment:.leading,spacing:3) {
            Text(title).font(.system(size:21,weight:.semibold))
            if let airport {
                let layout = airport.layout
                let strips = airport.runways.count, halls = layout.hallCount
                Text("\(strips) runway\(strips == 1 ? "" : "s") · \(halls) terminal\(halls == 1 ? "" : "s") · \(layout.contactStands) gates")
                    .foregroundStyle(.secondary)
            } else {
                Text(design.site == nil ? design.neighborhood.rawValue:"Assembled site")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var selector: some View {
        Picker("View",selection:$mode) {
            ForEach(ReferenceMode.allCases,id:\.self) { value in Text(value.rawValue).tag(value) }
        }
        .labelsHidden().pickerStyle(.segmented).frame(width:252)
    }

    var body: some View {
        VStack(spacing:0) {
            ViewThatFits(in:.horizontal) {
                HStack { heading.fixedSize(); Spacer(minLength:16); selector }
                VStack(alignment:.leading,spacing:10) { heading; selector }
                    .frame(maxWidth:.infinity,alignment:.leading)
            }
            .padding(.horizontal,20).padding(.vertical,16)
            Divider()
            GeometryReader { frame in
                let layout = frame.size.width >= frame.size.height * 0.95
                    ? AnyLayout(HStackLayout(spacing:0)):AnyLayout(VStackLayout(spacing:0))
                layout {
                    if mode != .composed { viewport(base:true) }
                    if mode == .compare { Divider() }
                    if mode != .base { viewport(base:false) }
                }
            }
            Divider()
            if let airport {
                let reverse = (mode == .base ? nil:design.reversedFlow) ?? (airport.seed & 1 == 1)
                HStack {
                    Text("Active   " + airport.activeRunways.map { airport.designator($0,reverse:reverse) }
                        .joined(separator:"  ·  ")).monospacedDigit().fontWeight(.medium)
                    Spacer()
                    Menu("Jump to") {
                        cueButton("Short final",.landing)
                        cueButton("Taxi in",.taxiIn)
                        cueButton("At the gate",.parked)
                        cueButton("Pushback",.pushback)
                        cueButton("Departure queue",.queue)
                        cueButton("Hold short",.holdShort)
                        cueButton("Line up",.lineUp)
                        cueButton("Takeoff",.takeoff)
                        cueButton("Climb",.climb)
                    }.fixedSize()
                    Divider().frame(height:17)
                    Picker("Traffic speed",selection:$speed) {
                        Text("Pause").tag(0.0)
                        Text("1×").tag(1.0)
                        Text("8×").tag(8.0)
                        Text("32×").tag(32.0)
                    }.labelsHidden().pickerStyle(.segmented).frame(width:216)
                }.padding(.horizontal,16).frame(height:42)
            }
            cameraBar.padding(.horizontal,16).frame(height:48)
        }
    }

    private func cueButton(_ title:String,_ phase:AirportTraffic.Phase) -> some View {
        Button(title) {
            cue = FlightCue(phase:phase,revision:cue.revision+1)
            if airfieldView != .follow {
                airfieldView = .follow
                zoom = 1
                yaw = 0.55
                pitch = 0.44
            }
        }
    }

    private func viewport(base:Bool) -> some View {
        var badge: String
        if design.site == nil {
            badge = base ? "Base shell":"Composed"
        } else {
            badge = base ? "Base · 1847":"Composed · \(design.seed)"
        }
        if let plan = design.site?.airport(seed:design.seed,crossing:base ? nil:design.crossing,island:!base && design.island), plan.family.largeSite {
            badge += " · " + plan.crossingLayout.rawValue.capitalized
            if plan.reclamation != nil { badge += " · Island" }
        }
        return ReferenceViewport(design:design,base:base,airfieldView:airport == nil ? .whole:airfieldView,
                                 cue:cue,speed:speed,lighting:light.lighting,yaw:$yaw,pitch:$pitch,zoom:$zoom)
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .clipped()
            .accessibilityLabel("\(title), \(badge)")
            .overlay(alignment:.topLeading) {
                if mode == .compare || design.site != nil {
                    Text(badge).font(.callout.weight(.semibold))
                        .foregroundStyle(base ? ink:teal)
                        .padding(.horizontal,10).padding(.vertical,5)
                        .background(.white.opacity(0.92),in:RoundedRectangle(cornerRadius:6))
                        .padding(14).allowsHitTesting(false)
                }
            }
    }

    private var cameraBar: some View {
        HStack(spacing:10) {
            ViewThatFits(in:.horizontal) {
                Text("Drag to orbit · Scroll to zoom")
                Text("Drag to orbit")
                Image(systemName:"rotate.3d").help("Drag to orbit and scroll to zoom")
            }
            .font(.callout).foregroundStyle(.secondary)
            Spacer(minLength:0)
            if airport != nil {
                Picker("Focus",selection:Binding(get:{ airfieldView },set:{ view in
                    airfieldView = view
                    zoom = 1
                    yaw = view == .station ? .pi-0.56:0.24
                    pitch = view == .station ? 0.56:view == .runway || view == .follow ? 0.32:0.69
                    if view == .runway {
                        let west = (mode == .base ? nil:design.reversedFlow) ?? ((airport?.seed ?? 1) & 1 == 1)
                        yaw = west ? 1.56:-1.56
                    }
                })) {
                    ForEach(AirfieldView.allCases,id:\.self) { view in Text(view.rawValue).tag(view) }
                }
                .labelsHidden().pickerStyle(.menu).frame(width:114)
            }
            Picker("Lighting",selection:$light) {
                ForEach(LightPreset.allCases,id:\.self) { Text($0.rawValue).tag($0) }
            }
            .labelsHidden().frame(width:84).help("Scene lighting")
            Button("Front") { yaw = 0; pitch = 0.05 }
            Button("Top") { yaw = 0; pitch = airport == nil ? 1.35:.pi/2 }
            Divider().frame(height:18)
            Button { zoom = max(0.5,zoom / 1.2) } label: { Image(systemName:"minus") }
                .accessibilityLabel("Zoom out").disabled(zoom <= 0.5)
            Text("\(Int((100 * zoom).rounded()))%").monospacedDigit().frame(width:39)
            Button { zoom = min(3,zoom * 1.2) } label: { Image(systemName:"plus") }
                .accessibilityLabel("Zoom in").disabled(zoom >= 3)
            Button {
                airfieldView = .whole
                yaw = 0.43
                pitch = design.site == nil ? 0.24:0.55
                zoom = 1
            } label: {
                Image(systemName:"arrow.counterclockwise")
            }
            .keyboardShortcut("0").help("Reset camera (⌘0)").accessibilityLabel("Reset camera")
        }
        .buttonStyle(.borderless)
    }
}

private struct Inspector: View {
    @Binding var design: ReferenceDesign

    var body: some View {
        let style = design.style
        let pins = $design.overrides
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                Text("Neighborhood").font(.headline)
                Picker("Neighborhood",selection:$design.neighborhood) {
                    ForEach(Neighborhood.allCases,id:\.self) { area in
                        Text(area.rawValue).tag(area)
                    }
                }
                .labelsHidden().pickerStyle(.menu).frame(maxWidth:.infinity,alignment:.leading)
                Divider()
                HStack {
                    Text("Components").font(.headline)
                    Spacer()
                    Button("Unpin all") { design.overrides = .init() }
                        .buttonStyle(.borderless).disabled(design.overrides == .init())
                }
                ComponentChoice(title:"Material",resolved:style.material,selection:pins.material)
                ComponentChoice(title:"Wall color",resolved:style.color,selection:pins.color)
                HStack(spacing:6) {
                    ForEach(FacadeColor.allCases,id:\.self) { color in
                        swatch(color,selected:color == style.color)
                    }
                }
                ComponentChoice(title:"Windows",resolved:style.windows,selection:pins.windows)
                ComponentChoice(title:"Balconies",resolved:style.balconies,selection:pins.balconies)
                ComponentChoice(title:"Entrance",resolved:style.entrance,selection:pins.entrance)
                ComponentChoice(title:"Accent",resolved:style.accent,selection:pins.accent)
                ComponentChoice(title:"Roof",resolved:style.roof,selection:pins.roof)
                Text("Pin a component to keep it across variations. Auto follows the building and neighborhood.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Divider()
                Text("Composed palette").font(.headline)
                HStack(spacing:8) {
                    sample("Walls",style.color.rgb)
                    sample("Trim",style.trim)
                    sample("Roof",style.roofColor)
                }
            }
            .padding(18)
        }
    }

    private func swatch(_ color:FacadeColor,selected:Bool) -> some View {
        Button {
            design.overrides.color = color
        } label: {
            Circle().fill(tint(color.rgb))
                .overlay { Circle().stroke(ink.opacity(0.15)) }
                .overlay { if selected { Circle().inset(by:-2).stroke(teal,lineWidth:2) } }
                .aspectRatio(1,contentMode:.fit)
        }
        .buttonStyle(.plain).help("Pin \(color.rawValue)")
        .accessibilityLabel("Pin \(color.rawValue)")
        .accessibilityAddTraits(selected ? .isSelected:[])
    }

    private func sample(_ name:String,_ value:Int) -> some View {
        VStack(alignment:.leading,spacing:5) {
            RoundedRectangle(cornerRadius:5).fill(tint(value)).frame(height:29)
            Text(name).font(.callout)
            Text(String(format:"#%06X",value)).font(.system(.caption,design:.monospaced))
                .foregroundStyle(.secondary).textSelection(.enabled)
        }
    }

    private func tint(_ value:Int) -> Color {
        Color(red:Double((value >> 16) & 255)/255,green:Double((value >> 8) & 255)/255,blue:Double(value & 255)/255)
    }
}

/// An automatic choice displays the value in the actual model. Pinning
/// captures that value without having to find it again in the menu.
private struct ComponentChoice<Value: Hashable & RawRepresentable & CaseIterable>: View where Value.RawValue == String {
    let title: String
    let resolved: Value
    @Binding var selection: Value?

    private var pinned: Bool { selection != nil }

    private func name(_ value:Value) -> String {
        let raw = value.rawValue
        return raw.prefix(1).uppercased() + raw.dropFirst()
    }

    var body: some View {
        HStack(spacing:8) {
            Text(title)
            Spacer(minLength:0)
            Picker(title,selection:$selection) {
                Text(pinned ? "Auto":"Auto · \(name(resolved))").tag(Value?.none)
                Divider()
                ForEach(Array(Value.allCases),id:\.self) { value in
                    Text(name(value)).tag(Optional(value))
                }
            }
            .labelsHidden().pickerStyle(.menu)
            .frame(width:150)
            .help("\(title) · \(name(resolved))")
            Button {
                selection = pinned ? nil:resolved
            } label: {
                Image(systemName:pinned ? "pin.fill":"pin")
                    .foregroundStyle(pinned ? teal:ink.opacity(0.6))
                    .frame(width:20,height:24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(pinned ? "Unpin \(title)":"Pin \(title)")
            .help(pinned ? "Use the automatic choice":"Keep this choice when the seed changes")
        }
    }
}
