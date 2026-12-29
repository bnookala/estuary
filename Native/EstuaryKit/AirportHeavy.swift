import Foundation
import simd

extension AirportPlan {
    // Width between painted limits. Only the 120 m pitch satellite has
    // the expanded equipment setback needed for a 90 m A380 bay.
    func bayWidth(heavy:Bool,satellite:Bool) -> Double {
        heavy ? (satellite && family.largeSite ? 90:81.2):44.66
    }
}

/// Two widebody positions on a dedicated apron. The narrow piers retain
/// their original pitch. X runs along the terminal and Z towards its lane.
struct HeavyApron {
    static let gateCount = 2
    let wall, outward: Point
    let pitch, depth: Double

    init(_ plan: AirportPlan) {
        if plan.family.largeSite {
            wall = Point(1400,-192)
            outward = Point(0,-1)
            pitch = 120
            depth = 293
        } else {
            wall = Point(1500,43)
            outward = Point(-1,0)
            pitch = 110
            depth = 275
        }
    }

    var port: Point { Point(-outward.y,outward.x) }
    var yaw: Double { atan2(port.y,port.x) }
    func point(_ x: Double,_ z: Double) -> Point { wall + port*x + outward*z }
}

extension Airfield {
    /// A reverse curve (two tangent circular arcs) replaces a short jog
    /// between a feeder and the runway portal. Both ends point due north,
    /// with the runway end tangent to the hold-short approach.
    func heavyThresholdLink(_ start: Point, _ strip: AirportPlan.Runway) {
        let end = Point(start.x < 0 ? strip.start+80 : strip.end-80,strip.z+127)
        let offset = end.x-start.x, run = start.y-end.y
        let radius = (run*run+offset*offset)/(4*offset)
        let angle = 2*atan2(offset,run)
        let curve = (0...12).map { step -> Point in
            let t = angle*Double(step)/12
            return Point(radius*(1-cos(t)),-radius*sin(t))
        }
        pavement(curve.map { start+$0 } + curve.dropLast().reversed().map { end-$0 },36)
    }

    func heavyApron() {
        let apron = HeavyApron(plan)
        let pitch = apron.pitch, width = pitch*2+26
        let depth = apron.depth
        let p = apron.point, yaw = apron.yaw
        // A fully paved push area extends beyond both gates. A departing
        // aircraft can swing onto either direction of the through lane.
        pad(p(0,(depth-35)/2),width+38,depth+127,slab,0.185,yaw)
        for i in -3...3 {
            let x = Double(i)*pitch/3
            line(p(x,0),p(x,depth-30),0.4,0x767e81,0.22,1)
        }
        for j in 1...6 {
            let z = Double(j)*(depth-30)/6
            line(p(-width/2,z),p(width/2,z),0.4,0x767e81,0.22,1)
        }
        // A vaulted satellite with a raised transfer headhouse. Passenger
        // access is below the apron. The service court is behind the hall.
        hall(p(0,-24),2*pitch-14,48,17,yaw)
        box(p(0,-38),17,58,4.2,40,glass,yaw,40)
        part("barrel",p(0,-38),21.2,60,6,42,roof,yaw)
        for side in [-1.0,1] {
            let x = side*pitch/2
            gate(p(x,0),apron.outward,1,depth,heavy:true,satellite:true)
            box(p(x,-50),0.22,38,7,10,metal,yaw)
            box(p(x,-54),7.2,42,0.76,14,white,yaw)
            for k in -2...2 {
                box(p(x+Double(k)*6.6,-55),0.25,5,4,0.25,glass,yaw)
            }
            let equipment = x+side*(plan.family.largeSite ? 52:48)
            let mast = p(equipment,49)
            box(mast,0,1.3,22,1.3,metal)
            box(mast,22,9,1.5,2.2,white,yaw)
            // Painted equipment pockets outside the swept wings and tug.
            for i in 0..<4 {
                let z = 65+Double(i)*13
                let u = equipment
                pad(p(u,z),10,10,0x818689,0.225,yaw)
                line(p(u-5,z+5),p(u+5,z+5),0.62,white,0.29,1)
            }
        }
        let rear = p(0,-72)
        line(p(-pitch+15,-72),p(pitch-15,-72),12,asphalt,0.26)
        if plan.family.largeSite {
            line(rear,Point(rear.x,22),12,asphalt,0.26)
            // Continue the eastern runway feeder directly to the heavy
            // ramp. With a cut of 78 m the tightest quadratic radius is 55 m.
            pavement([Point(1160,-650),Point(1160,-485)],36)
            pavement(arc(Point(1238,-485),Point(1160,-485),Point(1160,-563)),36,oneWay:true)
            for side in [-1.0,1] {
                pavement(arc(Point(1160+side*78,-650),Point(1160,-650),Point(1160,-572)),36)
            }
        } else {
            // Keep the terminal and cargo routes connected while either
            // heavy stand occupies the eastern spine during pushback.
            let junction = plan.runways.count == 1 ? -251:plan.runways.last!.taxi
            // The regional link clears the whole hardstand row. On the
            // other aprons it fits between the two remote nose stops.
            let bypass = plan.family == .regional ? 680.0:1075
            pavement([Point(bypass,junction),Point(bypass,207)],36,oneWay:true)
            // Connect the service apron via the perimeter, behind the
            // satellite. The mast row starts beyond this access road.
            line(rear,Point(2298,rear.y),12,asphalt,0.26)
        }
    }
}

extension Airfield {
    /// The swept inside bogie cuts a corner even on an accurately tracked
    /// taxi centreline. Flare the throat on both sides of each perpendicular
    /// junction. Keep these slabs below the paint and the runway surface.
    func taxiJunctions(_ network:AirportNetwork) {
        var rays=[Point:[Point]](), nodes=[Point]()
        for lane in network.lanes {
            let u=simd_normalize(lane.b-lane.a)
            for (node,direction) in [(lane.a,u),(lane.b,-u)] {
                if rays[node]==nil { nodes.append(node) }
                rays[node,default:[]].append(direction)
            }
        }
        let strips=plan.runways
        for p in nodes {
            guard let branches=rays[p],branches.count>1,
                  !strips.contains(where:{ r in
                      let q=p-Point(r.x,r.z)
                      return abs(simd_dot(q,r.normal))<r.width/2+15 && abs(simd_dot(q,r.axis))<r.length/2+15
                  }) else { continue }
            for (i,u) in branches.enumerated() {
                for v in branches.prefix(i) where abs(simd_dot(u,v))<0.55 {
                    let a=p+u*39, b=p+v*39
                    if let shore=plan.shoreline,
                       [a,b,(a+b)/2].contains(where:{ shore.signedDistance($0) > -20 }) { continue }
                    line(a,b,37,0x898984,0.24)
                    line(a,b,31,0x626564,0.265)
                }
            }
        }
    }
}
