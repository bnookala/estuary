import Foundation
import simd
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

extension TrialAir {
    /// Compare walk lengths and aircraft clearances on the actual plot.
    /// A crescent can combine several check-in banks. Midfield shuttles
    /// have priority over that footprint; a bridge can span their right of way.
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
        var label: String {
            guard let first=fronts.first else {return "piers"}
            if !first.closed {return first.flank == 0 ? "arc":"horseshoe"}
            return fronts.contains(where:{$0.flank>0}) ? "ovals":"rotundas"
        }

        init(_ bank: Terminal, _ campus: Campus) {
            let total=bank.bays*2
            let margin=bank.root-campus.cross
            let width=bank.right-bank.left
            let aisle=campus.transfers.contains { $0>bank.left+22 && $0<bank.right-22 }
            // Stand pitch is measured at the fuselage, not along the
            // tighter inside radius at the passenger bridge.
            let pitch=bank.piers.reduce(0.0){$0+$1.pitch}/Double(bank.piers.count)
            let run=pitch*0.88
            let available=width*0.5-107
            let arcSlots=Int((available+34.85)*Double.pi/run)
            let capacity=min(total,arcSlots-arcSlots%2)
            let radius=max(42,Double(capacity)*run/Double.pi-34.85)
            let flank=(total-capacity)/2
            let leg=Double(flank)*run
            // With a narrow apron, keep the landward half of a short
            // arc for the entrance lobby and its protected garden.
            let base=bank.root-68
            let reach=68+leg+radius+82
            let compact=bank.piers.count==1 && (pitch>54 || bank.depth<96)
            if !aisle && !compact && capacity>=4 && radius<=available && reach<=margin-3 {
                fronts=[GateFront(center:Point(bank.center,base-leg/2),radius:radius,length:leg,
                               curved:capacity,flank:flank,closed:false)]
                return
            }
            var islands=[GateFront]()
            for pier in bank.piers {
                let slots=min(5,pier.bays)
                let pitch=pier.pitch*0.86
                let r=min(40.5,max(31,Double(slots)*pitch/Double.pi-34.85))
                let extra=pier.bays-slots
                let leg=Double(extra)*pitch
                let depth=2*(82+r)+leg
                let gap=margin-62-depth
                guard gap>=0 else { fronts=[]; return }
                let y=campus.cross+depth/2+gap*0.72
                islands.append(GateFront(center:Point(pier.x,y),radius:r,length:leg,
                                       curved:slots,flank:extra,closed:true))
            }
            fronts=islands
        }

        func emit(_ air: Airfield,_ bank: Terminal,_ cross: Double,_ serial: Int) {
            let tint=air.liveries[serial%air.liveries.count]
            for f in fronts {
                f.taxi(air,cross)
                if f.closed {
                    f.lounge(air,bank.root,tint)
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

    /// Detached airside lounges connect back to security over a live
    /// taxilane. Fixed supports are inside the two buildings. A glazed
    /// elevated gallery stays clear of aircraft tails and shuttle traffic.
    func lounge(_ air: Airfield,_ root: Double,_ tint: Int) {
        let y=23.0, d=radius*2
        let walk=root+14-center.y
        let bridge=Point(center.x,center.y+walk/2)
        let roof=air.white
        air.box(bridge,y,15,6.1,walk,air.glass,0,40)
        air.box(bridge,y+6,17,1.1,walk,roof)
        air.box(bridge,y+7.1,6,0.5,walk,air.glass)
        let spans=max(2,Int(walk/18))
        for i in 0...spans {
            let q=center+Point(0,Double(i)*walk/Double(spans))
            air.box(q,y,16,6.2,1.3,air.metal)
        }
        // Enclose stair and lift shafts where each span meets its hall.
        for p in [center,Point(center.x,root+14)] {
            air.box(p,0.22,23,31,23,air.glass,0,40)
            air.box(p,31,27,1.4,27,tint)
            air.box(p,32.4,21,0.8,21,roof)
        }
        let rise=14+radius*0.14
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
