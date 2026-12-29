import Foundation
import simd

/// Sections are measured from the centre of the lantern. Adjacent panels
/// meet on a common bisector. The sixth panel stops at the public doors.
private struct StarPier {
    let index: Int
    static let center = Point(0,25)
    static let root = 194.0
    static let lane = 132.0
    var street: Bool { index == 3 }
    var length: Double { street ? Self.root : index == 0 ? 588 : 660 }
    var axis: Point {
        let a = (street ? 180.0 : Double(index)*(abs(index)==2 ? 55.5 : 57)) * .pi/180
        return Point(sin(a),-cos(a))
    }
    var lateral: Point { Point(-axis.y,axis.x) }
    func point(_ s: Double,_ x: Double = 0) -> Point {
        Self.center + axis*s + lateral*x
    }
    func facesStreet(_ side: Double) -> Bool {
        street || (abs(index)==2 && Double(index)*side>0)
    }
    func halfAngle(_ side: Double) -> Double {
        if facesStreet(side) { return 34.5 * .pi/180 }
        return (index == 0 || (abs(index) == 1 && Double(index)*side < 0) ? 28.5 : 27) * .pi/180
    }
    // Leave the shoulders flanking the check-in hall free of stands.
    func stations(_ side: Double) -> [Double] {
        // Leave the north shoulder clear of the widebody end gate.
        if abs(index)==2 && !facesStreet(side) { return (0..<8).map { 260+Double($0)*52.5 } }
        let count = index == 0 ? 7 : facesStreet(side) ? 6 : 8
        let first = index == 0 ? 258.0 : facesStreet(side) ? 364 : 266
        let pitch = index == 0 ? (length-16-first)/Double(count-1) : 53
        return (0..<count).map { first+Double($0)*pitch }
    }

    func halfWidth(_ s: Double, _ side: Double) -> Double {
        let root = Self.root, shoulder = root*tan(halfAngle(side))
        guard s > root else { return s*shoulder/root }
        let taper = facesStreet(side) ? 215.0:109
        let neck = pow(max(0,1-(s-root)/taper),3)
        let fork = pow(max(0,(s-length+225)/225),2)
        // A 96 m end lounge leaves room for a parked A321neo, a
        // passing narrowbody and the forecourt beyond the outer loop.
        return 36 + (shoulder-36)*neck + 12*fork
    }

    /// A shallow cleft above the front doors separates two curved brows.
    /// Each boarding pier finishes in twin rounded eaves divided by glass.
    func section(_ s: Double, _ t: Double) -> SIMD3<Double> {
        let root = Self.root, r = min(1,s/root)
        let width = halfWidth(s,t)
        let u = street ? 0 : max(0,(s-root)/(length-root))
        let crest = s <= root ? 57-13*r*r : 27+17*pow(1-u,3)+5*pow(u,8)
        let fall = s <= root ? 14*r*r : 10+4*pow(1-u,2)
        let advance: Double
        if street {
            advance = (1-t*t)*(31-51*exp(-90*t*t))*r*r*r
        } else {
            let end = max(0,1-(length-s)/54)
            advance = -end*end*(16*(1-sqrt(max(0,1-t*t)))+12*exp(-22*t*t))
        }
        let p = axis*(s+advance)+lateral*(width*t)
        let trough = min(1,s/65)*exp(-pow(t/0.14,2))
        let h = crest-fall*t*t-3.6*trough
        return SIMD3(p.x,h,p.y)
    }

    var sections: [Double] {
        var values = (0...32).map { Self.root*Double($0)/32 }
        if !street {
            for i in 1...48 { values.append(Self.root+(length-Self.root)*Double(i)/48) }
        }
        return values
    }

    /// A thin glazed spine meets the lattice at the centre. Two half
    /// ellipses on matching edges make a single light well over each seam.
    func coordinates(_ s: Double, _ x: Double) -> Double {
        let r = abs(x)
        let fork = pow(max(0,(s-length+225)/225),2)
        let spine = s < 53 ? max(0.09,1-0.91*s/53) :
            (street ? 0.052 : 0.08+0.168*fork)
        func ellipse(_ middle: Double,_ radius: Double) -> Double {
            sqrt(max(0,1-pow((s-middle)/radius,2)))
        }
        var well = 16*ellipse(97,18.1875)
        if facesStreet(x) { well += 19*ellipse(157.625,24.25) }
        let edge = 1-max(0.018,well/max(1,halfWidth(s,x)))
        let t: Double
        if r <= 0.25 { t = r*4*spine }
        else if r <= 0.75 { t = spine+(r-0.25)*2*(edge-spine) }
        else { t = edge+(r-0.75)*4*(1-edge) }
        return x < 0 ? -t:t
    }
}

extension AirportPlan {
    static var starGateCount: Int {
        (-2...2).reduce(0) { n,i in
            let p = StarPier(index:i)
            return n+p.stations(-1).count+p.stations(1).count+1
        }
    }

    /// Use the same bearings and changing chord as the near-field roof.
    static func traceStar(_ stroke: (Point,Point,Double)->Void) {
        for k in -2...3 {
            let arm = StarPier(index:k)
            let n = Int(ceil(arm.length/34))
            for i in 0..<n {
                let a = arm.length*Double(i)/Double(n)
                let b = arm.length*Double(i+1)/Double(n)
                let left = arm.halfWidth((a+b)/2,-1), right = arm.halfWidth((a+b)/2,1)
                stroke(arm.point(a,(right-left)/2),arm.point(b,(right-left)/2),left+right)
            }
        }
        stroke(Point(0,207),Point(0,405),91)
        stroke(Point(0,405),Point(0,468),134)
        stroke(Point(-242,467),Point(242,467),12)
    }

    static func installStarMeshes(to bytes: inout Data,directory d: inout Directory) {
        guard d.meshes["starRoof"] == nil else { return }
        typealias V = SIMD3<Float>
        var roof = [Float](), walls = [Float]()
        let size = V(1600,60,1180)
        func emit(_ p: V,_ n: V,_ tint: Float,_ buffer: inout [Float]) {
            buffer += [p.x,p.y,p.z,n.x,n.y,n.z,tint]
        }
        func face(_ a: V,_ b: V) {
            let along = b-a
            let n = simd_normalize(V(along.z,0,-along.x))
            let levels: [(Float,Float)] = [(0,3),(0.07,0),(0.38,2),(0.42,0),(0.89,4),(0.93,2),(1,0)]
            for j in 0..<(levels.count-1) {
                let lo = levels[j].0, hi = levels[j+1].0
                let u = V(a.x,a.y*lo,a.z), v = V(a.x,a.y*hi,a.z)
                let w = V(b.x,b.y*hi,b.z), q = V(b.x,b.y*lo,b.z)
                for p in [u,v,w,u,w,q] { emit(p,n,levels[j].1,&walls) }
            }
        }
        for k in -2...3 {
            let arm = StarPier(index:k)
            let stations = arm.sections
            let count = stations.count-1
            let across = arm.street ? 64:32
            let stride = across+1
            var points = [V](), normals = [V]()
            for s in stations {
                for j in 0...across {
                    let x = Double(j)*2/Double(across)-1
                    let t = arm.coordinates(s,x)
                    points.append(V(arm.section(s,t))/size)
                }
            }
            for i in 0...count {
                for j in 0...across {
                    let a = points[i*stride+max(j-1,0)]
                    let b = points[i*stride+min(j+1,across)]
                    let c = points[max(0,i-1)*stride+j]
                    let e = points[min(count,i+1)*stride+j]
                    normals.append(i == 0 ? V(0,1,0):simd_normalize(simd_cross(b-a,e-c)))
                }
            }
            // Raised standing seams and framing are sampled from the
            // same surface, with widths in metres even at the shoulders.
            func rib(_ a: Int,_ b: Int,_ c: Int,_ e: Int,_ width: Float,_ color: Float) {
                let up = V(0,0.006,0)
                func offset(_ p: V,_ q: V) -> V {
                    let span = max(0.01,simd_length((q-p)*size))
                    return p+(q-p)*min(0.38,width/span)+up
                }
                let p = points[a]+up, q = points[b]+up
                let r = offset(points[b],points[c]), v = offset(points[a],points[e])
                for (point,index) in [(p,a),(q,b),(r,b),(p,a),(r,b),(v,a)] {
                    emit(point,normals[index],color,&roof)
                }
            }
            for i in 0..<count {
                let s = stations[i]
                for j in 0..<across {
                    let a = i*stride+j, b = a+1, c = b+stride, e = a+stride
                    let side = j < across/2 ? -1.0 : 1
                    let bay = j*8/across
                    let well = (bay==0 || bay==7) &&
                        ((13..<19).contains(i) || (arm.facesStreet(side) && (22..<30).contains(i)))
                    let spine = (3...4).contains(bay)
                    let glass = i<4 || spine || well
                    let slot: Float
                    if glass { slot = well ? 3 : 10 }
                    else { slot = j==0 || j==across-1 ? 19 : 0 }
                    if i>0 {
                        if glass && (i%2==0 || i<9) { rib(a,b,c,e,0.58,2) }
                        let edge = j*8==across*3 || j*8==across*5
                        if edge || (well && j%(across/8)==0) {
                            rib(e,a,b,c,0.95,2)
                        } else if glass {
                            if j%2==0 { rib(e,a,b,c,0.44,well ? 10:2) }
                        } else if j%2==0 {
                            rib(e,a,b,c,j%(across/8)==0 ? 0.75:0.3,19)
                        }
                    }
                    if i > 0 {
                        for index in [a,b,c] { emit(points[index],normals[index],slot,&roof) }
                    }
                    for index in [a,c,e] { emit(points[index],normals[index],slot,&roof) }
                    if i == count-1 { face(points[e],points[c]) }
                }
                if s >= StarPier.root {
                    face(points[i*stride],points[(i+1)*stride])
                    face(points[(i+1)*stride+across],points[i*stride+across])
                }
            }
        }
        d.meshes["starRoof"] = .init(offset:bytes.store(roof),count:roof.count/7)
        d.meshes["starWalls"] = .init(offset:bytes.store(walls),count:walls.count/7)
        // The transfer pavilion has an hourglass footprint. Share each
        // transverse section between the glass roof, eaves and curtain wall.
        let extent = V(160,32,270)
        var transfer = [Float]()
        func panel(_ a:V,_ b:V,_ c:V,_ e:V,_ tint:Float) {
            let n = simd_normalize(simd_cross((b-a)/extent,(e-a)/extent))
            for p in [a,b,c,a,c,e] { emit(p/extent,n,tint,&transfer) }
        }
        func crossSection(_ i:Int) -> [V] {
            let t = Float(i)/48, z = (t-0.5)*264
            let width = 36+41*t*t*t+32*pow(1-t,6)
            let skylight = 5+13*sin(.pi*t)
            let h = 22+4*sin(.pi*t)
            let wing = [V(0,h+2,z),V(skylight,h+1,z),V(skylight+1,h+1.6,z),
                        V((skylight+width)/2,h+4,z),V(width,h+2,z),V(width,h+1,z),
                        V(width-3,h,z),V(width-3,13,z),V(width-3,12,z),V(width-3,0,z)]
            return wing.dropFirst().reversed().map { V(-$0.x,$0.y,z) } + wing
        }
        for i in 0..<48 {
            let a = crossSection(i), b = crossSection(i+1)
            for j in 0..<(a.count-1) {
                let k = min(j,a.count-j-2)
                let slot:Float
                switch k {
                case 0,2: slot = 3
                case 4,7: slot = 2
                case 5,6: slot = 0
                case 8: slot = i%4==0 ? 10:17
                default: slot = 19
                }
                panel(a[j],b[j],b[j+1],a[j+1],slot)
                guard k>=5 else { continue }
                if i==0 {
                    panel(a[j],a[j+1],V(a[j+1].x,0,a[j+1].z),V(a[j].x,0,a[j].z),3)
                } else if i==47 {
                    panel(b[j+1],b[j],V(b[j].x,0,b[j].z),V(b[j+1].x,0,b[j+1].z),3)
                }
            }
        }
        d.meshes["starTransfer"] = .init(offset:bytes.store(transfer),count:transfer.count/7)
    }
}

extension Airfield {
    func starTerminal() {
        let core = StarPier.center
        part("starWalls",core,0.22,1600,60,1180,0x396379,0,2)
        part("starRoof",core,0.22,1600,60,1180,0xdba878)
        starEntrance()
        for index in -2...2 {
            let arm = StarPier(index:index)
            let radius = StarPier.lane
            let tip = arm.point(arm.length)
            for side in [-1.0,1] {
                let normal = arm.lateral*side
                for (j,s) in arm.stations(side).enumerated() {
                    let half = arm.halfWidth(s,side)
                    let wall = arm.point(s,side*half)
                    let wide = index != 0 && (j+Int(plan.seed%3))%3 == 0
                    // The flared end lounges project into the stand.
                    // Reserve the width of a passing aircraft and 4 m
                    // before deciding whether a wide-body can park here.
                    let clear = radius-half-16-19.4*1.12-5
                    let scale = min(wide ? 1.32:1.03,clear/(18.85+19.4))
                    gate(wall,normal,scale,radius-half)
                }
                let start = arm.facesStreet(side) ? 343 : radius/tan(arm.halfAngle(side))
                let end = index == 0 ? arm.length-16:arm.length
                starLane([arm.point(start,side*radius),arm.point(end,side*radius)])
            }
            let door = tip-arm.axis*12
            if index == 0 {
                gate(door,arm.axis,1.03,650+door.y)
                for side in [-1.0,1] {
                    // A straight throat also serves the side whose fillet
                    // would meet the collector against its direction.
                    let a = arm.point(arm.length-16,side*radius)
                    let b = Point(side*radius,-650)
                    starLane([a,b])
                    starLane(arc(a,b,Point(side*58,-650)))
                }
            } else {
                let curve = (0...24).map { i -> Point in
                    let a = Double(i)*Double.pi/24
                    return tip+(arm.axis*sin(a)-arm.lateral*cos(a))*radius
                }
                let sign = index < 0 ? -1.0:1
                if abs(index)==1 {
                    gate(door,arm.axis,1.32,radius+12)
                    let bend = Point(sign*970,tip.y)
                    starLane(curve)
                    let outlet = tip+Point(sign*radius,0)
                    starLane([tip-Point(0,radius),Point(tip.x,-650)])
                    starLane([outlet,bend])
                    // A second path beside the tip avoids the gate loop.
                    let x = sign<0 ? -810.0:820
                    pavement([Point(x,-650),Point(x,tip.y)])
                } else {
                    // The bridge meets the forward lobe of the rounded
                    // lounge. Angle the nose stop clear of its outer wall.
                    let wall = Point(sign*622,233)
                    let angle = -Double.pi/60
                    let outward = Point(sign*cos(angle),-sin(angle))
                    let tangent = Point(sign*sin(angle),cos(angle))
                    let depth = 170.0
                    gate(wall,outward,1.32,depth,heavy:true)
                    let front = wall+outward*depth
                    let north = front-tangent*82
                    // A 777-9 releases 49 m past the gate entry. Keep the
                    // crossover another full ground separation beyond it.
                    let south = front+tangent*146
                    let shift = outward*100
                    let first = index > 0 ? 2:6
                    let last = index > 0 ? 18:22
                    starLane(Array(curve[...first])+[index>0 ? north:south])
                    starLane([index>0 ? south:north]+curve[last...])
                    starLane([south,north],oneWay:true)
                    starLane([north+shift,south+shift],oneWay:true)
                    starLane([north,north+shift])
                    starLane([south,south+shift])
                    let outlet = north+shift
                    starLane([outlet,Point(sign*970,140)])
                }
            }
        }
    }

    private func starLane(_ path:[Point],oneWay:Bool = false) {
        for (a,b) in zip(path,path.dropFirst()) {
            let u = simd_normalize(b-a)
            line(a-u*1.5,b+u*1.5,30,0x868984,0.225)
            line(a,b,1.57,yellow,0.39,oneWay:oneWay)
        }
    }
}

extension Airfield {
    /// The street is on the *far* side of the check-in spine. Even at
    /// the shoulders the full-width kerb stays beyond the apron at Z 444.
    func starDrive(inset: Double) -> [Point] {
        func half(_ sign: Double) -> [Point] {
            func p(_ x:Double,_ z:Double) -> Point { Point(sign*x,z) }
            var path = arc(p(0,503+inset),p(140,503+inset),p(225,497+inset))
            path += arc(p(225,497+inset),p(344-inset,488+inset),p(344-inset,547),16).dropFirst()
            path += arc(p(344-inset,547),p(344-inset,598-inset),p(267,598-inset)).dropFirst()
            return path
        }
        let right = half(1)
        return right + half(-1).reversed().dropLast() + [right[0]]
    }

    /// Follow both shoulders of the planted forecourt back to the two
    /// glass walls. These same stations define the verge and the fence.
    func starBoundary(_ fence:(Point,Point)->Void) -> Double {
        let stations = [Point(116,218),Point(149,310),Point(202,380),Point(285,431),Point(359,452)]
        for (a,b) in zip(stations,stations.dropFirst()) {
            model.forecourtPanel(a,b,0x788e52)
            for side in [-1.0,1] {
                let u = Point(side*a.x,a.y), v = Point(side*b.x,b.y)
                let angle = atan2(v.y-u.y,v.x-u.x)
                fence(u,v)
                box((u+v)/2,0.18,simd_distance(u,v)+1,1.1,1.2,0xa9aeaa,angle)
                box((u+v)/2,2.2,simd_distance(u,v)+1,0.32,0.45,0x50595c,angle)
                line(u-Point(side*11,0),v-Point(side*11,0),4,0x506642,0.32)
            }
        }
        return stations.last!.x
    }

    private func starEntrance() {
        let stone = 0xbfb9ac, copper = 0xdda974
        // A continuous glazed stem penetrates the lobes and opens out
        // again at the public entrance. No cars pass under this roof.
        part("starTransfer",Point(0,336),0.24,160,32,270,copper)
        pad(Point(0,467),570,47,stone,0.28,0,52)
        let road = starDrive(inset:0)
        for (a,b) in zip(road,road.dropFirst()) {
            let u = simd_normalize(b-a)
            line(a-u*2,b+u*2,26,stone,0.30)
            line(a-u*2,b+u*2,20,asphalt,0.34)
            line(a,b,0.55,white,0.37,1)
        }
        for i in -4...4 {
            let x = Double(i)*16
            box(Point(x,467),0.30,13,8.5,4,0x3a626e,0,2)
            box(Point(x,475),8.8,15.9,1.2,24,copper)
            box(Point(x,478),10.0,12,0.35,11,0x537682)
            box(Point(x+7,484),0.28,0.9,8.6,0.9,metal)
        }
        pad(Point(0,547),527,70,stone,0.26,0,52)
        pad(Point(0,547),518,58,0x737b7b,0.28)
        pad(Point(0,546),511,16,stone,0.29)
        pad(Point(0,546),141,13,0x7c9552,0.31)
        for j in -4...4 {
            part("fanpalm",Point(Double(j)*15,546),0.32,9,12,9,0x456b36,0,9)
        }
        for side in [-1.0,1] {
            // Arcades connect the hotel and station bridges at ±242 m.
            let a = Point(side*54,459), b = Point(side*242,470)
            let yaw = atan2(b.y-a.y,b.x-a.x)
            let run = simd_distance(a,b)+9
            box((a+b)/2,10.2,run,0.8,11,metal,yaw)
            box((a+b)/2,11,run,3.6,10.5,glass,yaw,2)
            box((a+b)/2,14.6,run,0.6,11,white,yaw)
            for j in 1...5 {
                let q = a+(b-a)*(Double(j)/6)
                box(q,0.28,2,10,5,metal,yaw)
                box(q,15.2,25,0.32,6,0x618094,yaw)
            }
            // Radiating paths lie inside the perimeter. The courts get
            // wider towards the entrance and leave the piers unobstructed.
            for i in 0..<7 {
                let start = Point(side*(57+Double(i)*10),266+Double(i)*6)
                let end = Point(side*(84+Double(i)*25),444)
                let along = simd_normalize(end-start)
                let cross = Point(-along.y,along.x)*side
                line(start,end,8.5,i%2==0 ? 0x556f46 : 0x94a45f,0.30)
                line(start+cross*5,end+cross*8,2.8,stone,0.33)
                for j in 0..<11 {
                    let p = start+(end-start)*(Double(j)+0.5)/11
                    part("crown",p,0.32,9,8+Double((i+j)%4),9,0x486e40,0,9)
                }
            }
            for i in 0...3 {
                let x = side*(96+Double(i)*39)
                let p = Point(x,546)
                box(p,0.30,5,4.6,5,glass)
                part("barrel",p,4.9,39,2.8,15,white)
                for j in [-1.0,1] {
                    line(p+Point(-17,j*9),p+Point(-12,j*28),0.68,white,0.32)
                    if (i==0) != (j>0) {
                        part("coach",p+Point(0,j*20),0.31,2.6,3.1,11.6,liveries[i],j * .pi/2)
                    }
                }
            }
            for i in -3...3 {
                pad(Point(side*59+Double(i)*1.9,511),1.05,39,white,0.39,0,6,1)
            }
        }
    }
}
