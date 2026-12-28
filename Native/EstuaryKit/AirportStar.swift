import Foundation
import simd

/// The roof, gate walls and adjacent taxilanes all use the same five
/// bearings. The sixth arm opens out towards the check-in kerb.
private struct StarPier {
    let index: Int
    static let center = Point(0,-45)
    static let halfWidth = 34.0
    static let lane = 126.0
    static let root = 184.0

    var street: Bool { index == 3 }
    var length: Double { street ? 511 : index == 0 ? 510 : 758 }
    var axis: Point {
        let a = street ? Double.pi : Double(index)*0.3*Double.pi
        return Point(sin(a),-cos(a))
    }
    var lateral: Point { Point(-axis.y,axis.x) }
    var count: Int { index == 0 ? 5:8 }
    func station(_ i: Int) -> Double { index == 0 ? 278+Double(i)*53:304+Double(i)*60 }
    func point(_ s: Double,_ x: Double = 0) -> Point {
        Self.center + axis*s + lateral*x
    }
    func rootWidth(_ sign: Double) -> Double {
        let broad = street || (abs(index)==2 && Double(index)*sign>0)
        return Self.root*tan((broad ? 0.2:0.15)*Double.pi)
    }

    /// Perpendicular section of a radial sector. Sector edges share the
    /// bisector from the oculus to the shoulder, including the wider angles
    /// on either side of the public forecourt.
    func section(_ s: Double, _ t: Double) -> SIMD3<Double> {
        let root = Self.root
        let shoulder = rootWidth(t)
        let width, crest, fall: Double
        if s <= root {
            let r = s/root
            width = r*shoulder
            crest = 57 - 13*r*r
            fall = 14*r*r
        } else if street {
            let u = (s-root)/(length-root)
            // The low point of the neckline leaves two sheltered courts.
            // The last two rows run parallel to the arrivals facade.
            let neck = 92 + (shoulder-92)*pow(max(0,1-(s-root)/62),3)
            let f = min(1,max(0,(s-215)/184))
            width = neck + (590-neck)*f*f*(3-2*f)
            crest = 44 - 6*u + 8*pow(sin(2*Double.pi*u),2)
            fall = 14 - 7*u
        } else {
            let f = max(0,1-(s-root)/92)
            width = Self.halfWidth+(shoulder-Self.halfWidth)*pow(f,2.7)
            let u = (s-root)/(length-root)
            crest = 27 + 17*pow(1-u,3) + 5*pow(u,8)
            fall = 10 + 4*pow(1-u,2)
        }
        // A shallow curved end closes the wall in front of the end stand.
        // Keep the outer edge advancing through the rounded tip. A
        // linear 18 m setback over 18 m would collapse the last wall bays.
        let rounding = max(0,1-(length-s)/48)
        let retreat = street ? 0:18*rounding*rounding*(1-sqrt(max(0,1-t*t)))
        let p = axis*(s-retreat)+lateral*(width*t)
        let h = crest-fall*t*t
        return SIMD3(p.x,h,p.y)
    }

    var stations: [Double] {
        var values = (0...20).map { Self.root*Double($0)/20 }
        let n = street ? 42:48
        for i in 1...n {
            values.append(Self.root+(length-Self.root)*Double(i)/Double(n))
        }
        return values
    }
}

extension AirportPlan {
    static var starGateCount: Int {
        (-2...2).reduce(0) { $0 + 2*StarPier(index:$1).count + 1 }
    }

    /// A single contiguous copper surface, with separate glass fasciae.
    /// The columns of the sample grid contract at the shoulder and expand
    /// towards the street, so the skylights follow the changing roof span.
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
            let stations = arm.stations
            let count = stations.count-1
            let across = arm.street ? 96:32
            let stride = across+1
            var points = [V](), normals = [V]()
            // Move the grid with the edges of each lens. The glazed bays
            // narrow to a point without changing material mid-panel.
            let eye = stations[8]
            let split = stations.first { $0 >= 258 }!
            let end = stations[count-3]
            func lens(_ s: Double,_ start: Double,_ stop: Double,_ width: Double) -> Double {
                let u = min(1,max(0,(s-start)/(stop-start)))
                return 0.016 + width*pow(sin(u * .pi),0.72)
            }
            func scaled(_ x: Double,_ aperture: Double,_ edge: Double) -> Double {
                let r = abs(x)
                let v = r <= edge ? aperture*r/edge:aperture+(1-aperture)*(r-edge)/(1-edge)
                return x < 0 ? -v:v
            }
            for s in stations {
                for j in 0...across {
                    let x = (Double(j)*2/Double(across))-1
                    let t: Double
                    if arm.street && s >= split {
                        let bay = min(7,j/12)
                        let u = Double(j-12*bay)/6-1
                        let window = lens(s,stations[34],end,0.41)
                        let v = scaled(u,window,1.0/3)
                        let flared = (Double(bay)+(1+v)*0.5)/4-1
                        let progress = min(1,(s-split)/26)
                        t = scaled(x,0.016,0.25)*(1-progress)+flared*progress
                    } else {
                        let w: Double
                        if s < eye {
                            w = s < stations[6] ? 0.25:0.11
                        } else if s <= split {
                            w = lens(s,eye,split,0.305)
                        } else {
                            w = lens(s,split,end,0.178)
                        }
                        t = scaled(x,w,0.25)
                    }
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
                let foyer = arm.street && i>=34
                for j in 0..<across {
                    let a = i*stride+j, b = a+1, c = b+stride, e = a+stride
                    let inset = foyer ? j%12:((j*8)/across)
                    let light = foyer ? (4...7).contains(inset):(3...4).contains(inset)
                    let glass = i<6 || (light && i>=8 && s<end && (!arm.street || s<split || foyer))
                    let slot: Float
                    if glass {
                        slot = 3
                    } else if i==6 || i==7 {
                        slot = i==6 ? 2:4
                    } else {
                        slot = j==0 || j==across-1 ? 19:0
                    }
                    if i>0 {
                        if glass && i%2==0 {
                            rib(a,b,c,e,0.58,10)
                        }
                        let edge = foyer ? j%12==4 || j%12==8 : (j*8==across*3 || j*8==across*5)
                        if i<6 {
                            if j%(across/4)==0 { rib(e,a,b,c,0.95,2) }
                        } else if edge {
                            rib(e,a,b,c,1.05,2)
                        } else if glass {
                            if j%2==0 { rib(e,a,b,c,0.38,10) }
                        } else if j%2==0 || foyer {
                            let major = j%(foyer ? 12:across/8)==0
                            rib(e,a,b,c,major ? 0.85:0.31,major ? 19:15)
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
    }
}

extension Airfield {
    func starTerminal() {
        let core = StarPier.center
        part("starWalls",core,0.22,1600,60,1180,0x396379,0,2)
        part("starRoof",core,0.22,1600,60,1180,0xdba675)
        pad(Point(0,475),1180,20,0xa99f92,0.24)
        for j in -9...9 {
            let x = Double(j)*60
            box(Point(x,467),0.22,32,7,4,0x457889,0,2)
            box(Point(x,475),7.15,59,1.1,19,0xc48e5b)
            for sign in [-1.0,1] {
                box(Point(x+sign*20,481),0.3,1.3,7,1.3,metal)
            }
        }
        for index in -2...2 {
            let arm = StarPier(index:index)
            let radius = StarPier.lane
            let tip = arm.point(arm.length)
            for side in [-1.0,1] {
                let normal = arm.lateral*side
                for j in 0..<arm.count {
                    let wall = arm.point(arm.station(j),side*StarPier.halfWidth)
                    let wide = index != 0 && (j+Int(plan.seed%3))%3 == 0
                    gate(wall,normal,wide ? 1.41:1.03,radius-StarPier.halfWidth)
                }
                // Each pair of neighbouring leads meets on the bisector.
                let start = radius/tan(0.15*Double.pi)
                let end = index == 0 ? arm.length-16:arm.length
                starLane([arm.point(start,side*radius),arm.point(end,side*radius)])
            }
            if index == 0 {
                gate(tip,arm.axis,1.03,650+tip.y)
                for side in [-1.0,1] {
                    starLane(arc(arm.point(arm.length-16,side*radius),
                                 Point(side*radius,-650),Point(side*58,-650)))
                }
            } else {
                gate(tip,arm.axis,1.32,radius)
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
