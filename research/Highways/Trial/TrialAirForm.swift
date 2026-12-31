import Foundation
import simd
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

extension TrialAir {
    /// Compare walk lengths and aircraft clearances on the actual plot.
    /// A crescent can combine check-in banks. A crossing shuttle aisle
    /// only splits the frontage in its own hall.
    struct GateFront {
        struct Dock {
            let wall, out: Point
            var aircraft: Point { wall+out*34.85 }
        }
        let center: Point
        let radius, length: Double
        let curved, flank: Int
        let closed: Bool
        var ends: [Double] { closed ? [-1,1] : [-1] }
        let clearance = 82.0
        var arcCenter: Point { center-Point(0,length/2) }
        var outside: Double { radius+clearance }
        var street: Double { center.y+length/2 }
        var docks: [Dock] {
            var result=[Dock]()
            for sign in ends {
                let p=center+Point(0,sign*length/2)
                for i in 0..<curved {
                    let angle = .pi*((Double(i)+0.5)/Double(curved)-0.5)
                    let v=Point(sin(angle),sign*cos(angle))
                    result.append(Dock(wall:p+v*radius,out:v))
                }
            }
            for sign in [-1.0,1] {
                for i in 0..<flank {
                    let t=(Double(i)+0.5)/Double(flank)-0.5
                    result.append(Dock(wall:center+Point(sign*radius,t*length),out:Point(sign,0)))
                }
            }
            return result
        }
    }

    struct Frontage {
        let fronts: [GateFront]
        let fingers: [Concourse]
        var label: String {
            var parts = fingers.isEmpty ? [String]():["piers"]
            for f in fronts {
                let form = f.label
                if !parts.contains(form) { parts.append(form) }
            }
            return parts.joined(separator:"+")
        }

        /// A deep bank can be fed from both ends of a broad crescent.
        /// Protect the full width of any existing apron transfer aisle.
        private static func crescent(_ bank: Terminal,_ campus: Campus) -> GateFront? {
            let available=(bank.right-bank.left)/2-107
            guard bank.piers.count>1, !campus.transfers.contains(where:{
                $0>bank.left+22 && $0<bank.right-22
            }) else { return nil }
            // Stand pitch is measured at the fuselage, outside the wall.
            let run=bank.piers.reduce(0.0){$0+$1.pitch}*0.88/Double(bank.piers.count)
            let capacity=min(bank.bays,Int((available+34.85)*Double.pi/(2*run)))*2
            let radius=Double(capacity)*run/Double.pi-34.85
            let flank=bank.bays-capacity/2
            let leg=Double(flank)*run
            guard radius>63, bank.root-campus.cross>=153+radius+leg else {return nil}
            return GateFront(center:Point(bank.center,bank.root-68-leg/2),radius:radius,length:leg,
                             curved:capacity,flank:flank,closed:false)
        }

        /// An island needs a separate secure transfer, so allow one only
        /// where a second gate face relieves a busy, wide apron. Avoid
        /// splitting the main bank or adding unnecessary shuttle transfers.
        private static func island(_ campus: Campus) -> GateFront? {
            var best: GateFront?, saving=0.0
            for bank in campus.terminals where crescent(bank,campus)==nil {
                for pier in bank.piers where pier.bays>=4 {
                    if bank.piers.count>1 && pier.x==bank.primary.x { continue }
                    let slots=min(5,pier.bays)
                    let pitch=pier.pitch*0.86
                    let radius=min(40.5,max(31,Double(slots)*pitch/Double.pi-34.85))
                    let extra=pier.bays-slots
                    let leg=Double(extra)*pitch
                    let depth=2*(82+radius)+leg
                    let gap=bank.root-campus.cross-62-depth
                    guard gap>=0 else { continue }
                    // Compare the walk to the longest finger with a direct
                    // tunnel to the centre of the satellite plus a lift ride.
                    let walk=62+depth/2+gap*0.28
                    let burden=59+14*Double(campus.satellites.count)
                    let benefit=pier.reach-walk-radius-leg/2-burden
                    guard benefit>saving else { continue }
                    saving=benefit
                    best=GateFront(center:Point(pier.x,bank.root-walk),radius:radius,length:leg,
                                   curved:slots,flank:extra,closed:true)
                }
            }
            return best
        }

        init(_ bank: Terminal, _ campus: Campus) {
            if let arc=Self.crescent(bank,campus) {
                fronts=[arc]
                fingers=[]
                return
            }
            let remote=Self.island(campus)
            var attached=[Concourse](), curved=[GateFront]()
            for pier in bank.piers {
                if let remote, remote.center.x==pier.x {
                    curved.append(remote)
                    continue
                }
                // Fan four gates around the end of a wide departure
                // hall. A narrow throat or a tight aisle keeps its finger.
                let pitch=pier.pitch*0.88
                let radius=17+0.55*pier.width
                let flank=pier.bays-2
                let length=Double(flank)*pitch
                let width=radius+82+19
                let clear = !campus.transfers.contains{abs($0-pier.x)<width}
                if clear && pier.width*2.9>=bank.depth && flank>=1 &&
                    153+radius+length<=bank.root-campus.cross {
                    curved.append(GateFront(center:Point(pier.x,bank.root-68-length/2),
                        radius:radius,length:length,curved:4,flank:flank,closed:false))
                } else {
                    attached.append(pier)
                }
            }
            fronts=curved
            fingers=attached
        }

        func emit(_ air: Airfield,_ bank: Terminal,_ cross: Double,_ serial: Int) {
            let tint=air.liveries[serial%air.liveries.count]
            for f in fronts {
                f.taxi(air,cross)
                if f.closed {
                    f.lounge(air,bank.root,tint)
                } else if f.radius<63 {
                    f.fan(air,bank.root,tint)
                } else {
                    f.crescent(air,bank.root,tint)
                }
                for dock in f.docks {
                    let p=dock.wall, v=dock.out
                    let a=atan2(v.y,v.x)
                    let w=Point(-v.y,v.x)
                    air.pad(p+v*38,65,36,0x909491,0.26,a)
                    air.gate(p,v,1,f.clearance)
                    let guide=p+v*63
                    air.line(guide-w*13,guide+w*13,0.88,air.white,0.37)
                }
            }
        }
    }
}

extension TrialAir.GateFront {
    /// Both lane legs connect to the common taxi spine. The radial
    /// stand lead-ins terminate on this same offset curve.
    func taxi(_ air: Airfield,_ cross: Double) {
        for sign in ends {
            let p=center+Point(0,sign*length/2)
            let steps=max(20,Int(.pi*outside/20))
            var turn=[Point]()
            for i in 0...steps {
                let t=Double.pi*Double(i)/Double(steps)
                turn.append(p+Point(-cos(t),sign*sin(t))*outside)
            }
            air.pavement(turn,23)
        }
        for direction in [-1.0,1] {
            let x=center.x+outside*direction
            air.pavement([Point(x,cross),Point(x,street)],23)
        }
    }

    var label: String {
        if closed { return flank>0 ? "oval":"rotunda" }
        return radius<63 ? "fan":flank==0 ? "arc":"horseshoe"
    }

    /// A wide finger ends in a shared waiting room. Its two straight
    /// faces meet the four angled gates at the tangent to the outer hall.
    func fan(_ air: Airfield,_ root: Double,_ tint: Int) {
        let depth=root-arcCenter.y
        let p=arcCenter+Point(0,depth/2)
        let h=12+0.10*radius
        air.hall(p,2*radius,depth,h)
        air.part("drum",arcCenter,0.2,2*radius,h,2*radius,air.glass)
        air.part("drum",arcCenter,h,2*radius+4,1.4,2*radius+4,air.white)
        air.box(p,h+4.7,radius,1.2,depth,tint)
        air.part("barrel",p,h+5.9,radius-4,4,depth,air.glass)
        for i in 0...flank {
            let q=arcCenter+Point(0,Double(i)*length/Double(flank))
            air.part("barrel",q,h+5.9,radius-2,4.6,1.7,air.white)
        }
    }

    /// The passage runs entirely below the apron, with both lift cores
    /// enclosed by occupied buildings. Keep all overhead space clear,
    /// including the straight push from the innermost nose-in stand.
    func lounge(_ air: Airfield,_ root: Double,_ tint: Int) {
        let d=radius*2, roof=air.white
        let walk=root+28-center.y
        let rise=14+radius*0.14
        let end=Point(center.x,root+28)
        air.box((center+end)/2,-12,14,6,walk,air.metal)
        for p in [center,end] {
            air.box(p,-12,17,22,17,air.glass,0,40)
        }
        for (base,h,extra,c) in [(0.22,rise,0.0,air.glass),(0.25,1.1,1,air.metal),
                                 (7.4,1,1.2,air.metal),(rise-2,1.7,2,tint),
                                 (rise,1.7,6,roof),(rise+1.7,1.1,-8,air.glass),
                                 (rise+2.8,1.2,-17,roof)] {
            if length>0 {
                air.box(center,base,d+extra,h,length,c,0,base==0.22 ? 40:0)
            }
            for sign in length>0 ? ends:[1.0] {
                air.part("drum",center+Point(0,sign*length/2),base,d+extra,h,d+extra,c)
            }
        }
        if length>0 {
            air.part("barrel",center,rise+4,0.48*d,5,length+d*0.48,air.glass)
        }
    }

    /// Follow the gate arc with short, overlapping bays. Span an open
    /// garden rather than filling its bounding box with a terminal slab.
    func crescent(_ air: Airfield,_ root: Double,_ tint: Int) {
        let depth=min(42,radius*0.47+4)
        let r=radius-depth/2
        let bays=Int(ceil(.pi*r/20))
        let step=Double.pi/Double(bays)
        let span=2*radius*tan(step/2)
        let rise=17+min(9,radius*0.036)
        for i in 0..<bays {
            let t=(Double(i)+0.5)*step - .pi/2
            let p=arcCenter+Point(sin(t),-cos(t))*r
            air.box(p,0.23,span+0.3,rise,depth,air.glass,t,40)
            air.box(p,rise-2,span+0.6,1.4,depth+2,tint,t)
            air.box(p,rise,span+1.5,1.4,depth+5,air.white,t)
            air.part("barrel",p,rise+1.4,span*0.62,3.4,depth-3,air.glass,t)
        }
        let foundation=arcCenter.y
        for sign in [-1.0,1] {
            let x=center.x+sign*r
            let p=Point(x,(street+foundation)/2)
            if length>0 {
                air.hall(p,depth,length,rise)
                air.box(p,rise-2,depth+2,1.4,length,tint)
            }
            let join=Point(x,(street+root+14)/2)
            let link=root+14-street
            air.box(join,0.22,depth*0.7,14,link,air.glass,0,40)
            air.box(join,14,depth*0.7+3,1.4,link,air.white)
            air.part("barrel",join,15.4,depth*0.32,4.1,link,air.glass)
        }
        // The centre walk shortens the route to the outermost gates.
        let from=foundation-r, to=root+14
        let path=Point(center.x,(from+to)/2)
        air.box(path,0.21,14,12,to-from,air.glass,0,40)
        air.box(path,12,17,1.5,to-from,air.white)
        air.box(path,13.5,8,0.6,to-from,air.glass)
        let garden=radius-depth-17
        for sign in [-1.0,1] where garden>8 {
            let start=foundation-garden*0.47
            let finish=street+29
            let x=center.x+sign*(12+garden/2)
            air.pad(Point(x,(start+finish)/2),garden,finish-start,0x749249,0.28,0,4)
            let n=max(1,Int(garden/24))
            for i in 0..<n {
                let u=x-garden/2+garden*(Double(i)+0.5)/Double(n)
                TrialAir.trees(air,Point(u,start+6),Point(u,finish-6),17)
            }
        }
    }
}

extension TrialAir.Campus {
    struct Joint {
        let center: Point
        let width, depth: Double
        func emit(_ air: Airfield) {
            // Curbs and independent check-in desks remain at their doors.
            // The common secure walkway sits on the floor behind them.
            air.box(center,0.21,width,13,depth,air.glass,0,40)
            air.box(center,13,width,1.4,depth+4,air.white)
            air.part("barrel",center,14.4,width,5,depth*0.64,air.glass)
            let count=max(1,Int(width/22))
            for j in 1..<count {
                let p=center+Point((Double(j)/Double(count)-0.5)*width,0)
                air.part("barrel",p,14.4,1.7,5.8,depth*0.69,air.white)
            }
        }
    }

    /// A transfer between two nearby check-in halls is justified only if
    /// passengers can stay inside their overlapping security zones. Keep
    /// offset halls and service yards separate across wider driveways.
    var joints: [Joint] {
        var result=[Joint]()
        for (a,b) in zip(terminals,terminals.dropFirst()) {
            let west=a.piers.last!, east=b.piers.first!
            let start=max(a.root,b.root)+9
            let end=min(a.doors,b.doors)-15
            let depth=min(44,end-start)
            let span=east.x-west.x
            let budget=365+12*Double(east.bays+west.bays)
            guard depth>=22, span<budget else {continue}
            let center=Point((west.x+east.x)/2,start+depth/2)
            result.append(Joint(center:center,width:span,depth:depth))
        }
        return result
    }
}
