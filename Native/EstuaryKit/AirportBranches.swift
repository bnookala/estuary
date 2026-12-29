import Foundation
import simd

/// A wall, its line of stands and the lead-in markings share an axis.
/// Both ends of the lead-in are derived from the wall before rotation.
private struct BoardingRow {
    let first, step, outward: Point
    let count: Int
    let distance: Double
    let wide: Bool

    init(_ p: Point, _ delta: Point, _ direction: Point, _ n: Int, _ metres: Double, wide: Bool = false) {
        first = p
        step = delta
        outward = direction
        count = n
        distance = metres
        self.wide = wide
    }
}

extension AirportPlan.Family {
    // Insert whole stand bays between the fixed airside fork and the
    // check-in precinct. Everything attached to the latter moves together.
    private var addedBays: Int { 8 }
    private var spinePitch: Double {
        switch self {
        case .delta: return 66
        case .orchard: return 65
        default: return 0
        }
    }
    var branchExtension: Double { Double(addedBays)*spinePitch }

    fileprivate func frontagePoint(_ x: Double,_ z: Double) -> Point {
        Point(x,z+branchExtension)
    }

    fileprivate var boardingRows: [BoardingRow] {
        let north = Point(0,-1), south = Point(0,1)
        var rows = [BoardingRow]()
        if self == .delta {
            // Thirteen stands on each face of the midfield building.
            rows.append(.init(Point(-444,-477),Point(74,0),north,13,173,wide:true))
            rows.append(.init(Point(-444,-423),Point(74,0),south,13,93))
            // Nine more wrap the north satellite. Leave the bridge tower
            // clear on the south face and pass under it on the taxiway.
            let outer = branchArm(1).outerLaneEnd
            rows.append(.init(frontagePoint(492,10),Point(68,0),north,5,10-outer.y))
            rows.append(.init(frontagePoint(612,82),Point(68,0),south,3,101))
            rows.append(.init(frontagePoint(804,46),.zero,Point(1,0),1,110,wide:true))
        }
        for sign in [-1.0,1] {
            let east = Point(sign,0)
            switch self {
            case .delta:
                rows.append(.init(frontagePoint(sign*270,314),east*67,north,sign > 0 ? 4:5,131))
                rows.append(.init(Point(sign*29,149),south*spinePitch,east,2+addedBays,129))
            case .orchard:
                rows.append(.init(Point(sign*32,34),south*spinePitch,east,4+addedBays,134,wide:true))
                rows.append(.init(frontagePoint(sign*455,82),east*66,north,6,128))
                rows.append(.init(frontagePoint(sign*455,142),east*66,south,6,119))
                rows.append(.init(frontagePoint(sign*812,112),.zero,east,1,158,wide:true))
            default: return []
            }
            let arm = branchArm(sign)
            if self == .orchard {
                // The last pair of lounges turns parallel to the taxiway.
                rows.append(.init(Point(sign*569,-476),.zero,north,1,174,wide:true))
                rows.append(.init(Point(sign*569,-414),.zero,south,1,arm.outerLaneEnd.y+414))
            }
            for side in [-1.0,1] {
                let normal = arm.normal * side
                let origin = arm.base + arm.axis * arm.first + normal * arm.half
                rows.append(.init(origin,arm.axis*arm.pitch,normal,arm.count,arm.lane-arm.half,wide:side < 0))
            }
        }
        return rows
    }

    fileprivate func branchArm(_ side: Double) -> BoardingArm {
        if self == .delta {
            return .init(base:Point(0,-8),tip:Point(side*412,-225),half:27,
                         first:111,pitch:62,count:6,lane:133)
        }
        return .init(base:Point(0,-128),tip:Point(side*471,-445),half:31,
                     first:153,pitch:65,count:6,lane:145)
    }

    /// Keep the same pier bearings in the distant city atlas.
    func traceBranches(_ stroke:(Point,Point,Double)->Void) {
        let fork = branchArm(1).base
        let foot = frontagePoint
        stroke(foot(0,348),fork,self == .delta ? 58:64)
        if self == .delta {
            stroke(Point(-486,-450),Point(486,-450),54)
            stroke(foot(454,46),foot(804,46),72)
            stroke(foot(534,75),foot(534,315),22)
            stroke(foot(-590,348),foot(590,348),68)
            stroke(foot(-308,390),foot(308,390),152)
        } else {
            stroke(foot(-360,380),foot(360,380),172)
        }
        for sign in [-1.0,1] {
            let arm = branchArm(sign)
            stroke(fork,arm.tip,arm.half*2)
            if self == .orchard {
                stroke(arm.tip,Point(sign*622,-445),62)
                stroke(foot(sign*266,344),foot(sign*396,112),54)
                stroke(foot(sign*396,112),foot(sign*812,112),60)
            }
        }
    }

    var branchGateCount: Int {
        self == .starfish ? AirportPlan.starGateCount : boardingRows.reduce(0) { $0 + $1.count }
    }
}

private struct BoardingArm {
    let base, tip: Point
    let half, first, pitch: Double
    let count: Int
    let lane: Double
    var outerLaneEnd: Point {
        base+normal*lane+axis*(first+pitch*Double(count-1))
    }
    var axis: Point { simd_normalize(tip-base) }
    var normal: Point { Point((tip.x < 0 ? 1:-1)*axis.y,abs(axis.x)) }
}

extension AirportPlan {
    /// Sweep each rectangular shell over a continuous height field. The
    /// crown and the fascia share the same edge, including at the gables.
    static func installBranchMeshes(to bytes: inout Data, directory d: inout Directory) {
        installStarMeshes(to:&bytes,directory:&d)
        typealias V = SIMD3<Float>
        var vertices = [Float]()
        func quad(_ a: V,_ b: V,_ c: V,_ e: V,_ slot: Float) {
            for (p,q,r) in [(a,b,c),(a,c,e)] {
                let n = simd_normalize(simd_cross(q-p,r-p))
                for v in [p,q,r] { vertices += [v.x,v.y,v.z,n.x,n.y,n.z,slot] }
            }
        }
        func store(_ name: String) {
            d.meshes[name] = .init(offset:bytes.store(vertices),count:vertices.count/7)
            vertices.removeAll(keepingCapacity:true)
        }
        for wave in [false,true] {
            let name = wave ? "tidalRoof":"vaultGrid"
            guard d.meshes[name] == nil else { continue }
            let columns = wave ? 144:224, rows = 24
            func top(_ i: Int,_ j: Int) -> V {
                let v = Double(j)/Double(rows)
                var u = Double(i)/Double(columns)
                let h: Double
                if wave {
                    // Each strip of the wave follows its own curved bay.
                    // Keep both edges of the rooflight on exact grid lines.
                    let bay = min(8,i/16)
                    let x = Double(i-16*bay)/8-1
                    let t = min(1,max(0,(v-0.125)/0.75))
                    let bow = 0.36*cos(v * .pi)
                    let radius = 0.017 + 0.295*pow(sin(t * .pi),0.67)
                    let xRoof: Double
                    if x < -0.25 {
                        xRoof = -1+(1+bow-radius)*(x+1)/0.75
                    } else if x > 0.25 {
                        xRoof = 1-(1-bow-radius)*(1-x)/0.75
                    } else {
                        xRoof = bow+4*x*radius
                    }
                    u = (Double(bay)+(xRoof+1)*0.5)/9
                    let crest = 0.5 + 0.5*cos((u*3.0+v*0.42)*Double.pi*2)
                    h = 0.14 + 0.52*crest + 0.27*sin(v * .pi) + 0.065*pow(2*u-1,2)
                    // An outward sweep at both corners of the check-in hall.
                    u = 0.5 + (u-0.5)*(1-0.096*sin(.pi*v))
                } else {
                    let span = sin(Double(i%8)*Double.pi/8)
                    h = 0.14 + 0.41*span + 0.26*sin(.pi*v) + 0.18*sin(.pi*u)
                }
                let eave = wave ? v-0.06*pow(sin(.pi*u*2),2)*(v-0.5):v
                return V(Float(u-0.5),Float(h),Float(eave-0.5))
            }
            func base(_ p: V) -> V { V(p.x,0,p.z) }
            for i in 0..<columns {
                for j in 0..<rows {
                    let a=top(i,j), b=top(i,j+1), c=top(i+1,j+1), e=top(i+1,j)
                    let lane = i%(wave ? 16:8)
                    let light = wave ? ((6...9).contains(lane) && (3...20).contains(j)):
                        ((3...4).contains(lane) && (3...20).contains(j) && j%6 != 0)
                    quad(a,b,c,e,light ? 3:0)
                    let lift = V(0,0.009,0)
                    let edge = wave ? lane==6 || lane==10:lane==3 || lane==5
                    if lane==0 || edge || (light && lane%2==0) {
                        let width: Float = edge ? 0.97:lane==0 ? 1.32:0.38
                        let w = min(0.34,width/(1188*(e.x-a.x)))
                        let v = min(0.34,width/(1188*(c.x-b.x)))
                        quad(a+lift,b+lift,b+(c-b)*v+lift,a+(e-a)*w+lift,light ? 10:19)
                    }
                    if light && j%2==0 {
                        quad(e+lift,a+lift,a+(b-a)*0.074+lift,e+(c-e)*0.074+lift,10)
                    }
                    if i == 0 { quad(a,base(a),base(b),b,0) }
                    if i == columns-1 { quad(c,base(c),base(e),e,0) }
                    if j == 0 { quad(e,base(e),base(a),a,0) }
                    if j == rows-1 { quad(b,base(b),base(c),c,0) }
                }
            }
            store(name)
        }

        // Each pier has a sculpted broad eave. Three uninterrupted ribbons
        // taper towards an uplifted outer tip without changing gate spacing.
        // Repeat the ribs at their original spacing along the longer
        // concourses, with one continuous skin from hall to fork.
        for (name,wing,cycles) in [("wingShell",true,1),("latticeShell",false,1),
                                   ("wingSpine",true,3),("latticeSpine",false,3)] {
            let columns = 48*cycles
            guard d.meshes[name] == nil else { continue }
            func sweep(_ i: Int,_ j: Int) -> V {
                let x = Double(i)/Double(columns), z = Double(j)/12-0.5
                let t = Double(i)/48
                let crown = 1-4*z*z
                let h: Double, width: Double
                if wing {
                    let tip = pow(x,5)
                    let bay = cycles == 1 ? pow(2*x-1,2):pow(cos(t*Double.pi),2)
                    width = 0.81 + 0.17 * bay
                    h = 0.08 + 0.56*crown + 0.31*tip + 0.17*pow(sin(t*2.5*Double.pi),2)*(1-x)
                } else {
                    width = 0.92 + 0.08 * cos(t*Double.pi*2)
                    h = 0.10 + 0.62*crown + 0.22*abs(sin(t*8*Double.pi))
                }
                return V(Float(x-0.5),Float(h),Float(z*width))
            }
            for i in 0..<columns {
                for j in 0..<12 {
                    let a = sweep(i,j), b = sweep(i,j+1), c = sweep(i+1,j+1), e = sweep(i+1,j)
                    let glass = wing ? (j == 2 || j == 9) : (j == 5 || j == 6)
                    quad(a,b,c,e,glass ? 3:0)
                    let lift = V(0,0.018,0)
                    if glass || i%3 == 0 {
                        let w: Float = i%3 == 0 ? 0.085:0.035
                        quad(a+lift,b+lift,b+(c-b)*w+lift,a+(e-a)*w+lift,glass ? 10:19)
                    }
                    if j == 0 { quad(e,V(e.x,0,e.z),V(a.x,0,a.z),a,wing ? 4:2) }
                    if j == 11 { quad(b,V(b.x,0,b.z),V(c.x,0,c.z),c,wing ? 4:2) }
                    if i == 0 { quad(a,V(a.x,0,a.z),V(b.x,0,b.z),b,2) }
                    if i == columns-1 { quad(c,V(c.x,0,c.z),V(e.x,0,e.z),e,2) }
                }
            }
            store(name)
        }

        // A swept shoulder on the bisector between each pair of piers
        // ties the three roofs into one. On Orchard the centre is open
        // around the dome. On Delta it is a narrow triangular rooflight.
        for family in [Family.delta,.orchard] {
            let delta = family == .delta
            let name = delta ? "deltaFork":"orchardFork"
            guard d.meshes[name] == nil else { continue }
            let rays = [family.branchArm(1).axis,Point(0,1),family.branchArm(-1).axis]
            let reach = delta ? 88.0:136, width = delta ? 31.0:36
            let eye = delta ? 10.0:78, control = delta ? 40.0:127
            for i in 0..<3 {
                let a = rays[i], b = rays[(i+1)%3]
                let start = a*reach + Point(-a.y,a.x)*width
                let end = b*reach + Point(b.y,-b.x)*width
                let corner = simd_normalize(a+b)*control
                func section(_ t:Double)->Point {
                    start*((1-t)*(1-t)) + corner*(2*t*(1-t)) + end*(t*t)
                }
                for j in 0..<48 {
                    let side = j>=36
                    func edge(_ k:Int)->Point {
                        if !side { return section(Double(k)/36) }
                        return b*reach+Point(b.y,-b.x)*(width*Double(42-k)/6)
                    }
                    let p = edge(j), q = edge(j+1)
                    func top(_ point:Point,_ row:Int) -> V {
                        let r = Double(row)/10
                        let u = simd_normalize(point)*(eye*(1-r))+point*r
                        let height = 0.98-0.34*r*r+0.016*sin(3*r*Double.pi)
                        return V(Float(u.x/300),Float(height),Float(u.y/300))
                    }
                    for k in 0..<10 {
                        let glass = side ? (4...7).contains(j-36) : (k==1 || k==6)
                        quad(top(p,k),top(q,k),top(q,k+1),top(p,k+1),glass ? 3:0)
                    }
                    if !side {
                        let u = top(p,10), v = top(q,10)
                        quad(u,v,V(v.x,0,v.z),V(u.x,0,u.z),j%4==0 ? 19:3)
                    }
                }
            }
            store(name)
        }

        if d.meshes["prayerDome"] == nil {
            // A ring of ribs curves up to the circular crown light.
            func dome(_ i:Int,_ j:Int) -> V {
                let a = Double(i%96)*Double.pi/48, b = Double(j)*Double.pi/32
                return V(Float(0.5*cos(a)*cos(b)),Float(sin(b)),Float(0.5*sin(a)*cos(b)))
            }
            for i in 0..<96 {
                for j in 0..<15 {
                    quad(dome(i,j),dome(i,j+1),dome(i+1,j+1),dome(i+1,j),i%4==0 ? 19:0)
                }
                let peak = V(0,1,0), a = dome(i,15), b = dome(i+1,15)
                let n = simd_normalize(simd_cross(peak-a,b-a))
                for v in [a,peak,b] { vertices += [v.x,v.y,v.z,n.x,n.y,n.z,3] }
            }
            store("prayerDome")
        }

        // A rising glass annulus leaves an unobstructed opening over
        // the palms. White transverse ribs span the skylight in pairs.
        guard d.meshes["palmCourt"] == nil else { return }
        let profile: [(Double,Double,Float)] = [
            (0.5,0,0),(0.5,0.30,2),(0.5,0.34,2),(0.45,0.48,2),
            (0.417,0.69,17),(0.377,0.87,17),(0.34,0.97,17),(0.31,1,2),
            (0.293,0.99,17),(0.263,0.86,17),(0.236,0.59,2),(0.232,0.34,0),(0.232,0,0)
        ]
        func court(_ i: Int,_ j: Int) -> V {
            let a = Double(i%144)*Double.pi/72
            let (r,h,_) = profile[j]
            return V(Float(r*sin(a)),Float(h),Float(-r*cos(a)))
        }
        for i in 0..<144 {
            for j in 0..<(profile.count-1) {
                let tint: Float = i%6 == 0 && j>=4 && j<=9 ? 2:profile[j].2
                quad(court(i,j),court(i,j+1),court(i+1,j+1),court(i+1,j),tint)
            }
        }
        store("palmCourt")
    }
}

extension Airfield {
    func branchTerminals() {
        let delta = plan.family == .delta
        branchApron()
        if plan.family == .starfish {
            starTerminal()
            return
        }
        let foot = plan.family.frontagePoint
        let start = model.parts.count
        branchHeadHouse(delta)
        model.translate(from:start,by:foot(0,0))
        let fork = plan.family.branchArm(1).base
        // Keep the spine and piers flush with their glass stand walls.
        func pier(_ a: Point,_ b: Point,_ width: Double,_ height: Double, spine: Bool = false) {
            let v = b-a, theta = atan2(v.y,v.x), length = simd_length(v)
            let center = (a+b)/2
            box(center,0.2,length,height,width,glass,theta,2)
            for y in [1.0,height/2,height] {
                box(center,y,length+1,1.45,width+2,metal,theta)
            }
            box(center,height+1.45,length+2,0.8,width+4,white,theta)
            let span = delta ? width*1.18 : width*1.31
            let mesh = delta ? (spine ? "latticeSpine":"latticeShell"):(spine ? "wingSpine":"wingShell")
            part(mesh,center,height+2.2,length+4,
                 delta ? 8:15,span,delta ? white:0xebe2cc,theta)
        }
        pier(foot(0,348),fork+Point(0,delta ? 0:84),delta ? 58:64,17,spine:true)
        if delta {
            for sign in [-1.0,1] {
                pier(foot(sign*298,348),foot(sign*590,348),68,15)
                // The flared collar between the check-in vaults and the Y
                // narrows before the first gate on the trunk.
                pier(foot(0,251),foot(sign*171,333),34,17)
            }
            // Shorten the vaults towards the back of the triangular
            // transfer hall so the roof meets both sloping outer walls.
            for i in -6...6 {
                let x = Double(i)*18
                let start = 251+abs(x)*82/171
                let p = foot(x,(321+start)/2)
                box(p,0.21,18,17,321-start,glass,0,2)
                part("barrel",p,17,321-start,4,18,white,.pi/2)
            }
            pier(Point(-486,-450),Point(486,-450),54,17)
            pier(foot(454,46),foot(804,46),72,16)
            let bridgeStart = model.parts.count
            skyBridge()
            model.translate(from:bridgeStart,by:foot(0,0))
            box(Point(0,-450),19,128,6.3,52,glass,0,2)
            for i in -2...2 {
                let p = Point(Double(i)*26,-450)
                part("barrel",p,25,26,6,56,white)
                box(p,30.6,16,0.74,28,0x558699)
            }
            part("deltaFork",fork,0.22,300,35,300,white)
            part("drum",fork,28,23,7,23,0x4c778e)
            branchLane([Point(-970,-330),Point(970,-330)])
        } else {
            part("orchardFork",fork,0.22,300,41,300,0xebe2cc)
            palmCourt(fork)
        }
        for sign in [-1.0,1] {
            let arm = plan.family.branchArm(sign)
            pier(fork + arm.axis*(delta ? 0:84),arm.tip,arm.half*2,17)
            if !delta {
                pier(arm.tip-Point(sign*14,0),Point(sign*622,-445),62,17)
                pier(foot(sign*266,344),foot(sign*396,112),49,15)
                pier(foot(sign*382,112),foot(sign*812,112),60,17)
                part("drum",foot(sign*398,112),0.2,83,19,83,glass,0,2)
                part("drum",foot(sign*398,112),19,86,8,86,white)
                part("drum",foot(sign*398,112),27,54,2,54,0x437785)
            }
            branchLanes(arm,sign)
        }
        westRamp()
        for (rowID,row) in plan.family.boardingRows.enumerated() {
            for j in 0..<row.count {
                let heavy = (j+rowID+Int(plan.seed%5)) % 3 == 0
                let scale = heavy ? (row.wide ? 1.47:1.20) : 1.04
                let wall=row.first+row.step*Double(j)
                let wide=delta ? rowID==0 && abs(j-6)==3 : row.count == 1 && wall.y < -470
                gate(wall,row.outward,scale,row.distance,heavy:wide)
            }
        }
    }

    /// The satellite is separated from the main gate lounges by an
    /// active taxiway. Keep the full 200 m span clear of columns.
    private func skyBridge() {
        for z in [98.0,330] {
            let p = Point(534,z)
            box(p,0.24,48,38,36,glass,0,2)
            for level in [6,18,26,37] {
                box(p,Double(level),50,1.5,38,metal)
            }
            part("barrel",p,38,54,5,40,white)
        }
        let p = Point(534,214)
        box(p,28,20,2,200,metal)
        box(p,30,19,6,200,glass,0,2)
        part("barrel",p,36,202,3,22,white,.pi/2)
        box(p,38.9,7,0.4,198,0x588394)
        for s in [-1.0,1] {
            for i in -8...8 {
                box(p+Point(s*9.5,Double(i)*11.6),30,0.6,6,0.6,white)
            }
        }
    }

    private func palmCourt(_ p: Point) {
        part("palmCourt",p,0.2,216,46,216,glass,0,2)
        part("drum",p,0.23,107,0.34,107,0x83a55b,0,4)
        part("drum",p,0.57,52,0.35,42,0xe2d7b9)
        part("drum",p,0.92,47,0.18,37,0x409594)
        for j in 0..<22 {
            let a = Double(j)*Double.pi/11
            let q = p + Point(sin(a),-cos(a))*Double(30+bits(14))
            if j%3 == 1 {
                part("elm",q,0.55,13,15,13,0x59843f)
            } else {
                part("fanpalm",q,0.55,13,Double(19+bits(9)),13,0x3d7043,a,9)
            }
        }
    }

    private func branchHeadHouse(_ delta: Bool) {
        let depth = delta ? 152.0:172
        let z = 466 - depth/2, h = delta ? 21.0:24
        let tint = delta ? 0x41808a:0xb18858
        let width = layout.frontage
        for hall in layout.terminals {
            let p = Point(hall.x,z), span = hall.width
            box(p,0.24,span,h,depth,glass,0,40)
            for y in [0.55,h*0.46,h] { box(p,y,span,1.3,depth+3,metal) }
        }
        // The wave projects beyond the glazed walls like a pair of wings.
        part(delta ? "vaultGrid":"tidalRoof",Point(0,z),h+1.2,delta ? 634:808,delta ? 17:28,depth+16,
             delta ? 0xf0efe8:0xe9dac2)
        pad(Point(0,475),width,20,0xaba9a1,0.24)
        let count = delta ? 14:12
        let bay = width/Double(count)
        for k in 0..<count {
            let x = (Double(k)+0.5)*bay-width/2
            let nearBridge = abs(abs(x)-(delta ? 242:312))<33
            box(Point(x,467),0.23,bay*0.62,6.3,4,0x22546a,0,2)
            box(Point(x,476),7.25,bay-0.6,0.72,19,white)
            box(Point(x,485),7.3,bay-0.6,1.05,1.2,tint)
            for side in [-1.0,1] {
                box(Point(x+side*bay*0.41,480),0.2,1.2,7.2,1.2,metal)
            }
            if !nearBridge {
                box(Point(x,467),12,bay*0.79,2.8,1.6,tint)
            }
        }
        // Continue the apron barrier from the service gates to the
        // narrower check-in hall and landscape the public side.
        for sign in [-1.0,1] {
            let run = 590-width/2
            let x = sign*(590-run/2)
            box(Point(x,452),0.12,run,2.5,0.42,0x59656c)
            pad(Point(x,464),run,22,0x758b52,0.25,0,4)
            for i in 0..<14 {
                let u = x+run*((Double(i)+0.5)/14-0.5)
                box(Point(u,452),0.12,0.55,2.95,0.55,metal)
                part(delta ? "crown":"fanpalm",Point(u,464),0.27,10,10+Double(i%3),10,0x466839)
            }
        }
    }

    private func branchApron() {
        let extra = plan.family.branchExtension
        pad(Point(0,-630),1240,22,slab,0.18)
        pad(Point(0,-90+extra/2),1940,1068+extra,slab,0.18)
        for i in -23...23 {
            let x = Double(i)*42
            line(Point(x,-624),Point(x,444+extra),0.39,0x777d7a,0.21,1)
            if i < 23 {
                let j = (i*i + Int(plan.seed%23)) % 24
                pad(Point(x+21,Double(j)*42-567),42,42,i%2 == 0 ? 0xa1a19b:0x939691,0.19)
            }
        }
        for i in -14...Int((444+extra)/42) {
            let y = Double(i)*42
            line(Point(-970,y),Point(970,y),0.39,0x777d7a,0.21,1)
        }
        if plan.family == .starfish {
            // Keep the two outer pier loops clear all the way round.
            // The small service buildings now sit between the pier tips.
            for side in [-1.0,1] {
                let u = 807*side
                pad(Point(u,0),115,282,0x8f9292,0.23)
                line(Point(u+side*18,-135),Point(u+side*18,135),12,asphalt,0.27)
                line(Point(u+side*18,0),Point(side*970,0),12,asphalt,0.27)
                for i in -3...3 {
                    let p = Point(u-side*20,Double(i)*36)
                    box(p,0.28,38,6.5,34,0x497283)
                    part("barrel",p,6.78,38,3,35,roof)
                    part("van",p+Point(side*66,0),0.3,2.6,3.1,7,white)
                }
            }
            return
        }
        let serviceStart = model.parts.count
        for s in [-1.0,1] {
            let p = Point(s*786,365)
            pad(p,260,128,0x85888b,0.23)
            // Baggage vehicles turn in behind the check-in hall. The
            // service lane stays on the secure side of the planted strip.
            let start = layout.frontage/2
            let way = [Point(s*start,402),Point(s*602,402),Point(s*643,387),Point(s*897,387)]
            for (a,b) in zip(way,way.dropFirst()) {
                let u = simd_normalize(b-a)
                line(a-u*2,b+u*2,12,asphalt,0.26)
                line(a,b,0.48,white,0.3,1)
            }
            if plan.family == .orchard {
                for i in 0..<4 {
                    let q = Point(s*(437+Double(i)*54),361)
                    box(q,0.22,52,9,42,0x668184,0,13)
                    part("barrel",q,9.22,53,3.8,43,roof)
                    box(q+Point(0,22),6,48,0.9,8,white)
                    for x in [-12.0,12] {
                        box(q+Point(x,21),0.24,9,5,0.5,0x40545d)
                        part("van",q+Point(x,29),0.25,2.6,3.1,7,white)
                    }
                }
            }
            for i in 0..<7 {
                let x = s*(682+Double(i)*34)
                box(Point(x,411),0.28,32,6.5,25,0x497283)
                part("barrel",Point(x,411),6.78,34,3,27,roof)
                line(Point(x,311),Point(x,378),0.72,white,0.29,1)
                for j in 1...3 {
                    part("van",Point(x-s*7,310+Double(j)*16),0.28,2.6,3.1,7,j%2==0 ? metal:white,0,0,1)
                }
                box(Point(x,421),0.3,0.92,22,0.92,metal)
                box(Point(x,421),22.3,9,1,1.4,white)
            }
        }
        model.translate(from:serviceStart,by:Point(0,extra))
    }

    private func branchLane(_ path: [Point],oneWay:Bool = false) {
        for (a,b) in zip(path,path.dropFirst()) {
            let u = simd_normalize(b-a)
            line(a-u,b+u,30,0x868984,0.225)
            line(a,b,1.57,yellow,0.39,oneWay:oneWay)
        }
    }

    private func branchLanes(_ arm: BoardingArm,_ side: Double) {
        let delta = plan.family == .delta
        func q(_ x: Double,_ z: Double) -> Point { Point(x*side,z) }
        // The inside pair of lanes meet on the bisector above the fork.
        let high = arm.base-arm.normal*arm.lane
        let top = high-arm.axis*(high.x/arm.axis.x)
        let end = high+arm.axis*(arm.first+arm.pitch*Double(arm.count-1))
        let z = delta ? -330.0:-650
        let junction = end+arm.axis*((z-end.y)/arm.axis.y)
        branchLane([top,junction])
        let low = arm.base+arm.normal*arm.lane
        let x = delta ? 158.0:166
        let bottom = low+arm.axis*((x*side-low.x)/arm.axis.x)
        let reach = arm.outerLaneEnd
        let extra = plan.family.branchExtension
        let south = (delta ? 183.0:112)+extra
        let cross = (delta ? reach.y:-46)+extra
        branchLane([q(x,(delta ? 250:262)+extra),q(x,cross)])
        branchLane([q(x,cross),bottom],oneWay:true)
        branchLane([bottom,reach,q(970,reach.y)])
        taxiRoute([q(x,cross),q(970,cross)])
        branchLane([q(970,207),q(970,south)])
        if delta {
            branchLane([q(x,south),q(970,south)])
        } else {
            branchLane([q(417,261+extra),q(914,261+extra),q(914,south),q(970,south)])
        }

        // Allow the full ground separation between incoming aircraft on
        // the outside and pushbacks facing north on the stand side.
        let bypass = x+108
        let join = bottom+arm.axis*((bypass-x)*side/arm.axis.x)
        let middle = (reach.y+cross)/2
        let feed = side < 0 ? 810.0:820
        taxiRoute([join,q(bypass,cross)],oneWay:true)
        let transfer = (middle+cross)/2
        taxiRoute([q(x,transfer),q(bypass,transfer)])
        taxiRoute([q(x,middle),q(970,middle)])
        // Continue the two through routes from the runway collector. Fan
        // out around the end stands before reaching the satellite and wings.
        let turn = delta && side < 0 ? feed:914
        var path = [q(feed,-650)]
        if feed != turn {
            let bend = q(feed,cross-163), exit = q(turn,cross-27)
            let v = simd_normalize(exit-bend)
            path += arc(bend-Point(0,48),bend,bend+v*48,5)
            path += arc(exit-v*44,exit,exit+Point(0,44),5)
        }
        path.append(q(turn,south))
        taxiRoute(path)
        for z in [middle,cross] {
            for d in [-1.0,1] {
                if z == middle || d < 0 {
                    taxiTurn(q(bypass,z+d*68),q(bypass,z),q(bypass+68,z))
                }
                taxiTurn(q(x,z+d*57),q(x,z),q(x+57,z))
            }
        }
        if delta {
            for d in [-1.0,1] {
                taxiTurn(q(feed+d*70,-330),q(feed,-330),q(feed,-400))
                taxiTurn(q(feed+d*70,-330),q(feed,-330),q(feed,-260))
            }
        }
        for z in [reach.y,middle] {
            for d in [-1.0,1] {
                taxiTurn(q(feed-73,z),q(feed,z),q(feed,z+d*73))
            }
        }
        taxiTurn(q(feed,-568),q(feed,-650),q(feed-82,-650))
        taxiTurn(q(feed,-568),q(feed,-650),q(feed+74,-650))
        taxiTurn(q(turn-62,cross),q(turn,cross),q(turn,cross+62))
        // Leave a verge inside the fork. Offset its sloping end from the
        // actual diagonal line, so the concrete follows the wing tips.
        let margin = 52.0
        let inner = bypass+margin, outer = feed-margin
        let knee = abs(reach.x)+margin*(1-arm.normal.y)/abs(arm.normal.x)
        let topEdge = join.y + margin*(1-abs(arm.normal.x))/arm.normal.y
        let north = reach.y+margin, edge = middle-margin
        taxiIsland([q(inner,topEdge),q(knee,north),q(outer,north),q(outer,edge),q(inner,edge)])

        // Opposite the Sky Bridge, or between the two eastern concourses,
        // create a bus-served ramp with independent pushback on each face.
        if delta && side < 0 {
            transferRamp(from:cross,to:south,first:-690,count:6)
        } else if !delta && side > 0 {
            transferRamp(from:middle,to:cross,first:365,count:6)
        }
        if delta || side < 0 {
            // Sweeping diagonal departure route. Carry the line tangentially
            // into both cross aisles, leaving the rectangular apron intact.
            let a = q(bypass,cross), b = q(feed,middle)
            let entry = q(347,cross), exit = q(feed-112,middle)
            let v = simd_normalize(exit-entry)
            let curve = arc(a,entry,entry+v*94) + arc(exit-v*104,exit,b)
            taxiRoute(curve)
            let depth = cross-middle
            taxiIsland([q(inner,middle+54),q(feed-296,middle+54),
                        q(inner,middle+depth*0.58)])
        }
    }

    // Through routes have dark asphalt, concrete shoulders and yellow
    // centrelines above the apron joints. Short chords avoid square corners.
    private func taxiRoute(_ path: [Point],oneWay:Bool = false) {
        for (a,b) in zip(path,path.dropFirst()) {
            let u = simd_normalize(b-a)
            line(a-u*1.5,b+u*1.5,41,0x858985,0.235)
            line(a-u*1.5,b+u*1.5,27,0x696e6d,0.255)
            line(a-u*0.2,b+u*0.2,1.57,yellow,0.40,oneWay:oneWay)
        }
    }

    private func taxiTurn(_ a:Point,_ b:Point,_ c:Point) {
        taxiRoute(arc(a,b,c,6))
    }

    private func taxiIsland(_ corners:[Point]) {
        var outline = [Point]()
        for i in corners.indices {
            let p = corners[i]
            func tangent(_ j:Int) -> Point {
                let v = corners[(i+j+corners.count)%corners.count]-p
                return p+v*min(0.4,45/simd_length(v))
            }
            outline += arc(tangent(-1),p,tangent(1),4)
        }
        model.turf(outline,color:plan.family == .delta ? 0x7d914f:0xa49b73)
    }

    // A stand without a jet bridge. The nose stop, wing clearance box and
    // vehicle equipment area follow the same axis at both types of ramp.
    private func hardstand(_ lane:Point,_ stop:Point,_ scale:Double) {
        let u = simd_normalize(stop-lane), v = Point(-u.y,u.x)
        let yaw = atan2(u.y,u.x), w = 20.5*scale
        line(lane,stop,1.4,yellow,0.42)
        line(stop-v*7,stop+v*7,1.2,white,0.43)
        for sign in [-1.0,1] {
            let edge = stop+v*(sign*w)
            line(edge+u*4,edge-u*(40*scale),0.9,0xb75946,0.35)
            line(edge+u*4,edge+u*4-v*(sign*11),0.9,0xb75946,0.35)
        }
        let equipment = stop+v*(w+4)-u*11
        pad(equipment,25,7,0x818584,0.27,yaw)
        part("van",equipment,0.29,2.7,3.1,6.4,white,yaw + .pi/2)
        for j in 1...3 {
            box(equipment-u*Double(j*3+2),0.28,2.5,1.4,1.6,0xd9bb84,yaw,0,1)
        }
        if bits(100) < 68 { plane(stop-u*(18.85*scale),yaw,scale) }
    }

    private func transferRamp(from north:Double,to south:Double,first:Double,count:Int) {
        let pitch = 76.0, mid = (north+south)/2
        let span = Double(count)*pitch
        let center = Point(first+(span-pitch)/2,mid)
        pad(center,span+8,south-north-86,0xa1a29e,0.22)
        line(center-Point(span/2,0),center+Point(span/2,0),14,asphalt,0.27)
        // Only ramp vehicles cross here. Break the road surface and use
        // dashed boundaries through the aircraft lanes, with a yield bar
        // at each end of the crossing.
        let side = first < 0 ? -1.0:1
        let outer = side < 0 ? 1135.0:1206
        let inside = abs(center.x)+span/2
        let limit = side < 0 ? 765.0:791
        func at(_ x:Double,_ z:Double = 0) -> Point { Point(side*x,mid+z) }
        if side > 0 { pad(Point(1075,mid),210,78,slab,0.18) }
        else { pad(Point(-1063,mid),186,76,slab,0.18) }
        line(at(inside),at(limit),14,asphalt,0.28)
        line(at(1012),at(outer),14,asphalt,0.28)
        for x in [limit,1012] { line(at(x,-7),at(x,7),1.1,white,0.45) }
        for x in stride(from:limit,to:1007,by:12) {
            for d in [-7.0,7] { line(at(x,d),at(x+6,d),0.75,white,0.45) }
        }
        for i in 0..<count {
            let x = first+Double(i)*pitch
            if i%3 == 1 {
                part("coach",Point(x,mid+(i == 1 ? 3.5:-3.5)),0.32,2.7,3.3,12,white,.pi/2)
            }
            for side in [-1.0,1] {
                let p = Point(x,mid+side*24)
                hardstand(Point(x,side < 0 ? north:south),p,i%3 == 1 ? 1.42:1.15)
                line(Point(x-pitch/2,mid+side*8),Point(x+pitch/2,mid+side*8),0.8,white,0.32)
            }
            for j in -3...3 {
                pad(Point(x+Double(j)*10,mid),5,0.48,white,0.32,0,6,1)
            }
        }
    }

    private func westRamp() {
        // The outboard edge stays inside the closest transverse taxiway.
        pad(Point(-1063,0),186,1100,slab,0.18)
        line(Point(-1135,-541),Point(-1135,770),13,asphalt,0.265)
        for z in stride(from:-535.0,through:765,by:14) {
            pad(Point(-1135,z),0.55,7,white,0.29,0,6,1)
        }
        for i in -5...5 {
            let z = Double(i)*100
            pad(Point(-1065,z),113,98,i%2 == 0 ? 0x999c9b:0xa3a49d,0.22)
            hardstand(Point(-970,z),Point(-1106,z),i%3 == 0 ? 1.52:1.8)
            let mast = Point(-1149,z+37)
            box(mast,0,0.9,25,0.9,metal)
            box(mast,25,2,1.6,8,white)
        }
    }
}
