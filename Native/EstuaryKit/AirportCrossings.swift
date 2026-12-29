import Foundation
import simd

extension AirportPlan {
    /// Each pair is ordered left to right when looking along its own heading.
    /// Keep traffic on one heading at a time, including the taxi loops.
    var activeRunways: [Runway] { runways.filter { !$0.isCrosswind } }

    enum CrossingLayout: String, CaseIterable {
        case grid, diagonal, offset, parallel

        var strips: [Runway] {
            func primary(_ start: Double, _ z: Double, _ length: Double, _ side: String) -> Runway {
                Runway(x:start+length/2,z:z,length:length,width:side=="L" ? 60:45,suffix:side,exits:6)
            }
            func transverse(_ x: Double, _ north: Double, _ length: Double, _ side: String) -> Runway {
                Runway(x:x,z:north+length/2,length:length,width:45,suffix:side,exits:5,angle:-.pi/2)
            }
            switch self {
            case .parallel:
                return [primary(-2250,-1570,4230,"L"),primary(-2000,-952,3670,"R")]
            case .grid:
                // Close parallel pairs, four shared pavement intersections.
                return [primary(-2280,-1320,4000,"L"), primary(-2180,-950,3680,"R"),
                        transverse(-1780,-1720,2530,"L"), transverse(-1390,-1680,2820,"R")]
            case .diagonal:
                // The short strip cuts across the arrival ends at 69 degrees.
                let angle = -69.0 * Double.pi / 180
                let mid = Point(-1210,-1710) - Point(cos(angle),sin(angle))*1050
                return [primary(-2030,-1300,3760,"L"), primary(-2080,-936,3370,"R"),
                        Runway(x:mid.x,z:mid.y,length:2100,width:45,suffix:"",exits:4,angle:angle)]
            case .offset:
                // The outer strip clears both west thresholds. Only the inner
                // strip crosses the long pair, leaving room for a taxi route.
                // Allow 110 m between the two opposite taxi streams.
                return [primary(-1900,-1310,4180,"L"), primary(-1850,-933,3430,"R"),
                        transverse(-2320,-1670,2700,"L"), transverse(-1460,-1720,3240,"R")]
            }
        }
    }

    var crossingLayout: CrossingLayout {
        if let crossing { return crossing }
        if let reclamation { return reclamation.layout }
        switch family {
        case .rotunda,.radialCore,.starfish: return .grid
        case .boulevard,.terraces,.delta,.orchard: return .parallel
        case .courtyard,.fanCore: return .diagonal
        case .necklace,.midfieldCore: return .offset
        default: preconditionFailure("A compact airfield uses parallel runways")
        }
    }
}

extension AirportPlan.Runway {
    /// The finite centre lines, rather than infinite heading lines, determine
    /// whether there is any pavement to protect at an intersection.
    func intersection(with other:Self) -> Point? {
        let denominator = simd_dot(axis,other.normal)
        guard abs(denominator)>1e-8 else { return nil }
        let delta = Point(other.x-x,other.z-z)
        let along = simd_dot(delta,other.normal)/denominator
        guard abs(along)<length/2, abs(simd_dot(axis*along-delta,other.axis))<other.length/2 else { return nil }
        return point(x+along)
    }

    func inMovementArea(_ p:Point, margin:Double) -> Bool {
        let delta = p - Point(x,z)
        let along = abs(simd_dot(delta,axis)), lateral = simd_dot(delta,normal)
        return (along < length/2 + margin && abs(lateral) < width/2 + margin)
            || (along < length/2 - 80 + margin && abs(lateral - (taxi-z)) < 16 + margin)
    }

    /// Local +X points east and +Z south. East-positive variation rotates
    /// magnetic north clockwise from true north. Round one end, then take
    /// its exact reciprocal so even half-decade ties agree at both ends.
    func number(yaw:Double, reverse:Bool, magneticVariation:Double = 0) -> Int {
        let turn = 2*Double.pi
        let azimuth = (yaw+angle+Double.pi/2-magneticVariation).truncatingRemainder(dividingBy:turn)
        let clockwise = azimuth < 0 ? azimuth+turn:azimuth
        let forward = Int(floor(clockwise*36/turn+0.5+1e-12))
        let number = (forward+(reverse ? 18:0))%36
        return number == 0 ? 36:number
    }
}

extension Airfield {
    func crossingTaxiways(_ strips:[AirportPlan.Runway]) {
        // The runway-side taxiways feed a full-width collector. The two
        // eastern branches continue onto the maintenance and freight aprons.
        let west=Point(AirportShoreline.taxiways[0],-650)
        let east=Point(AirportShoreline.taxiways[2],-650)
        pavement([Point(-1170,-650),west])
        pavement([west,east],oneWay:true)
        pavement([east,Point(1160,-650)])
        // The heavy apron has a separate return lane behind its gates.
        pavement([Point(1160,-650),Point(1610,-650)],36,oneWay:true)
        pavement([Point(1610,-650),Point(2070,-650)])
        // Switch between the opposing collectors without crossing a strip
        // or having to taxi all the way to the next runway feeder.
        for x in [-410.0,410] {
            pavement([Point(x,-650),Point(x,strips[1].taxi)])
        }
        for x in [-970.0,970] {
            let paired = plan.family == .boulevard || plan.family == .terraces || plan.family == .midfieldCore
            pavement([Point(x,-650),Point(x,207)],oneWay:paired)
            for side in [-1.0,1] {
                pavement(arc(Point(x+side*79,-650),Point(x,-650),Point(x,-565)))
            }
        }
        pavement([Point(970,207),Point(1225,207)])
        pavement([Point(970,-485),Point(1170,-485)])
        for x in AirportShoreline.taxiways {
            let start = strips[0].taxi
            let heavy = x == 1160
            let width = heavy ? 36.0 : 25
            let north = heavy ? 78.0 : 64
            let south = heavy ? 78.0 : 53
            pavement([Point(x,start),Point(x,-650)],width)
            for sign in [-1.0,1] {
                pavement(arc(Point(x+sign*north,start),Point(x,start),Point(x,start+north)),width)
                pavement(arc(Point(x+sign*south,-650),Point(x,-650),Point(x,-650-south)),width)
            }
        }
        if plan.crossingLayout == .diagonal {
            // The inner threshold is only 50 m east of the heavy feeder.
            // A pair of tangent bends reaches its straight before the hold,
            // avoiding the 4 m jog via the runway-side parallel.
            heavyThresholdLink(Point(1160,-680),strips[1])
            // Give aircraft from the main concourse a single broad turn.
            // They must reach the hold facing down the threshold approach,
            // with space for both tips to extend before entering the strip.
            let hold = Point(strips[1].end-80,strips[1].z+127)
            let corner = Point(hold.x,east.y)
            let start = corner-Point(corner.y-hold.y,0)
            pavement(arc(start,corner,hold,14),36)
        }
        if plan.family.branchExtension > 0 && plan.crossingLayout == .parallel {
            bypassTaxiway(strips[0])
        }
        // Each transverse parallel ties into the collector, even when both
        // long runways end before it. The finished taxiway network now
        // supplies the holding positions for all of these connections.
        for strip in strips.dropFirst(2) {
            let station = strip.x+(-650-strip.z-strip.normal.y*173)/strip.axis.y
            let q = strip.point(station,offset:173)
            pavement([q,Point(-1170,-650)])
            for sign in [-1.0,1] {
                pavement(arc(q+strip.axis*(sign*62),q,q+Point(70,0)))
            }
        }
        if strips.count==4 {
            // The second taxi link connects the remote southern thresholds.
            let end = min(strips[2].point(strips[2].start).y,strips[3].point(strips[3].start).y)-170
            pavement([Point(strips[2].x+173,end),Point(strips[3].x+173,end)])
        }
    }

    /// On land aircraft can continue around the inner threshold, past the
    /// approach lights. On the detached runway island the south quay sets
    /// the limit. Keep the passing lane wholly on that side of the channel.
    private func bypassTaxiway(_ outer:AirportPlan.Runway) {
        let offshore = plan.reclamation != nil
        let near = outer.taxi, far = near+118
        let west = offshore ? -1070.0 : -1980
        let east = offshore ? 1340.0 : 1770
        pavement([Point(west+68,far),Point(east-68,far)])
        for x in [west,east] {
            let sign = x < 0 ? 1.0 : -1
            let center = (near+far)/2
            let mid = Point(x,center)
            let a = arc(Point(x+sign*68,near),Point(x,near),mid)
            let b = arc(mid,Point(x,far),Point(x+sign*68,far))
            pavement(a+b.dropFirst())
        }
        for x in AirportShoreline.taxiways {
            for side in [-1.0,1] {
                pavement(arc(Point(x+side*62,far),Point(x,far),Point(x,far+62),6))
            }
        }
        if !offshore {
            let tip = 2220.0
            let entry = arc(Point(east-68,far),Point(tip,far),Point(tip,far+285),14)
            let exit = arc(Point(tip,-820),Point(tip,-650),Point(2060,-650),12)
            pavement(entry+exit)
        }
    }

    func ringBoundary(_ fence:(Point,Point)->Void) {
        // Keep the graded shoulders and approach lights clear. The patrol
        // lane follows the outer fence before turning in behind cargo.
        if plan.reclamation == nil {
            let path = [Point(-2640,1980), Point(-2640,-1970),Point(-2560,-2040),Point(2550,-2040),
                        Point(2640,-1950), Point(2640,1910),Point(2550,1980),Point(1530,1980)]
            let corners = [Point(-2680,2040),Point(-2680,-2080),Point(2680,-2080),Point(2680,2040),Point(1530,2040)]
            for (a,b) in zip(corners,corners.dropFirst()) { fence(a,b) }
            for (a,b) in zip(path,path.dropFirst()) {
                line(a,b,13,0x95958c,0.18)
                line(a,b,8,asphalt,0.22)
            }
            fence(Point(-2680,2040),Point(-1080,2040))
        }
        let edge: Double
        if plan.family == .starfish {
            edge = starBoundary(fence)
        } else if plan.family.isBranch {
            // The apron wings continue beyond the narrower check-in halls.
            edge = 590
        } else {
            edge = plan.family.hasCore ? 205 : layout.frontage/2
        }
        let extra = plan.family.branchExtension
        let boundary = plan.family.hasCore ? 650.0 : 452 + extra
        fence(Point(-1080,plan.reclamation == nil ? 2040 : 1970),Point(-1080,785))
        if extra > 0 {
            // Fold the fence around the extended apron, leaving a street
            // between it and the west gate, and the tower on the public side.
            fence(Point(-1080,755),Point(-995,755))
            fence(Point(1150,670),Point(1150,410))
            fence(Point(1150,410),Point(995,410))
            for side in [-1.0,1] {
                func p(_ x:Double,_ z:Double) -> Point { Point(side*x,z) }
                fence(p(995,side < 0 ? 755 : 410),p(995,boundary))
                fence(p(995,boundary),p(edge,boundary))
                let street = 770 + extra
                let top = arc(p(1050,770),p(1025,770),p(1025,795))
                let turn = arc(p(1025,street-75),p(1025,street),p(950,street))
                let route = [p(side < 0 ? 1141 : 1930,770)] + top + turn
                for (a,b) in zip(route,route.dropFirst()) {
                    let v = simd_normalize(b-a)
                    line(a-v,b+v,18,asphalt,0.24)
                }
            }
        } else {
            fence(Point(-1080,755),Point(-1080,boundary))
            line(Point(-905,770),Point(-1130,770),17,asphalt,0.24)
            fence(Point(-1080,boundary),Point(-edge,boundary))
            fence(Point(edge,boundary),Point(1150,boundary))
            fence(Point(1150,boundary),Point(1150,670))
        }
        box(Point(-1080,781),0,11,5,6,glass,0,2)
        box(Point(-1080,770),5.2,16,0.9,30,roof)
        box(Point(-1080,759),0.25,1,5,1,metal)
        if plan.reclamation == nil || plan.crossingLayout == .parallel { westAnnex() }
        for (a,b) in [(1150.0,1566.0),(1595.0,1916.0),(1945.0,2476.0),(2504.0,plan.reclamation == nil ? 2680.0 : 2530.0)] {
            fence(Point(a,670),Point(b,670))
        }
        // Four bus gates share the east apron edge.
        pad(Point(1067,42),179,306,slab,0.18)
        for j in 0..<4 {
            let v = -77+Double(j)*76
            line(Point(970,v),Point(1127,v),1.4,yellow,0.41)
            line(Point(1127,v-8),Point(1127,v+8),1.4,white,0.42)
            if j != 1 { plane(Point(1127-18.85*1.06,v),0,1.06) }
            part("van",Point(1143,v+17),0.27,2.7,2.9,6,white,0,0,1)
        }
        line(Point(1150,-103),Point(1150,180),8,asphalt,0.24)
    }
}

extension Airfield {
    /// Fit a small charter apron in the remaining land alongside the
    /// transverse pair. The offset layout fits between the runways.
    private func westAnnex() {
        let x:Double, z:Double, service:Double, n:Int
        switch plan.crossingLayout {
        case .parallel:
            x = -2000; z = 80; service = -2640; n = 7
            pavement([Point(x,z-180),Point(x,-650),Point(-1170,-650)])
            pavement([Point(-1540,-650),Point(-1540,plan.runways[1].taxi)])
        case .grid:
            x = -2250; z = 200; service = -2640; n = 4
            let link = model.parts.count
            pavement([Point(-2250,20),Point(-1607,20)])
            model.trimTaxiways(from:link, strips:plan.runways)
        case .diagonal:
            x = -1920; z = 780; service = -2640; n = 6
            let r = plan.runways[2]
            let south = r.point(r.start+80,offset:173)
            // Continue from the tangent of the threshold curve. This
            // side carries traffic to the hangars beyond the runway.
            pavement([south+r.axis*88,south-r.axis*240,Point(x,z-180)])
        case .offset:
            x = -1860; z = 220; service = -2147; n = 3
            pavement([Point(x,z-180),Point(service,z-180)])
        }
        let span = Double(n)*121
        pad(Point(x,z-26),span+40,346,slab,0.18)
        pavement([Point(x-span/2,z-180),Point(x+span/2,z-180)])
        for i in 0..<n {
            let u = x + (Double(i)-Double(n-1)/2)*121
            let p = Point(u,z+56)
            box(p,0.18,101,14,62,0x9fa7a7,0,13)
            part("barrel",p,14,102,6,64,roof)
            box(p-Point(0,31),0.23,77,11,1.6,0x354450)
            box(p-Point(0,33),11,97,1.7,6,i%2==0 ? 0x327677:0xb27344)
            line(Point(u,z-180),Point(u,z-39),1.25,yellow,0.4)
            line(Point(u-9,z-39),Point(u+9,z-39),1.25,white,0.42)
            if i%3 != 0 { plane(Point(u,z-39-18.85*0.82),.pi/2,0.82) }
            for side in [-1.0,1] {
                line(Point(u+side*49,z-108),Point(u+side*49,z+12),0.88,white,0.33,1)
                part("van",Point(u+side*47,z+5),0.25,2.7,2.6,6,metal,0,0,1)
            }
        }
        let back = z+115
        let gate = plan.crossingLayout == .offset ? x-span*0.49:service
        line(Point(gate,back),Point(x+span/2,back),9,asphalt,0.27)
        if plan.crossingLayout == .offset {
            // The annex sits on the same airside service loop as the
            // adjacent taxiway. Vehicles cross at a marked holding strip.
            line(Point(gate,back),Point(gate,860),9,asphalt,0.27)
            line(Point(gate,860),Point(-2640,860),9,asphalt,0.27)
        }
        // Group the solar arrays next to the supply station behind the
        // threshold. Keep a clear strip around the full approach lighting.
        let origin = Point(plan.crossingLayout == .offset ? -1985:-2140,1660)
        for i in -1...1 {
            let u = origin.x+Double(i)*189
            pad(Point(u,origin.y),173,355,0x778752,0.12,0,4)
            for j in -12...12 {
                let p = Point(u,origin.y+Double(j)*13)
                for side in [-1.0,1] {
                    box(p+Point(side*42,0),0.63,78,1.45,8,0x334f62)
                    line(p+Point(side*42-39,3.6),p+Point(side*42+39,3.6),0.38,metal,2.09,1)
                }
            }
        }
        line(Point(origin.x,1980),Point(origin.x,1880),10,asphalt,0.25)
        line(Point(-2640,1880),Point(origin.x+265,1880),10,asphalt,0.25)
        box(Point(origin.x-67,1860),0,56,7,19,metal,0,13)
        box(Point(origin.x-67,1860),7,57,0.76,20,roof)
    }
}
