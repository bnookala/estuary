import Foundation
import simd

/// The gate wall is the reference ellipse. Offsetting along its unit normal
/// keeps both the jet bridges and the taxi clearance constant at the ends.
private struct BoardingRing {
    let center, radii: Point
    let arc: Double
    let gates: Int
    let profile: Shell
    let height: Double

    enum Shell: String, CaseIterable {
        case oval = "ovalConcourse", garden = "gardenConcourse", wheel = "wheelConcourse"
        var inner: Double {
            switch self {
            case .oval: return 0.82
            case .garden: return 0.76
            case .wheel: return 0.70
            }
        }
        var bays: Int {
            switch self {
            case .oval: return 56
            case .garden: return 32
            case .wheel: return 20
            }
        }
    }
    // Give the widebody pair a deeper apron at the crown. Blend back
    // into the existing side entrances without adding another junction.
    func clearance(_ a:Double) -> Double {
        let t=min(1,max(0,(1.55-abs(a))/0.95))
        let extra = profile == .wheel && center.x == 0 ? 24.0:50
        return 126 + extra*t*t*(3-2*t)
    }

    func wideBay(_ index:Int) -> Bool {
        switch profile {
        case .oval: return abs(index-gates/2)==4
        case .garden: return index == (center.x<0 ? 13:10)
        case .wheel: return center.x != 0 && index == (center.x<0 ? 9:7)
        }
    }

    func wall(_ a: Double) -> Point { center + Point(sin(a), -cos(a)) * radii }
    func normal(_ a: Double) -> Point { simd_normalize(Point(sin(a), -cos(a)) / radii) }
    func lane(_ a: Double) -> Point { wall(a) + normal(a) * clearance(a) }

    /// Equal angles crowd the end stands on a long oval. Subdivide by
    /// cumulative chord length instead, reserving an ungated entrance arc.
    var angles: [Double] {
        let increment = arc * 2 / 256
        var lengths = [0.0]
        for i in 0..<256 {
            let a = Double(i) * increment - arc
            lengths.append(lengths[i] + simd_distance(wall(a),wall(a+increment)))
        }
        let pitch = lengths[256] / Double(gates)
        var k = 0
        return (0..<gates).map { i in
            // Keep both painted limits outside the neighbouring narrow bays.
            var target = (Double(i)+0.5)*pitch
            if profile == .oval {
                // Taper the extra space over three bays to preserve the
                // minimum pitch between the remaining narrowbody gates.
                for d in 1...3 {
                    let offset=7*Double(4-d)/3
                    if wideBay(i-d) { target+=offset }
                    if wideBay(i+d) { target-=offset }
                }
            }
            while lengths[k+1] < target { k += 1 }
            let fraction = (target-lengths[k])/(lengths[k+1]-lengths[k])
            return (Double(k)+fraction)*increment-arc
        }
    }
}

extension AirportPlan.Family {
    fileprivate var boardingRings: [BoardingRing] {
        switch self {
        case .rotunda:
            return [.init(center:Point(0,-42),radii:Point(638,326),arc:2.5,gates:41,profile:.oval,height:29)]
        case .courtyard:
            return [-430.0,430].map {
                .init(center:Point($0,-123),radii:Point(repeating:245),arc:2.83,gates:24,profile:.garden,height:24)
            }
        case .necklace:
            return [-587.0,0,587].map { x in
                let middle = x == 0
                return .init(center:Point(x,middle ? -244:-40),radii:Point(repeating:middle ? 171:154),
                             arc:.pi,gates:middle ? 19:17,profile:.wheel,height:middle ? 25:20)
            }
        default: return []
        }
    }
    var ringGateCount: Int { boardingRings.reduce(0) { $0 + $1.gates } }
    var ringFootprints: [(center:Point,radii:Point)] {
        boardingRings.map { ($0.center,$0.radii) }
    }
}

extension AirportPlan {
    /// Sweep one continuous section around each concourse. Fasciae, two
    /// storeys of glazing and raised rooflights meet at shared profile edges.
    /// Vertex normals are in unit space so Metal applies the ellipse scale.
    static func installRingMeshes(to bytes: inout Data, directory d: inout Directory) {
        typealias V = SIMD3<Float>
        for shell in BoardingRing.Shell.allCases where d.meshes[shell.rawValue] == nil {
            var vertices = [Float]()
            let segments = shell.bays * 6
            let inner = shell.inner
            // Radius, elevation, material of the following band. The profile
            // runs up the outside, over the crown, then down the garden wall.
            let profile: [(Double,Double,Float)] = [
                (1,0,3),(1,0.09,0),(1,0.31,2),(1,0.36,0),(1,0.63,10),
                (1.008,0.64,2),(1.008,0.69,2),(1-(1-inner)*0.17,0.82,2),
                (1-(1-inner)*0.40,0.91,3),(1-(1-inner)*0.40,0.95,13),
                (1-(1-inner)*0.60,0.95,3),(1-(1-inner)*0.60,0.91,2),
                (inner+(1-inner)*0.17,0.82,2),(inner-0.008,0.69,2),
                (inner-0.008,0.64,10),(inner,0.63,0),(inner,0.36,2),
                (inner,0.31,0),(inner,0.09,3),(inner,0,0)
            ]
            func point(_ i: Int, _ j: Int) -> V {
                let a = 2 * Double.pi * Double(i % segments) / Double(segments)
                let (r,level,_) = profile[j]
                let ripple = j >= 6 && j <= 13 ? 0.047 * sin(Double(i % 6) * .pi / 6) : 0
                return V(Float(r*sin(a)/2),Float(level+ripple),Float(-r*cos(a)/2))
            }
            for i in 0..<segments {
                for j in 0..<(profile.count-1) {
                    let a = point(i,j), b = point(i,j+1), c = point(i+1,j+1), e = point(i+1,j)
                    let n = simd_normalize(simd_cross(b-a,e-a))
                    var slot = profile[j].2
                    // A raised rib closes every bay. The outer light strips
                    // on the smaller satellites identify their wheel roofs.
                    if j == 9 { slot = i % 6 == 0 ? 2 : (shell == .wheel ? 3:13) }
                    if shell == .wheel && (j == 6 || j == 12) {
                        slot = i % 6 == 0 ? 2:13
                    }
                    if shell == .garden && (j == 7 || j == 11) && i % 6 == 0 { slot = 10 }
                    for v in [a,b,c, a,c,e] {
                        vertices += [v.x,v.y,v.z,n.x,n.y,n.z,slot]
                    }
                }
            }
            d.meshes[shell.rawValue] = .init(offset:bytes.store(vertices),count:vertices.count/7)
        }
    }
}

extension Airfield {
    func ringTerminals() {
        // The service lane behind the halls is cut off from the public kerb.
        pad(Point(0,475),layout.frontage,20,0x9b9d9c,0.22)
        pad(Point(0,-90),1940,1068,slab,0.18)
        for i in -23...23 {
            let x = Double(i)*42
            line(Point(x,-624),Point(x,444),0.4,0x777d7a,0.21,1)
            if i < 23 {
                let j = (i*i + Int(plan.seed%23)) % 24
                pad(Point(x+21,Double(j)*42-567),42,42,i%2 == 0 ? 0xa1a19b:0x939691,0.19)
            }
        }
        for i in -14...10 {
            let y = Double(i)*42
            line(Point(-970,y),Point(970,y),0.4,0x777d7a,0.21,1)
        }
        ticketHalls()
        apronMargins()
        let rings = plan.family.boardingRings
        for (index, ring) in rings.enumerated() {
            let x = ring.center.x
            let tint = [0x23627a,0x327976,0x496487][index]
            part(ring.profile.rawValue,ring.center,0.2,2*ring.radii.x,ring.height,2*ring.radii.y,tint,0,2)
            switch ring.profile {
            case .oval:
                let court = model.parts.count
                rotundaCourt()
                model.translate(from:court,by:ring.center-Point(0,-90))
                for u in [-255.0,0,255] {
                    let a = Double.pi - asin(u/ring.radii.x)
                    let z = ring.wall(a).y - 6
                    hall(Point(u,(z+383)/2),383-z,u == 0 ? 68:31,14,.pi/2)
                }
            case .garden:
                hall(Point(x,245),270,43,13,.pi/2)
                ringGarden(ring,spokes:4,terminal:index)
            case .wheel:
                ringGarden(ring,spokes:6,terminal:index)
                // Matching headhouses mark both ends of the below-apron
                // passenger link, leaving all 360 degrees open to aircraft.
                let p = Point(layout.terminals[index].x,335)
                hall(p,112,80,14)
                part("drum",p,19,40,2,40,tint)
            }
            for (j,a) in ring.angles.enumerated() {
                let heavy = (j+Int(plan.seed%4)) % 4 == 0
                gate(ring.wall(a),ring.normal(a),heavy ? 1.32:1,ring.clearance(a),heavy:ring.wideBay(j))
            }
            ringTaxilanes(ring)
        }
        if plan.family == .necklace {
            // An infield service road links the three underground portals,
            // with turning space and a small staging apron behind each.
            line(Point(-482,269),Point(482,269),11,0x666c6e,0.28)
            for i in -36...36 {
                let x = Double(i)*13
                line(Point(x-3,269),Point(x+3,269),0.48,white,0.32,1)
            }
            for t in layout.terminals {
                line(Point(t.x,269),Point(t.x,296),12,0x666c6e,0.28)
                let yard = t.x*0.64
                pad(Point(yard,213),138,83,0x878b8c,0.235)
                for side in [-1.0,1] {
                    let x = yard+side*57
                    line(Point(x,269),Point(x,201),9,0x656b6a,0.26)
                    for j in 0..<6 {
                        let u = yard+side*(Double(j)*8+5)
                        line(Point(u,183),Point(u,207),0.5,white,0.3,1)
                        if j != 2 {
                            part("van",Point(u+side*3.5,194),0.28,3,3.1,7,white,0,0,1)
                        }
                    }
                    line(Point(yard,211),Point(x,211),8,0x656b6a,0.26)
                }
                box(Point(yard,236),0.25,92,5,27,0x466377)
                part("barrel",Point(yard,236),5.25,96,4,29,roof)
            }
        }
        // The close wheel courts leave too little room to straighten
        // between turns. Use the north collector to change rings there.
        for (left,right) in zip(rings,rings.dropFirst()) where left.profile != .wheel {
            let delta = right.center - left.center
            let a = atan2(delta.x,-delta.y)
            let p = left.lane(a), q = right.lane(a + .pi)
            line(p,q,1.6,yellow,0.4)
        }
    }

    /// The aircraft turn inside the two turf islands. Stage baggage carts
    /// and buses behind the turning circles, beside the arriving bags hall.
    private func apronMargins() {
        func island(_ p: Point, _ w: Double, _ d: Double, _ angle: Double = 0) {
            part("drum",p,0.21,w,0.08,d,0x7f8279,angle)
            part("drum",p,0.29,w-12,0.15,d-12,0x8c955c,angle,4)
        }
        if plan.family == .courtyard { island(Point(0,-545),362,88) }
        for side in [-1.0,1] {
            island(Point(side*850,-510),152,95,side*0.42)
            if plan.family == .necklace { island(Point(side*310,-530),155,72,side*0.58) }
            func p(_ x: Double,_ z: Double) -> Point { Point(x*side,z) }
            pad(p(802,355),230,129,0x83898a,0.22)
            line(p(layout.frontage/2-5,377),p(884,377),10,asphalt,0.24)
            line(p(884,377),p(884,320),10,asphalt,0.24)
            line(p(884,320),p(710,320),10,asphalt,0.24)
            line(p(710,320),p(710,377),10,asphalt,0.24)
            for j in 0..<17 {
                let x = 729.0 + Double(j)*8.5
                line(p(x-4,331),p(x-4,363),0.65,white,0.26,1)
                if j%3 != 1 {
                    part("coach",p(x,343),0.26,2.7,3.6,12,white,0,0,1)
                }
                for k in 0..<(j%4) {
                    box(p(x,357+Double(k)*3),0.26,2.3,1.8,2.3,0xc9b282,0,0,1)
                }
            }
            for x in [701.0,895] {
                box(p(x,402),0,1.2,25,1.2,metal)
                box(p(x,402),25,10,1.4,2,white)
            }
            for j in 0..<5 {
                let x = 738.0+Double(j)*30
                box(p(x,399),0,28,6,22,0x4b666c)
                part("barrel",p(x,399),6,30,3,24,roof)
                box(p(x,388),0,19,4,1,0x314049)
            }
        }
    }

    private func ringTaxilanes(_ ring: BoardingRing) {
        let segments = ring.profile.bays * 2
        let step = ring.profile == .oval ? 14:ring.profile == .garden ? 8:3
        for i in 0..<segments {
            let a = (2*Double(i)/Double(segments)-1) * ring.arc
            let b = (2*Double(i+1)/Double(segments)-1) * ring.arc
            let p = ring.lane(a), q = ring.lane(b)
            let u = simd_normalize(q-p)
            // Keep the taxilane colour distinct from the concrete and
            // leave a continuous low service route under the jet bridges.
            line(p-u*1.6,q+u*1.6,32,0x838887,0.225)
            // The gates between successive exits face the same flow.
            // The parallel apron collector carries aircraft the other way.
            if (-step..<step).contains(i-ring.profile.bays) {
                line(q,p,1.55,yellow,0.4,oneWay:true)
            } else {
                line(p,q,1.55,yellow,0.4)
            }
            let edge = p + ring.normal(a)*14
            line(edge,edge+(q-p)*0.58,0.82,0xe0bd6b,0.32,1)
            if i.isMultiple(of:2) {
                box(edge-u*2,0.25,1.1,0.25,1.1,0x4986b5,0,0,1)
            }
            let start = ring.wall(a)+ring.normal(a)*8
            let end = ring.wall(b)+ring.normal(b)*8
            line(start-u*0.5,end+u*0.5,7.5,0x6d7475,0.238)
            line(start,start+(end-start)*0.57,0.5,white,0.27,1)
        }

        func join(_ a: Double, _ destination: Point) {
            let p = ring.lane(a), out = ring.normal(a)
            let curve = min(simd_distance(p,destination)*0.43,52)
            let radius = a == 0 ? ring.radii.x:ring.radii.y
            let turn = curve/(radius+ring.clearance(a))
            // The last few metres of each taxiway extend off the apron.
            let seam = a == 0 ? Point(p.x,-604) : Point(out.x*945,p.y)
            if simd_distance(p,seam)>1 { line(p,seam,1.55,yellow,0.4) }
            pavement([seam,destination])
            for s in [-1.0,1] {
                let path = arc(ring.lane(a+s*turn),p,p+out*curve,6)
                for (u,v) in zip(path,path.dropFirst()) { line(u,v,1.55,yellow,0.41) }
            }
        }
        join(0,Point(ring.center.x,-650))
        // Break up the long arc between the crown and the side exits.
        // Join at surveyed vertices, inside the landscaped apron islands.
        for index in [-step,step] {
            let p = ring.lane(Double(index)*ring.arc/Double(ring.profile.bays))
            pavement([p,Point(p.x,-650)])
        }
        for s in [-1.0,1] where ring.center.x * s > 0 || ring.profile == .oval {
            join(s * .pi / 2,Point(s*970,ring.center.y))
        }
    }

    /// Daylit transfer hubs with radial galleries. The two larger courts
    /// have reflecting pools and a walking circuit through the groves.
    private func ringGarden(_ ring: BoardingRing, spokes: Int, terminal: Int) {
        let c = ring.center, r = ring.radii.x * ring.profile.inner
        let large = ring.profile == .garden
        let core = large ? 46.0 : 34
        part("drum",c,0.2,r*2.06,0.22,r*2.06,0x8b9d62,0,4)
        part("drum",c,0.42,core*2+22,0.17,core*2+22,0xd2cec0)
        let step = 2 * Double.pi / Double(spokes)
        for i in 0..<spokes {
            let a = Double(i)*step
            let out = Point(sin(a),-cos(a))
            let start = core - 4
            let end = r + 6
            hall(c+out*((start+end)/2),end-start,large ? 20:14,10,a - .pi/2)
            if large {
                let pool = c + Point(sin(a+step/2),-cos(a+step/2))*(r*0.49)
                let angle = a + step/2
                part("drum",pool,0.42,76,0.32,34,0xe3dfcb,angle)
                if (terminal+i).isMultiple(of:2) {
                    part("drum",pool,0.74,71,0.14,29,0x419697,angle)
                    for j in -1...1 {
                        let p = pool + Point(cos(angle),sin(angle))*Double(j*19)
                        part("drum",p,0.87,3,1.75,3,white)
                    }
                } else {
                    part("drum",pool,0.74,71,0.14,29,0x91a559,angle,4)
                    for j in -2...2 {
                        let p = pool + Point(cos(angle),sin(angle))*Double(j*12)
                        part("fanpalm",p,0.88,10,16,10,0x486c3d,angle,9)
                    }
                }
            }
            let n = large ? 14:6
            for j in 0..<n {
                let t = a + step * (Double(j)+0.5)/Double(n)
                let dir = Point(sin(t),-cos(t))
                let mid = c + dir * (r*0.82)
                box(mid,0.42,r*0.82*step/Double(n)+1,0.1,5,0xded4bb,t,0,1)
                if j == 0 || j == n-1 { continue }
                for row in [0.68,0.91] {
                    let p = c + dir * (r*row+Double(bits(6))-3)
                    let size = Double(7+bits(7))
                    part("elm",p,0.44,size,size*1.17,size,bits(2)==0 ? 0x4a773d:0x79983f,t,0,1)
                }
            }
        }
        part("drum",c,0.5,core*2,18,core*2,glass,0,2)
        part("drum",c,18,core*2+4,2,core*2+4,white)
        part("drum",c,20,core*1.55,4,core*1.55,glass)
        if large {
            part("drum",c,24,core*1.14,2,core*1.14,roof)
            part("drum",c,26,core*0.67,1.2,core*0.67,glass)
            for i in 0..<6 {
                let a = Double.pi*Double(i)/6
                box(c,27.2,core*0.68,0.7,1,white,a)
            }
        } else {
            part("drum",c,24,core*1.66,2,core*1.66,white)
            part("drum",c,26,core*1.39,1.2,core*1.39,layout.terminals[terminal].accent)
            mark(String(terminal+1),at:c,angle:0,level:27.4)
        }
    }
}
