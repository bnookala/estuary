import Foundation
import simd

/// Each curb has an inner garden and garage, a series of curved departure
/// halls and an independent arrangement of boarding piers. Angles start
/// at the airside (−Z) end of the loop and increase towards the east.
private struct TerminalCore {
    struct Hall {
        let key: String
        let start, end, height: Double
        let bays: Int
        init(_ key:String,_ first:Double,_ last:Double,_ height:Double,_ bays:Int) {
            self.key = key
            start = first * .pi / 180
            end = last * .pi / 180
            self.height = height
            self.bays = bays
        }
    }

    struct Pier {
        let a, b: Point
        let width, height: Double
        let left, right: [Double]
        let nose: Bool
        var length: Double { simd_distance(a,b) }
        var gates: Int { left.count + right.count + (nose ? 1 : 0) }

        /// Distances run from the root along the axis. Omit positions on
        /// either face where a transfer gallery or another pier joins it.
        init(_ a:Point,_ b:Point,_ width:Double,_ height:Double,
             _ left:[Double],_ right:[Double]? = nil, nose:Bool = true) {
            self.a = a
            self.b = b
            self.width = width
            self.height = height
            self.left = left
            self.right = right ?? left
            self.nose = nose
        }
    }

    let center, radius: Point
    let halls: [Hall]
    let piers: [Pier]
    var satellites = [Point]()
    var international = false
    var faceted = false

    func at(_ angle:Double,_ offset:Double = 0) -> Point {
        var dir = Point(sin(angle),-cos(angle))
        if faceted {
            // Straight sections around a clipped, eight-sided inner court.
            let a = simd_abs(dir)
            let support = max(max(a.x,a.y),(a.x+a.y)/1.49)
            dir /= support
        }
        return center + (radius+offset)*dir
    }
    func edge(_ hall:Hall,_ side:Int) -> Point {
        at(side == 0 ? hall.start : hall.end,80)
    }

    static let bay = TerminalCore(center:Point(0,148),radius:Point(285,230),
        halls:[Hall("bayWest",-136,-46,32,11),Hall("bayNorth",-44,30,36,10),
               Hall("bayEast",32,137,30,12)],
        piers:[
            Pier(Point(-320,258),Point(-771,410),57,17,[102,166,230,294,358,422]),
            Pier(Point(-273,-52),Point(-608,-367),65,19,[104,174,244,314,384]),
            Pier(Point(0,-138),Point(0,-464),46,15,[112,176],nose:false),
            Pier(Point(-162,-462),Point(162,-462),64,20,[36,98,162,226,288],[35,289],nose:false),
            Pier(Point(252,-76),Point(596,-334),52,17,[113,183,253,323,393]),
            Pier(Point(354,201),Point(774,280),70,20,[104,169,234,299,364])
        ],international:true)

    static let fan = TerminalCore(center:Point(0,32),radius:Point(187,331),
        halls:[Hall("fanWest",-148,-48,31,13),Hall("fanNorth",-45,46,34,8),
               Hall("fanEast",49,144,28,12)],
        piers:[
            Pier(Point(-205,-194),Point(-600,-431),57,20,[114,185,256,327,398]),
            Pier(Point(-249,41),Point(-788,42),69,22,[115,187,259,331,403,475]),
            Pier(Point(-221,238),Point(-634,420),49,16,[109,173,237,301,365]),
            Pier(Point(-191,-443),Point(191,-443),58,19,[31,95,159,223,287,351],[],nose:false)
        ],satellites:[Point(491,-286),Point(585,32),Point(512,350)])

    static let lake = TerminalCore(center:Point(0,206),radius:Point(256,189),
        halls:[Hall("lakeWest",-145,-71,30,8),Hall("lakeNorth",-67,44,28,12),
               Hall("lakeEast",47,139,35,11)],
        piers:[
            Pier(Point(-608,-452),Point(510,-452),62,19,
                 (0..<17).map { 43+Double($0)*64 },nose:false),
            Pier(Point(-609,-175),Point(194,-175),56,22,
                 (0..<12).map { 45+Double($0)*65 },[47,115,183,251],nose:false),
            Pier(Point(-279,160),Point(-753,158),52,16,[163,229,295,361,427],[126,193,260,327,394]),
            Pier(Point(-262,349),Point(-589,501),48,18,[157,222,287]),
            Pier(Point(239,16),Point(583,-130),52,18,[148,218,288,358]),
            Pier(Point(318,194),Point(775,281),57,19,[152,220,288,356,424]),
            Pier(Point(231,370),Point(531,506),48,16,[154,222,290])
        ],faceted:true)

    static let all = [bay,fan,lake]
}

extension AirportPlan.Family {
    fileprivate var core: TerminalCore {
        switch self {
        case .radialCore: return .bay
        case .fanCore: return .fan
        case .midfieldCore: return .lake
        default: preconditionFailure("Expected an elliptical passenger precinct")
        }
    }

    var coreSchedule: (halls:Int,gates:Int) {
        if self == .boulevard { return (7,85) }
        if self == .terraces { return (2,34) }
        let c = core
        let gates = c.piers.reduce(0) { $0+$1.gates }
        return (c.halls.count + (c.international ? 1:0), gates + c.satellites.count*8)
    }
}

extension AirportPlan {
    /// The hall shell follows the curb in plan. A second, independent
    /// sweep lifts the metal roof over each check-in bay. The two light
    /// wells and the clerestory follow that crown all the way to the ends.
    static func installCoreMeshes(to bytes:inout Data,directory d:inout Directory) {
        typealias V = SIMD3<Float>
        for c in TerminalCore.all {
            for hall in c.halls where d.meshes[hall.key] == nil {
                var vertices = [Float]()
                let count = hall.bays*8
                let profile: [(Double,Double,Float)] = [
                    (122,0,3),(122,0.12,0),(122,0.33,2),(122,0.37,0),(122,0.60,10),
                    (129,0.62,2),(129,0.67,2),(109,0.80,13),(101,0.84,2),
                    (84,0.90,2),(75,0.89,13),(64,0.85,2),(48,0.75,2),
                    (24,0.66,2),(24,0.61,10),(38,0.58,0),(38,0.33,2),(38,0.29,0),
                    (38,0.09,3),(38,0,0)
                ]
                func vertex(_ i:Int,_ j:Int) -> V {
                    let t = Double(i)/Double(count)
                    let (offset,h,_) = profile[j]
                    let p = c.at(hall.start+(hall.end-hall.start)*t,offset)-c.center
                    let wave = 0.065*sin(.pi*Double(i%8)/8) + 0.05*sin(.pi*t)
                    let y = h + (j >= 5 && j <= 14 ? wave:0)
                    return V(Float(p.x/900),Float(y),Float(p.y/1000))
                }
                func quad(_ a:V,_ b:V,_ c:V,_ e:V,_ slot:Float) {
                    let n = simd_normalize(simd_cross(b-a,e-a))
                    for v in [a,b,c,a,c,e] { vertices += [v.x,v.y,v.z,n.x,n.y,n.z,slot] }
                }
                for i in 0..<count {
                    for j in 0..<(profile.count-1) {
                        let slot = i%8 == 0 && (6...12).contains(j) ? 2 : profile[j].2
                        quad(vertex(i,j),vertex(i,j+1),vertex(i+1,j+1),vertex(i+1,j),slot)
                    }
                }
                for i in [0,count] {
                    for j in 6...12 {
                        let a = vertex(i,j), b = vertex(i,j+1)
                        let e = V(a.x,0,a.z), f = V(b.x,0,b.z)
                        if i == 0 { quad(a,b,f,e,3) } else { quad(b,a,e,f,3) }
                    }
                }
                d.meshes[hall.key] = .init(offset:bytes.store(vertices),count:vertices.count/7)
            }
        }
    }
}

extension Airfield {
    func coreTerminals() -> [Point] {
        let c = plan.family.core
        pad(Point(0,-2),1910,1244,slab,0.18)
        for i in -23...23 {
            let x = Double(i)*40
            line(Point(x,-624),Point(x,620),0.46,0x828682,0.21,1)
        }
        for i in -15...15 {
            let z = Double(i)*40
            line(Point(-955,z),Point(955,z),0.44,0x828682,0.21,1)
        }
        // The perimeter lane runs up both sides of the apron, with
        // independent exits to the field taxiways.
        for side in [-1.0,1] {
            let x = side*894
            for z in [-420.0,-42,205] { pavement([Point(x,z),Point(side*970,z)]) }
            let turn = arc(Point(x,535),Point(x,601),Point(side*828,601))
            coreLane([Point(x,-650)] + turn + [Point(side*296,601)])
        }
        coreLane([Point(-894,-589),Point(894,-589)])
        for p in c.piers { boardingPier(p) }
        for (i,h) in c.halls.enumerated() {
            part(h.key,c.center,0.2,900,h.height,1000,[0x326e7d,0x377995,0x2b6571][i])
            let a = (h.start+h.end)/2
            let access = c.at(a,41)
            let inside = c.at(a,-103)
            coreBridge(inside,access)
            if abs(sin(a)) > 0.76 {
                coreBridge(inside,Point(inside.x,c.center.y))
            } else {
                coreBridge(inside,Point(0,inside.y))
            }
            for j in 0..<h.bays {
                let angle = h.start + (h.end-h.start)*(Double(j)+0.5)/Double(h.bays)
                let q = c.at(angle,29)
                let yaw = atan2((c.radius.y+29)*sin(angle),(c.radius.x+29)*cos(angle))
                box(q,6.8,26,1.1,18,white,yaw)
                box(q,0.2,1.3,6.7,1.3,metal,yaw)
                box(q,6.2,26,0.6,18,[0xb96539,0x156278,0x4679a2][i],yaw)
                if j%2 == 0 { part("coach",c.at(angle,14),0.26,2.6,3.15,12,white,yaw + .pi/2) }
            }
            if i > 0 { coreBridge(c.edge(c.halls[i-1],1),c.edge(h,0)) }
        }
        if c.international {
            // The great hall straddles the incoming boulevard. The open
            // undercroft lets both carriageways continue into the loop.
            let p = Point(0,470)
            for s in [-1.0,1] {
                let q = p + Point(s*155,0)
                hall(q,218,105,23)
                coreBridge(q,c.edge(c.halls[s<0 ? 0:2],s<0 ? 0:1))
            }
            box(p,8.2,102,16,106,glass,0,40)
            box(p,23.8,544,2.3,113,white)
            for j in -6...6 {
                let q = p + Point(Double(j)*41,0)
                let y = 7 + 7*cos(Double(j)*0.63)
                part("barrel",q,26,41.2,y+5,119,roof)
                box(q,30.5+y,31,0.94,45,glass)
            }
        } else if !c.satellites.isEmpty {
            for (i,p) in c.satellites.enumerated() {
                let a = [0.91,Double.pi/2,2.22][i]
                let origin = c.at(a,99)
                let d = p-origin
                hall((p+origin)/2,simd_length(d),24,13,atan2(d.y,d.x))
                for (width,y,h,tint) in [(135.0,0.25,13.0,glass),(140,6,1,metal),(144,13,2,white),
                                         (118,15,3,metal),(98,18,2,roof),(72,20,2,glass),(42,22,2,white)] {
                    part("drum",p,y,width,h,width,tint)
                }
                let heading = atan2(d.y,d.x)
                var lane = [Point]()
                for index in 0...28 {
                    let angle = heading + Double(index-14)*0.16
                    let v = Point(cos(angle),sin(angle))
                    lane.append(p+v*157)
                    if index%4 == 0 { gate(p+v*67,v,1.08,90) }
                }
                coreLane(lane)
                coreLane([lane[14],Point(894,lane[14].y)])
            }
            hall(Point(0,-411),85,86,17)
        } else {
            // A double-sided midfield bar is reached below the apron.
            // The transfer pavilions mark both ends of the tunnel.
            for z in [-452.0,-175] { hall(Point(-158,z),111,54,24) }
            hall(Point(-34,-120),265,86,19)
        }
        return coreCirculation(c)
    }

    private func coreLane(_ points:[Point]) {
        for (p,q) in zip(points,points.dropFirst()) { line(p,q,1.54,yellow,0.35) }
    }

    private func boardingPier(_ pier:TerminalCore.Pier) {
        let v = (pier.b-pier.a)/pier.length
        let n = Point(-v.y,v.x)
        let angle = atan2(v.y,v.x)
        let h = pier.height
        let p = (pier.a+pier.b)/2
        hall(p,pier.length,pier.width,h,angle)
        for side in [-1.0,1] {
            let gates = side < 0 ? pier.left:pier.right
            if gates.isEmpty { continue }
            let normal = side*n
            let offset = normal*(pier.width/2)
            let start = pier.a+offset
            let end = pier.b+offset
            let lane = normal*91
            coreLane([start+lane+v*(gates[0]-24),end+lane])
            for (i,s) in gates.enumerated() {
                let q = start+v*s
                let scale = pier.width >= 62 && i%2 == 0 ? 1.23:1.04
                gate(q,normal,scale,91)
                box(q-normal*2,h+1,19,1.2,9,0xb6c8c8,angle)
                box(q-normal*2,h+2.2,15,0.4,6,0x446c78,angle)
            }
            if pier.nose {
                let tip = pier.b+v*96
                coreLane(arc(end+lane,end+lane+v*96,tip))
            }
        }
        if pier.nose {
            gate(pier.b,v,1.06,96)
            let end = pier.b+v*96
            if abs(end.y)<516 { coreLane([end,Point(end.x<0 ? -894:894,end.y)]) }
            else { coreLane([end,Point(end.x,end.y<0 ? -589:601)]) }
        }
    }

    private func coreBridge(_ a:Point,_ b:Point) {
        let p = (a+b)/2, v = b-a
        let angle = atan2(v.y,v.x), length = simd_length(v)
        box(p,11.2,length,0.8,11,metal,angle)
        box(p,12,length,4,10,glass,angle,2)
        box(p,16,length,0.58,11.4,white,angle)
        let count = Int(length/14)
        for j in 0..<count {
            let q = a + v*((Double(j)+0.5)/Double(count))
            box(q,16.58,10,0.24,5,glass,angle,0,1)
        }
    }

    private func coreCirculation(_ c:TerminalCore) -> [Point] {
        let bay = c.international, fan = !c.satellites.isEmpty
        let x = c.radius.x, z = c.radius.y
        part("drum",c.center,0.21,x*2,0.04,z*2,0x83965e)
        if c.faceted { pad(c.center,x*1.68,z*1.30,0x83965e,0.252,0,4) }
        if fan {
            for end in [-1.0,1] {
                let garden = c.center+Point(0,end*232)
                part("drum",garden,0.26,99,0.38,62,0xc4b498)
                part("drum",garden,0.64,90,0.29,54,0x4399a4)
                for j in 0..<15 {
                    let angle = Double(j)*2*Double.pi/15
                    let pos = garden+Point(60*sin(angle),41*cos(angle))
                    part("elm",pos,0.26,11,14,11,0x507446,0,9)
                }
            }
        }
        let path = (0..<96).map { c.at(Double($0)*Double.pi/48) } + [c.at(0)]
        for (i,pair) in zip(path,path.dropFirst()).enumerated() {
            let (p,q) = pair
            let v = simd_normalize(q-p)
            let n = Point(v.y,-v.x)
            line(p-v*2,q+v*2,41,0xc3bfb3,0.251)
            line(p-v,q+v,32,asphalt,0.26)
            line(p,q,0.52,white,0.31,1)
            for sign in [-1.0,1] {
                line(p+n*sign*8,(p+q)/2+n*sign*8,0.5,white,0.31,1)
            }
            if i%2 == 0 {
                let pos = p-n*31
                part("elm",pos,0.25,11,13,11,0x4a733e,0,9)
            }
        }
        let south = c.center.y+z
        for side in [-1.0,1] {
            let path = arc(Point(12*side,south+110),Point(12*side,south),c.at(.pi-0.24*side))
            for (a,b) in zip([Point(12*side,770)]+path,path) {
                let v = simd_normalize(b-a)
                line(a-v,b+v,18,asphalt,0.26)
                line(a,b,0.45,white,0.31,1)
            }
        }
        coreBridge(Point(0,south-96),Point(0,720))
        for i in 0..<Int((720-south)/53) {
            let pos = Point(0,685-Double(i)*53)
            if bay && abs(pos.y-470)<55 { continue }
            box(pos,0.25,3.6,10.95,3.8,metal)
        }
        for i in [-1.0,1] {
            for j in [-1.0,1] {
                let w = fan ? 86.0 : bay ? 154 : 138
                let d = fan ? 167.0 : bay ? 113 : 84
                let p = c.center+Point(i*(w/2+23),j*(d/2+22))
                parkingDeck(p,w,d)
                let exit = c.at(atan2(i*w/x,-j*d/z))
                line(p,exit,12,asphalt,0.266)
            }
        }
        if bay {
            // A raised shuttle ring spans the peripheral garage entries.
            // Platforms sit directly above the walking galleries.
            for i in 0..<64 {
                let a = c.at(Double(i)*Double.pi/32,-47)
                let b = c.at(Double(i+1)*Double.pi/32,-47)
                let u = simd_normalize(b-a), angle = atan2(u.y,u.x)
                let p = (a+b)/2
                let length = simd_length(b-a)
                box(p,18.8,length+0.8,1.3,8,metal,angle)
                for offset in [-2.4,2.4] {
                    let q = p+Point(-u.y,u.x)*offset
                    box(q,20.1,length+0.45,0.33,1.7,0x596666,angle)
                }
                if i%2 == 0 { box(a,0.25,2.6,18.55,2.6,metal) }
                if i%16 == 0 {
                    box(a,16.4,43,3,16,metal,angle)
                    box(a,19.4,43,5,15,glass,angle,2)
                    part("barrel",a,24.4,46,5.3,18,white,angle)
                } else if [4,5,37,38].contains(i) {
                    part("railcar",p,20.5,2.8,3.5,length-0.5,0x226e85,angle + .pi/2)
                }
            }
        }
        let a = c.center-Point(x-93,0), b = c.center+Point(x-93,0)
        coreBridge(a,b)
        coreBridge(c.center-Point(0,z-84),c.center+Point(0,z-84))
        if bay {
            for (w,y,h,tint) in [(98.0,0.25,18.0,glass),(104,18,2,white),(85,20,2,glass),(61,22,1,metal)] {
                part("drum",c.center,y,w,h,w,tint)
            }
        } else {
            let p = c.center
            if c.faceted {
                // Two additional covered bays and planted terraces around
                // the hotel give the central garage a stepped silhouette.
                for s in [-1.0,1] {
                    let t = p + Point(0,s*72)
                    box(t,0.24,49,14,76,0x535d5c)
                    box(t,14.2,50,1,77,metal)
                    pad(t,45,71,0x72935a,15.26,0,4)
                    for k in -2...2 {
                        part("elm",t+Point(14*s,Double(k)*13),15.3,9,10,9,0x507341,0,9)
                    }
                }
            }
            box(p,0.24,144,19,33,glass,0,40)
            for i in [-1.0,1] {
                let q = p + Point(31*i,0)
                box(q,19,63,23,22,glass,i*0.23,40)
                for j in 0...6 { box(q,19+Double(j)*3.8,65,0.75,24,white,i*0.23) }
            }
        }
        return path
    }

    private func parkingDeck(_ p:Point,_ width:Double,_ depth:Double) {
        box(p,0.25,width,13.8,depth,0x4b5454)
        for i in 0...4 {
            box(p,0.25+Double(i)*3.45,width+2,0.74,depth+2,metal)
        }
        pad(p,width-2,depth-2,0x737877,14.81)
        for j in 0..<Int(depth/16) {
            let z = 9-depth/2+Double(j)*16
            for k in 0..<Int((width-12)/3) {
                let q = p+Point(6-width/2+Double(k)*3,z)
                if bits(5) != 0 { part("saloon",q,14.84,1.95,1.5,4.6,bits(2)==1 ? white:liveries[bits(7)],0,0,1) }
            }
        }
        for side in [-1.0,1] {
            let q = p+Point(side*(width/2-11),0)
            box(q,14.82,12,4,14,glass)
            box(q,18.82,13,1,15,white)
        }
    }
}

extension AirportPlan.Family {
    /// At 32 m per pixel the atlas needs the major silhouettes only.
    /// Reuse surveyed pier axes and curb arcs without creating parked
    /// aircraft, vehicles or any fine-detail meshes in the city worker.
    func traceTerminalRoofs(_ stroke:(Point,Point,Double)->Void) {
        switch self {
        case .radialCore,.fanCore,.midfieldCore:
            let c = core
            for p in c.piers { stroke(p.a,p.b,p.width) }
            for h in c.halls {
                var a = c.at(h.start,80)
                for i in 1...h.bays {
                    let b = c.at(h.start+(h.end-h.start)*Double(i)/Double(h.bays),80)
                    stroke(a,b,90)
                    a = b
                }
            }
            for (i,p) in c.satellites.enumerated() {
                stroke(c.at([0.91,Double.pi/2,2.22][i],99),p,32)
                stroke(p-Point(61,0),p+Point(61,0),122)
            }
            if c.international { stroke(Point(-270,470),Point(270,470),113) }
        case .boulevard:
            stroke(Point(-425,-267),Point(425,-267),90)
            for side in [-1.0,1] {
                for j in 0..<3 {
                    let z = (side<0 ? -14.0:-58)+240*Double(j)
                    stroke(Point(250*side,z-88),Point(250*side,z+88),90)
                    stroke(Point(250*side,z),Point(662*side,z),56)
                }
            }
        case .terraces:
            for x in [-490.0,490] { stroke(Point(x,-470),Point(x,520),62) }
            for z in [-218.0,237] { stroke(Point(-490,z),Point(490,z),105) }
        case .starfish:
            let c = Point(0,-45)
            stroke(c,Point(0,390),205)
            for j in -2...2 {
                let a = Double(j)*0.3*Double.pi
                stroke(c,c+Point(sin(a),-cos(a))*(j==0 ? 510:758),85)
            }
        case .delta,.orchard:
            let p = Point(0,self == .delta ? 27:-128)
            stroke(Point(0,390),p,68)
            if self == .delta { stroke(Point(-580,-478),Point(580,-478),62) }
            for s in [-1.0,1] {
                stroke(p,self == .delta ? Point(s*378,-210):Point(s*471,-465),58)
                if self == .orchard {
                    stroke(Point(s*266,344),Point(s*396,112),54)
                    stroke(Point(s*396,112),Point(s*812,112),60)
                }
            }
        default: break
        }
    }
}
