import Foundation
import simd

/// Sections are measured from the centre of the lantern. Adjacent panels
/// meet on a common bisector. The sixth panel stops at the public doors.
private struct StarPier {
    let index: Int
    static let center = Point(0,25)
    static let root = 194.0
    static let lane = 130.0
    var street: Bool { index == 3 }
    var length: Double { street ? Self.root : index == 0 ? 580 : 660 }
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
        let count = index == 0 ? 7 : facesStreet(side) ? 6 : 8
        let first = index == 0 ? 246.0 : facesStreet(side) ? 364 : 266
        return (0..<count).map { first+Double($0)*53 }
    }

    func halfWidth(_ s: Double, _ side: Double) -> Double {
        let root = Self.root, shoulder = root*tan(halfAngle(side))
        guard s > root else { return s*shoulder/root }
        let taper = facesStreet(side) ? 215.0:109
        let neck = pow(max(0,1-(s-root)/taper),3)
        let fork = pow(max(0,(s-length+225)/225),2)
        return 36 + (shoulder-36)*neck + 26*fork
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
        stroke(Point(0,255),Point(0,471),94)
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
        let extent = V(160,32,220)
        var transfer = [Float]()
        func panel(_ a:V,_ b:V,_ c:V,_ e:V,_ tint:Float) {
            let n = simd_normalize(simd_cross((b-a)/extent,(e-a)/extent))
            for p in [a,b,c,a,c,e] { emit(p/extent,n,tint,&transfer) }
        }
        func crossSection(_ i:Int) -> [V] {
            let t = Float(i)/48, z = (t-0.5)*210
            let width = 38+35*t*t+19*pow(1-t,7)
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
                    gate(wall,normal,wide ? 1.32:1.03,radius-half)
                }
                let start = arm.facesStreet(side) ? 343 : radius/tan(arm.halfAngle(side))
                let end = index == 0 ? arm.length-16:arm.length
                starLane([arm.point(start,side*radius),arm.point(end,side*radius)])
            }
            let door = tip-arm.axis*12
            if index == 0 {
                gate(door,arm.axis,1.03,650+door.y)
                for side in [-1.0,1] {
                    starLane(arc(arm.point(arm.length-16,side*radius),
                                 Point(side*radius,-650),Point(side*58,-650)))
                }
            } else {
                gate(door,arm.axis,1.32,radius+12)
                let curve = (0...24).map { i -> Point in
                    let a = Double(i)*Double.pi/24
                    return tip+(arm.axis*sin(a)-arm.lateral*cos(a))*radius
                }
                starLane(curve)
                let sign = index < 0 ? -1.0:1
                if abs(index)==1 {
                    starLane([tip-Point(0,radius),Point(tip.x,-650)])
                }
                starLane([tip+Point(sign*radius,0),Point(sign*970,tip.y)])
            }
        }
    }

    private func starLane(_ path:[Point]) {
        for (a,b) in zip(path,path.dropFirst()) {
            let u = simd_normalize(b-a)
            line(a-u*1.5,b+u*1.5,30,0x868984,0.225)
            line(a,b,1.57,yellow,0.39)
        }
    }
}

extension Airfield {
    /// Sweep the kerb past both lobes of the terminal before turning
    /// out around the transport centre. The inner lane carries traffic.
    func starDrive(inset: Double) -> [Point] {
        func half(_ sign: Double) -> [Point] {
            func p(_ x:Double,_ z:Double) -> Point { Point(sign*x,z) }
            var path = arc(p(0,279+inset),p(52,279+inset),p(125,254+inset))
            path += arc(p(125,254+inset),p(194-inset,230+inset),p(220-inset,305)).dropFirst()
            path += arc(p(220-inset,305),p(286-inset,493),p(286-inset,532),18).dropFirst()
            path += arc(p(286-inset,532),p(286-inset,598-inset),p(218,598-inset)).dropFirst()
            return path
        }
        let right = half(1)
        return right + half(-1).reversed().dropLast() + [right[0]]
    }

    private func starEntrance() {
        // A separate, slender transport building has a glass canyon
        // and twin roofs that narrow into a neck facing the terminal.
        let stone = 0xbfb9ac, copper = 0xdda974
        let road = starDrive(inset:0)
        for (a,b) in zip(road,road.dropFirst()) {
            let u = simd_normalize(b-a)
            line(a-u*2,b+u*2,26,stone,0.27)
            line(a-u*2,b+u*2,20,asphalt,0.32)
            line(a,b,0.55,white,0.37,1)
        }
        // One glazed connection passes over the drop-off lanes.
        box(Point(0,258),10,65,0.9,124,metal)
        box(Point(0,258),10.9,64,8,124,glass,0,2)
        box(Point(0,258),18.9,66,0.9,124,copper)
        for i in -4...4 {
            box(Point(0,255+Double(i)*12),19.8,45,0.3,10,0x416276)
        }
        part("starTransfer",Point(0,405),0.24,160,32,220,copper)
        pad(Point(0,484),490,85,stone,0.25,0,52)
        pad(Point(0,546),158,60,stone,0.26,0,52)
        for i in -4...4 {
            box(Point(Double(i)*14,510),0.28,10,8.5,3,0x3a626e,0,2)
            box(Point(Double(i)*14,517),8.78,14,1.2,17,copper)
        }
        pad(Point(0,544),92,14,0x838f72,0.28)
        for j in -3...3 {
            part("fanpalm",Point(Double(j)*13,544),0.28,9,12,9,0x456b36,0,9)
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
                box(q,0.23,2,10,5,metal,yaw)
                box(q,15.2,25,0.32,6,0x618094,yaw)
            }
            // Follow the curve of the glass with individual boarding bays.
            let edge = StarPier(index:3)
            for i in 0..<14 {
                func front(_ j:Int) -> Point {
                    let p = edge.section(StarPier.root,Double(j)*side/14)
                    return StarPier.center+Point(p.x,p.z)
                }
                let p = front(i), q = front(i+1)
                let angle = atan2(q.y-p.y,q.x-p.x)
                let center = (p+q)/2, width = simd_distance(p,q)
                let n = Point(-sin(angle),cos(angle)) * -side
                box(center+n*6,8,width+3,1.2,15,copper,angle)
                box(center+n*11,0.21,0.72,8,0.72,metal,angle)
                box(center,0.2,width*0.72,7.8,2.6,0x36566a,angle,2)
            }
            // Fan the paths and hedges around both sides of the pavilion.
            for i in 0..<5 {
                let start = Point(side*(69+Double(i)*19),301-Double(i)*4)
                let end = Point(side*(83+Double(i)*34),443)
                let along = simd_normalize(end-start)
                let cross = Point(-along.y,along.x)
                line(start,end,17,0x70864e,0.27)
                line(start+cross*8,end+cross*8,3.3,stone,0.31)
                for j in 0..<11 {
                    let p = start+(end-start)*(Double(j)+0.5)/11
                    part("crown",p,0.29,10,9+Double((i+j)%4),10,0x486e40,0,9)
                }
            }
            for i in 0...3 {
                let x = side*(96+Double(i)*39)
                let p = Point(x,546)
                pad(p,39,62,0x737b7b,0.27)
                box(p,0.28,5,4.6,5,glass)
                part("barrel",p,4.88,39,2.8,15,white)
                for j in [-1.0,1] {
                    line(p+Point(-17,j*9),p+Point(-12,j*28),0.68,white,0.32)
                    if (i==0) != (j>0) {
                        part("coach",p+Point(0,j*20),0.31,2.6,3.1,11.6,liveries[i],j * .pi/2)
                    }
                }
            }
            line(Point(side*95,546),Point(side*242,546),12,stone,0.29)
        }
    }
}
