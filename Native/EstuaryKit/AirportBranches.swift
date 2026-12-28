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
    fileprivate var boardingRows: [BoardingRow] {
        let north = Point(0,-1), south = Point(0,1)
        var rows = [BoardingRow]()
        if self == .delta {
            // Both faces of the midfield concourse, including the transfer hall.
            rows.append(.init(Point(-536,-509),Point(67,0),north,17,141,wide:true))
            rows.append(.init(Point(-536,-447),Point(67,0),south,17,117))
        }
        for sign in [-1.0,1] {
            let east = Point(sign,0)
            switch self {
            case .delta:
                rows.append(.init(Point(sign*270,314),east*67,north,5,131))
                rows.append(.init(Point(sign*29,149),south*66,east,2,129))
            case .orchard:
                rows.append(.init(Point(sign*32,34),south*65,east,4,134,wide:true))
                rows.append(.init(Point(sign*455,82),east*66,north,6,128))
                rows.append(.init(Point(sign*455,142),east*66,south,6,119))
                rows.append(.init(Point(sign*812,112),.zero,east,1,158,wide:true))
            default: return []
            }
            let arm = branchArm(sign)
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
            return .init(base:Point(0,27),tip:Point(side*378,-210),half:27,
                         first:105,pitch:62,count:6,lane:133)
        }
        return .init(base:Point(0,-128),tip:Point(side*471,-465),half:31,
                     first:153,pitch:65,count:7,lane:145)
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
                } else {
                    let span = sin(Double(i%8)*Double.pi/8)
                    h = 0.14 + 0.41*span + 0.26*sin(.pi*v) + 0.18*sin(.pi*u)
                }
                return V(Float(u-0.5),Float(h),Float(v-0.5))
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
        for wing in [false,true] {
            let name = wing ? "wingShell":"latticeShell"
            guard d.meshes[name] == nil else { continue }
            func sweep(_ i: Int,_ j: Int) -> V {
                let x = Double(i)/48, z = Double(j)/12-0.5
                let crown = 1-4*z*z
                let h: Double, width: Double
                if wing {
                    let tip = pow(x,5)
                    width = 0.81 + 0.17 * pow(2*x-1,2)
                    h = 0.08 + 0.56*crown + 0.31*tip + 0.17*pow(sin(x*2.5*Double.pi),2)*(1-x)
                } else {
                    width = 0.92 + 0.08 * cos(x*Double.pi*2)
                    h = 0.10 + 0.62*crown + 0.22*abs(sin(x*8*Double.pi))
                }
                return V(Float(x-0.5),Float(h),Float(z*width))
            }
            for i in 0..<48 {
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
                    if i == 47 { quad(c,V(c.x,0,c.z),V(e.x,0,e.z),e,2) }
                }
            }
            store(name)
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
        if plan.family == .starfish { starTerminal(); return }
        branchHeadHouse(delta)
        let fork = plan.family.branchArm(1).base
        // Keep the spine and piers flush with their glass stand walls.
        func pier(_ a: Point,_ b: Point,_ width: Double,_ height: Double) {
            let v = b-a, theta = atan2(v.y,v.x), length = simd_length(v)
            let center = (a+b)/2
            box(center,0.2,length,height,width,glass,theta,2)
            for y in [1.0,height/2,height] {
                box(center,y,length+1,1.45,width+2,metal,theta)
            }
            box(center,height+1.45,length+2,0.8,width+4,white,theta)
            let span = delta ? width*1.18 : width*1.31
            part(delta ? "latticeShell":"wingShell",center,height+2.2,length+4,
                 delta ? 8:15,span,delta ? white:0xebe2cc,theta)
        }
        pier(Point(0,348),fork+Point(0,delta ? 0:84),delta ? 58:64,17)
        if delta {
            pier(Point(-580,-478),Point(580,-478),62,17)
            box(Point(0,-478),19,128,6.3,60,glass,0,2)
            for i in -2...2 {
                let p = Point(Double(i)*26,-478)
                part("barrel",p,25,26,6,64,white)
                box(p,30.6,16,0.74,28,0x558699)
            }
            // A glazed transfer lantern with three curved fins gathers
            // the splayed piers above the central Y junction.
            part("drum",fork,0.18,137,23,137,glass,0,2)
            part("drum",fork,23,146,3,146,white)
            part("drum",fork,26,116,4,116,0x40748b)
            for a in [Double.pi/2,-0.56,Double.pi+0.56] {
                let p = fork + Point(cos(a),sin(a))*30
                part("wingShell",p,30,88,14,34,white,a)
            }
            part("drum",fork,40,30,3,30,0x508390)
            pad(Point(0,-630),1240,22,slab,0.18)
            branchLane([Point(-970,-330),Point(970,-330)])
        } else {
            palmCourt(fork)
        }
        for sign in [-1.0,1] {
            let arm = plan.family.branchArm(sign)
            pier(fork + arm.axis*(delta ? 0:84),arm.tip,arm.half*2,17)
            if !delta {
                pier(Point(sign*266,344),Point(sign*396,112),49,15)
                pier(Point(sign*382,112),Point(sign*812,112),60,17)
                part("drum",Point(sign*398,112),0.2,83,19,83,glass,0,2)
                part("drum",Point(sign*398,112),19,86,8,86,white)
                part("drum",Point(sign*398,112),27,54,2,54,0x437785)
            }
            branchLanes(arm,sign)
        }
        for (rowID,row) in plan.family.boardingRows.enumerated() {
            for j in 0..<row.count {
                let heavy = (j+rowID+Int(plan.seed%5)) % 3 == 0
                let scale = heavy ? (row.wide ? 1.47:1.20) : 1.04
                gate(row.first+row.step*Double(j),row.outward,scale,row.distance)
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
        let depth = delta ? 152.0:140
        let z = 466 - depth/2, h = delta ? 21.0:24
        let tint = delta ? 0x41808a:0xb18858
        for t in layout.terminals {
            let p = Point(t.x,z)
            box(p,0.24,t.width,h,depth,glass,0,40)
            for y in [0.55,h*0.46,h] { box(p,y,t.width,1.3,depth+3,metal) }
        }
        // Distinctive check-in shells cover the neighbouring entrance bays
        // continuously, including the pedestrian transfer concourse.
        part(delta ? "vaultGrid":"tidalRoof",Point(0,z),h+1.2,1188,delta ? 17:25,depth+12,
             delta ? 0xf0efe8:0xe9dac2)
        pad(Point(0,475),1180,20,0xaba9a1,0.24)
        for k in 0..<20 {
            let x = (Double(k)-9.5)*59
            let nearBridge = abs(abs(x)-(delta ? 242:312))<33
            box(Point(x,467),0.23,34,6.3,4,0x22546a,0,2)
            box(Point(x,476),7.25,58,0.72,19,white)
            box(Point(x,485),7.3,58,1.05,1.2,tint)
            let q = Point(x,480)
            for side in [-1.0,1] {
                box(q+Point(side*24,0),0.2,1.2,7.2,1.2,metal)
            }
            if !nearBridge {
                box(Point(x,467),12,48,2.8,1.6,tint)
            }
        }
    }

    private func branchApron() {
        pad(Point(0,-90),1940,1068,slab,0.18)
        for i in -23...23 {
            let x = Double(i)*42
            line(Point(x,-624),Point(x,444),0.39,0x777d7a,0.21,1)
            if i < 23 {
                let j = (i*i + Int(plan.seed%23)) % 24
                pad(Point(x+21,Double(j)*42-567),42,42,i%2 == 0 ? 0xa1a19b:0x939691,0.19)
            }
        }
        for i in -14...10 {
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
        for s in [-1.0,1] {
            let p = Point(s*786,365)
            pad(p,260,128,0x85888b,0.23)
            line(Point(s*580,387),Point(s*889,387),12,asphalt,0.26)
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
    }

    private func branchLane(_ path: [Point]) {
        for (a,b) in zip(path,path.dropFirst()) {
            let u = simd_normalize(b-a)
            line(a-u,b+u,30,0x868984,0.225)
            line(a,b,1.57,yellow,0.39)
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
        let reach = low+arm.axis*(arm.first+arm.pitch*Double(arm.count-1))
        branchLane([q(x,delta ? 250:274),bottom,reach,q(970,reach.y)])
        if delta {
            branchLane([q(x,183),q(970,183)])
            branchLane([q(738,183),q(738,-650)])
        } else {
            branchLane([q(x,-46),q(970,-46)])
            branchLane([q(417,261),q(914,261),q(914,112),q(970,112)])
            branchLane([q(914,112),q(914,-650)])
        }
    }
}
