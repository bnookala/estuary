import AppKit
import MetalKit
import SwiftUI

struct ReferenceDesign: Equatable {
    var building: BuildingUse = .apartment
    var neighborhood: Neighborhood = .residential
    var seed: UInt32 = 1847
    var overrides = FacadeOverrides()
    var site: ReferenceSite?
    var crossing: AirportPlan.CrossingLayout?
    var island = false

    var style: FacadeStyle {
        .make(use:building,neighborhood:neighborhood,seed:seed,overrides:overrides)
    }

    func model(base:Bool) -> SiteModel {
        if let site {
            if !base, let plan = site.airport(seed:seed,crossing:crossing,island:island) {
                return plan.model()
            }
            return site.model(seed:base ? 1847:seed)
        }
        return building.model(style:base ? nil:style)
    }
}

enum AirfieldView: String, CaseIterable {
    case whole = "Field", gates = "Gates", station = "Station"
}

struct ReferencePlot {
    let exhibit: EstuaryRenderer.Exhibit
    let width, height, depth: Double
    let station: Point
    let offset: Double

    init(_ design:ReferenceDesign,base:Bool,renderer:EstuaryRenderer) throws {
        let model = design.model(base:base)
        let field = design.site?.airport(seed:design.seed,island:design.island)
        let water = field?.reclamation != nil
        let island = water && !base
        station = field?.family.hasCore == true ? Point(0,808) : Point(320,662)
        width = water ? 9300 : model.width
        let inland = (field?.mainland.y ?? 0) + 170
        depth = water ? inland + 3150 : model.depth
        offset = water ? inland - depth/2 : 0
        // Keep both sides at exactly the same scale, even when one side
        // includes a steep roof or more floors than the other.
        func top(_ site:SiteModel) -> Double {
            site.parts.reduce(0) { max($0,$1.y+$1.height+abs($1.rise)/2) }
        }
        if design.site == nil {
            let shell = base ? model:design.model(base:true)
            let wall = top(shell)
            height = wall+min(4.2,wall*0.35)+0.22
        } else {
            height = max(top(model),top(design.model(base:!base)))
        }
        let pad = min(1.15,0.018*max(width,depth))
        let color = design.site?.ground ?? 0xbdbbb0
        let kind = design.site == nil ? 0:color == 0x346c79 ? 62:4
        var kit = CivicBatch()
        let backdrop = max(3600,4*max(width,depth))
        kit.add("surface",.zero,-pad,0,backdrop,1,backdrop,0xe0e5e2,65)
        if island {
            kit.add("block",Point(0,offset),-pad,0,width,pad,depth,0x346c79,62)
            let level = AirportReclamation.level - Alignment.sea
            kit.add("block",Point(0,inland-85),0,0,width,level,170,0x899155,4)
            kit.add("surface",Point(0,inland-85),level+0.24,0,28,1,170,0x44494a,6)
            model.emit(to:&kit,center:.zero,yaw:0,datum:level)
        } else {
            kit.add("block",.zero,-pad,0,model.width,pad,model.depth,color,kind)
            model.emit(to:&kit,center:.zero,yaw:0,datum:0)
        }
        exhibit = try renderer.exhibit(kit,radius:Float(max(width,depth,height)*1.32))
    }

    func camera(aspect:Double,yaw:Double,pitch:Double,zoom:Double,view:AirfieldView = .whole) -> WorldCamera {
        let focus = view == .whole ? height*0.46:12
        let vector = SIMD3(sin(yaw)*cos(pitch),sin(pitch),-cos(yaw)*cos(pitch))
        let right = SIMD3(-cos(yaw),0,-sin(yaw))
        let up = simd_cross(right,-vector)
        // Fit all eight corners, including the near edge of the plinth.
        // Optical zoom leaves the orbit outside the building at 300%.
        var distance = 0.0
        let tangent = tan(17.0*Double.pi/180)
        for x in [-width/2,width/2] {
            for z in [-depth/2,depth/2] {
                for y in [-focus-0.45,height-focus] {
                    let p = SIMD3(x,y,z)
                    let span = max(abs(simd_dot(p,right))/aspect,abs(simd_dot(p,up)))
                    distance = max(distance,simd_dot(p,vector)+span*1.11/tangent)
                }
            }
        }
        let target: SIMD3<Double>
        switch view {
        case .whole: target = SIMD3(0,focus,offset)
        case .gates:
            let large = depth > 3000
            target = SIMD3(0,focus,large ? -48:188)
            distance = max(large ? 2030:1390,3000/aspect)
        case .station:
            target = SIMD3(station.x,focus,station.y)
            distance = max(465,860/aspect)
        }
        let eye = target+distance*vector
        return WorldCamera(eye:SIMD3<Float>(eye),azimuth:Float(.pi+yaw),tilt:Float(pitch),
                           fov:Float(360/Double.pi*atan(tangent/zoom)))
    }
}

@MainActor
final class ReferenceStudio {
    let queue: MTLCommandQueue
    let renderer: EstuaryRenderer
    static let shared = Result { try ReferenceStudio() }

    private init() throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let folder = Bundle.main.resourceURL else { throw WorldError.deviceUnavailable }
        self.queue = queue
        let scene = try EstuaryScene(device:device,cruiseAssets:folder.appendingPathComponent("Port.esk"),seed:1847)
        renderer = try EstuaryRenderer(scene:scene,shader:folder.appendingPathComponent("World.metal"))
    }
}

struct ReferenceViewport: NSViewRepresentable {
    let design: ReferenceDesign
    let base: Bool
    let airfieldView: AirfieldView
    @Binding var yaw: Double
    @Binding var pitch: Double
    @Binding var zoom: Double

    func makeNSView(context:Context) -> OrbitView { OrbitView() }
    func updateNSView(_ view:OrbitView,context:Context) {
        // Read bindings during SwiftUI's update, before Metal draws. Both
        // sides of Compare must invalidate even for a change of yaw alone.
        view.update(self,angles:SIMD3(yaw,pitch,zoom))
    }
    func sizeThatFits(_ proposal:ProposedViewSize,nsView:OrbitView,context:Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }

    final class OrbitView: MTKView {
        private var state: ReferenceViewport?
        private var plot: ReferencePlot?
        private var angles = SIMD3<Double>(0,0,1)
        private let studio = try? ReferenceStudio.shared.get()
        private var failed = false

        init() {
            super.init(frame:.zero,device:studio?.queue.device)
            colorPixelFormat = .bgra8Unorm
            depthStencilPixelFormat = .depth32Float
            isPaused = true
            enableSetNeedsDisplay = true
            autoResizeDrawable = true
        }
        required init(coder:NSCoder) { fatalError("No storyboards") }

        func update(_ input:ReferenceViewport,angles:SIMD3<Double>) {
            self.angles = angles
            if state?.design != input.design || state?.base != input.base {
                do {
                    let renderer = try ReferenceStudio.shared.get().renderer
                    plot = try ReferencePlot(input.design,base:input.base,renderer:renderer)
                } catch { report(error) }
            }
            state = input
            needsDisplay = true
        }

        override func resetCursorRects() { addCursorRect(bounds,cursor:.openHand) }
        override func mouseDown(with event:NSEvent) { NSCursor.closedHand.push() }
        override func mouseUp(with event:NSEvent) { NSCursor.pop() }
        override func mouseDragged(with event:NSEvent) {
            guard let state else { return }
            state.yaw = (state.yaw-Double(event.deltaX)*0.009).remainder(dividingBy:2 * .pi)
            state.pitch = min(1.54,max(0.01,state.pitch+Double(event.deltaY)*0.008))
        }
        override func scrollWheel(with event:NSEvent) {
            let step = event.hasPreciseScrollingDeltas ? 0.006:0.10
            magnify(by:exp(Double(event.scrollingDeltaY)*step))
        }
        override func magnify(with event:NSEvent) { magnify(by:1+Double(event.magnification)) }
        private func magnify(by scale:Double) {
            guard let state else { return }
            state.zoom = max(0.5,min(3,state.zoom*scale))
        }

        private func report(_ error:Error) {
            guard !failed else { return }
            failed = true
            NSLog("Reference viewer: %@",String(describing:error))
            DispatchQueue.main.async { NSApp.presentError(error) }
        }

        override func draw(_ dirtyRect:NSRect) {
            guard let drawable = currentDrawable, let pass = currentRenderPassDescriptor else { return }
            do {
                let command = try encode(pass)
                command.present(drawable)
                command.commit()
            } catch { report(error) }
        }

        private func encode(_ pass:MTLRenderPassDescriptor) throws -> MTLCommandBuffer {
            guard let studio, let plot, let color = pass.colorAttachments[0].texture,
                  let command = studio.queue.makeCommandBuffer() else { throw WorldError.renderFailed }
            let aspect = Double(color.width)/Double(color.height)
            let camera = plot.camera(aspect:aspect,yaw:angles.x,pitch:angles.y,zoom:angles.z,view:state?.airfieldView ?? .whole)
            try studio.renderer.encode(plot.exhibit,command:command,target:pass,camera:camera)
            return command
        }
    }
}
