import Foundation
import simd

/// Each curb has an inner garden and garage, a series of curved departure
/// halls and an independent arrangement of boarding piers. Angles start
/// at the airside (−Z) end of the loop and increase towards the east.
struct TerminalCore {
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
        let nose, wideTip: Bool
        var length: Double { simd_distance(a,b) }
        var gates: Int { left.count + right.count + (nose ? 1 : 0) }

        /// Distances run from the root along the axis. Omit positions on
        /// either face where a transfer gallery or another pier joins it.
        init(_ a:Point,_ b:Point,_ width:Double,_ height:Double,
             _ left:[Double],_ right:[Double]? = nil, nose:Bool = true, wideTip:Bool = false) {
            self.a = a
            self.b = b
            self.width = width
            self.height = height
            self.left = left
            self.right = right ?? left
            self.nose = nose
            self.wideTip = wideTip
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
            // Round only the chamfers, leaving the long sides parallel
            // to B and C.
            let side = max(a.x,a.y), chamfer = (a.x+a.y)/1.49
            dir *= 2/(side+chamfer+hypot(side-chamfer,0.055))
        } else if international {
            // A slightly squared loop inside the horseshoe.
            dir /= pow(pow(abs(dir.x),2.48)+pow(abs(dir.y),2.48),1/2.48)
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
            Pier(Point(-320,258),Point(-771,410),57,17,[136,194,252,310,368,426]),
            Pier(Point(-273,-52),Point(-608,-367),65,19,[126,191,256,321,386],wideTip:true),
            Pier(Point(0,-138),Point(0,-395),46,15,[132,194],nose:false),
            Pier(Point(0,-395),Point(-179,-454),59,20,[154],[44,106,168],nose:false),
            Pier(Point(0,-395),Point(179,-454),59,20,[86,153],[154],nose:false),
            Pier(Point(252,-76),Point(596,-334),52,17,[146,209,272,335,398],wideTip:true),
            Pier(Point(354,201),Point(774,280),70,20,[126,187,248,309,370])
        ],international:true)

    static let fan = TerminalCore(center:Point(0,32),radius:Point(187,331),
        halls:[Hall("fanWest",-148,-48,31,13),Hall("fanNorth",-45,46,34,8),
               Hall("fanEast",49,144,28,12)],
        piers:[
            Pier(Point(-205,-194),Point(-600,-431),57,20,[114,185,256,327,398]),
            Pier(Point(-249,41),Point(-788,42),69,22,[122,187,259,331,403,475]),
            Pier(Point(-221,238),Point(-634,420),49,16,[109,173,237,301,365]),
            Pier(Point(0,-406),Point(-209,-464),58,19,[],[48,112,176],nose:false),
            Pier(Point(0,-406),Point(209,-464),58,19,[48,112,176],[],nose:false)
        ],satellites:[Point(486,-270),Point(585,32),Point(528,342)])

    static let lake = TerminalCore(center:Point(0,206),radius:Point(256,189),
        halls:[Hall("lakeWest",-145,-71,30,8),Hall("lakeNorth",-67,44,28,12),
               Hall("lakeEast",47,139,35,11)],
        piers:[
            Pier(Point(-608,-452),Point(510,-452),62,19,
                 (0..<17).map { 43+Double($0)*64 },nose:false),
            Pier(Point(-609,-175),Point(194,-175),56,22,
                 (0..<12).map { 45+Double($0)*65 },[47,115,183,251],nose:false),
            Pier(Point(-279,160),Point(-753,158),52,16,[170,229,295,361,427],[158,218,278,338,398]),
            Pier(Point(-262,349),Point(-589,501),48,18,[157,222,287]),
            Pier(Point(239,16),Point(631,-157),52,18,[167,240,313,386]),
            Pier(Point(318,194),Point(751,241),57,19,[141,204,268,332,396]),
            Pier(Point(231,370),Point(579,513),48,16,[183,254,325])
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
        let gates = c.piers.reduce(self == .midfieldCore ? 2:0) { $0+$1.gates }
        return (c.halls.count + (c.international ? 1:0), gates + c.satellites.count*8)
    }
}

extension AirportPlan {
    /// The hall shell follows the curb in plan. A second, independent
    /// sweep lifts the metal roof over each check-in bay. The two light
    /// wells and the clerestory follow that crown all the way to the ends.
    static func installCoreMeshes(to bytes:inout Data,directory d:inout Directory) {
        typealias V = SIMD3<Float>
        installGarage(to:&bytes,directory:&d)
        installConcourseFlare(to:&bytes,directory:&d)
        for c in TerminalCore.all {
            for hall in c.halls where d.meshes[hall.key] == nil {
                var vertices = [Float]()
                let count = hall.bays*8
                let profile: [(Double,Double,Float)]
                if c.faceted {
                    // Steel and glass ridges meet at a continuous roof monitor.
                    profile = [
                        (122,0,3),(122,0.12,0),(122,0.33,2),(122,0.37,0),(122,0.60,10),
                        (127,0.63,2),(127,0.69,19),(103,0.72,2),(96,0.85,3),
                        (80,0.95,13),(63,0.85,2),(56,0.72,10),(39,0.72,2),
                        (24,0.70,2),(24,0.63,10),(38,0.58,0),(38,0.33,2),(38,0.29,0),
                        (38,0.09,3),(38,0,0)
                    ]
                } else if !c.satellites.isEmpty {
                    // Broad, low crescent on a dark ribbon of glazing.
                    profile = [
                        (122,0,3),(122,0.12,0),(122,0.33,19),(122,0.37,0),(122,0.60,10),
                        (128,0.63,2),(128,0.68,19),(108,0.69,3),(108,0.81,2),
                        (94,0.87,19),(68,0.89,2),(55,0.81,3),(55,0.70,19),
                        (22,0.66,2),(22,0.59,10),(38,0.58,0),(38,0.33,19),(38,0.29,0),
                        (38,0.09,3),(38,0,0)
                    ]
                } else {
                    profile = [
                        (122,0,3),(122,0.12,0),(122,0.33,2),(122,0.37,0),(122,0.60,10),
                        (129,0.62,2),(129,0.67,2),(109,0.80,13),(101,0.84,2),
                        (84,0.90,2),(75,0.89,13),(64,0.85,2),(48,0.75,2),
                        (24,0.66,2),(24,0.61,10),(38,0.58,0),(38,0.33,2),(38,0.29,0),
                        (38,0.09,3),(38,0,0)
                    ]
                }
                func vertex(_ i:Int,_ j:Int) -> V {
                    let t = Double(i)/Double(count)
                    let (offset,h,_) = profile[j]
                    let bay = sin(.pi*Double(i%8)/8)
                    let wave: Double, edge: Double
                    if c.international {
                        wave = 0.046*bay + 0.04*sin(.pi*t)
                        edge = offset
                    } else if c.faceted {
                        wave = 0.033*bay
                        edge = offset
                    } else {
                        wave = 0.078*sin(.pi*t)
                        edge = offset-max(0,offset-44)*0.38*pow(2*t-1,4)
                    }
                    let p = c.at(hall.start+(hall.end-hall.start)*t,edge)-c.center
                    let y = h + (j >= 5 && j <= 14 ? wave:0)
                    return V(Float(p.x/900),Float(y),Float(p.y/1000))
                }
                func quad(_ a:V,_ b:V,_ c:V,_ e:V,_ slot:Float) {
                    let n = simd_normalize(simd_cross(b-a,e-a))
                    for v in [a,b,c,a,c,e] { vertices += [v.x,v.y,v.z,n.x,n.y,n.z,slot] }
                }
                // Replace one strip of the roof itself with pitched glass.
                // Tall halls have room for a deeper lantern on the inner
                // shoulder. The low fan instead lights its broad crown.
                // All four edges return to the original sweep, keeping the
                // hall footprint, fascia and end closures intact.
                let crown = !c.satellites.isEmpty
                let windowBand = crown ? 9:11
                let lift = V(0,Float((crown ? 0.58:c.faceted ? 1.55:1.24)/hall.height),0)
                func lantern(_ i:Int,_ j:Int) {
                    let a = vertex(i,j), b = vertex(i,j+1)
                    let d = vertex(i+1,j), e = vertex(i+1,j+1)
                    let start = (a+b)*0.5+lift
                    let end = (d+e)*0.5+lift
                    // The frames are part of the skin, so a distant view
                    // never sees a second, flickering layer above the glass.
                    let width = simd_length((end-start)*V(900,0,1000))
                    let rim = min(0.14,0.28/max(0.1,width))
                    func section(_ u:Float,_ open:Bool) -> (V,V,V) {
                        let x = a+(d-a)*u, z = b+(e-b)*u
                        let ridge = (x+z)*0.5+(open ? lift:.zero)
                        return (x,ridge,z)
                    }
                    let first = section(0,i%8 != 1), last = section(1,i%8 != 6)
                    let left = section(rim,true), right = section(1-rim,true)
                    func span(_ u:(V,V,V),_ v:(V,V,V),_ outside:Float,_ inside:Float) {
                        quad(u.0,u.1,v.1,v.0,outside)
                        quad(u.1,u.2,v.2,v.1,inside)
                    }
                    span(first,left,2,2)
                    span(left,right,c.faceted ? 3:13,crown ? 3:13)
                    span(right,last,2,2)
                }
                for i in 0..<count {
                    for j in 0..<(profile.count-1) {
                        if j==windowBand && (1...6).contains(i%8) {
                            lantern(i,j)
                            continue
                        }
                        let seam = i%(c.faceted ? 4:8) == 0 && (6...12).contains(j)
                        let slot = seam ? 2 : profile[j].2
                        quad(vertex(i,j),vertex(i,j+1),vertex(i+1,j+1),vertex(i+1,j),slot)
                    }
                }
                for i in [0,count] {
                    for j in 6...12 where profile[j].0 != profile[j+1].0 {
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
    // Leave room for two full quarter turns at the crossovers to the
    // outside trunk. The long west fan pier retains its full approach.
    private var coreWest:Double {
        plan.family == .midfieldCore ? -862:plan.family == .radialCore ? -870:-894
    }
    private var coreEast:Double {
        plan.family == .midfieldCore ? 862:plan.family == .fanCore ? 872:894
    }

    func coreTerminals() -> [Point] {
        let c = plan.family.core
        let extensionZ = plan.family == .midfieldCore ? 24.0 : 0
        pad(Point(0,-2+extensionZ/2),1910,1244+extensionZ,slab,0.18)
        // The perimeter lane runs up both sides of the apron, with
        // independent exits to the field taxiways.
        for side in [-1.0,1] {
            let x = side < 0 ? coreWest:coreEast
            for z in [-420.0,-42,207] { pavement([Point(x,z),Point(side*970,z)]) }
            let turn = arc(Point(x,535),Point(x,601),Point(side*828,601))
            var start = -650.0
            if plan.family == .midfieldCore {
                start = 207
                line(Point(x,start),Point(x,-650),1.54,yellow,0.35,oneWay:true)
            } else if plan.family == .radialCore && side < 0 {
                // Enter at the west crossover. The 61 m link to the north
                // collector would require back-to-back turns at this corner.
                start = -589
            } else if plan.family == .fanCore && side > 0 {
                start = 505
                line(Point(x,-650),Point(x,start),1.54,yellow,0.35,oneWay:true)
                pavement([Point(x,start),Point(970,start),Point(970,207)])
            }
            coreLane([Point(x,start)] + turn + [Point(side*296,601)])
        }
        // The straight midfield row can circulate westbound. Oblique
        // piers need both approach angles at their tangent junctions.
        line(Point(coreEast,-589),Point(coreWest,-589),1.54,yellow,0.35,oneWay:plan.family == .midfieldCore)
        for x in [-410.0,0,410] {
            pavement([Point(x,-589),Point(x,-650)])
        }
        for p in c.piers { boardingPier(p) }
        coreJunctions(c)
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
            internationalVault(p)
            arrivalCourts()
        } else if !c.satellites.isEmpty {
            for (i,p) in c.satellites.enumerated() {
                let a = [0.91,Double.pi/2,2.22][i]
                let origin = c.at(a,99)
                let d = p-origin
                let direction = simd_normalize(d)
                let neck = simd_length(d)-48
                let bridge = origin + direction*(neck/2)
                let bearing = atan2(d.y,d.x)
                box(bridge,0.25,neck,11,17,glass,bearing,40)
                box(bridge,11.25,neck,1.4,20,white,bearing)
                box(bridge,12.65,neck,0.5,6,0x55828f,bearing)
                for (width,y,h,tint) in [(135.0,0.25,13.0,glass),(140,6,1,metal),(144,13,2,white),
                                         (118,15,3,metal),(98,18,2,roof),(72,20,2,glass),(42,22,2,white)] {
                    part("drum",p,y,width,h,width,tint)
                }
                let heading = atan2(d.y,d.x)
                var lane = [Point]()
                // The outer lounges have room for a widebody facing east.
                // Give the two flanking bays another 8 degrees of spacing,
                // tapering back to the existing endpoints at the entrance.
                let wide = i == 1 ? nil : (i == 0 ? 16:12)
                for index in 0...28 {
                    var angle = heading + Double(index-14)*0.16
                    if let wide {
                        let offset = Double(index-wide)
                        let room = Double(offset < 0 ? wide:28-wide)
                        let spread = min(abs(offset)/4,(room-abs(offset))/(room-4))
                        angle += spread * 0.14 * (offset < 0 ? -1:1)
                    }
                    let v = Point(cos(angle),sin(angle))
                    // Widen the east approach over the existing slab only.
                    // The back semicircle and the gaps between halls stay put.
                    let radius = wide != nil && v.x > 0 ? 1/hypot(v.x/252,v.y/157):157
                    lane.append(p+v*radius)
                    if index%4 == 0 {
                        gate(p+v*67,v,1.08,radius-67,heavy:index == wide)
                    }
                }
                // Arrivals use the southbound bypass, then turn north
                // along the east face between the two crossovers.
                if let wide {
                    let north = lane[wide]-Point(0,79)
                    let south = lane[wide]+Point(0,79)
                    coreLane(Array(lane[...(wide-3)])+[north,Point(coreEast,north.y)])
                    coreLane([Point(coreEast,south.y),south]+lane[(wide+3)...])
                    line(south,north,1.54,yellow,0.35,oneWay:true)
                } else {
                    coreLane(lane)
                    coreLane([lane[14],Point(coreEast,lane[14].y)])
                }
            }
            hall(Point(0,-407),72,43,17)
        } else {
            // A double-sided midfield bar is reached below the apron.
            // The transfer pavilions mark both ends of the tunnel.
            for z in [-452.0,-175] { hall(Point(-158,z),111,54,24) }
            hall(Point(-34,-120),265,86,19)
            // Both end walls of the long midfield hall face the perimeter
            // lane across open apron, clear of the narrow side stands.
            let bar = c.piers[0]
            for end in [bar.a,bar.b] {
                gate(end,Point(end.x < 0 ? -1:1,0),1,abs((end.x < 0 ? coreWest:coreEast)-end.x),heavy:true)
            }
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
        corePierRoof(pier,at:p,yaw:angle)
        let approach = pier.wideTip ? 172.0:96
        let tip = pier.b+v*approach
        for side in [-1.0,1] {
            let gates = side < 0 ? pier.left:pier.right
            if gates.isEmpty { continue }
            let normal = side*n
            let offset = normal*(pier.width/2)
            let start = pier.a+offset
            let end = pier.b+offset
            let clearance: Double
            if plan.family == .midfieldCore && !pier.nose {
                // The opposing rows share one centreline. Two painted
                // parallels only 36 m apart would overlap at the wingtips.
                let outer = pier.a.y < -300
                let z = outer ? (side < 0 ? -589.0:-312):(side < 0 ? -312.0:-56)
                clearance = abs(start.y-z)
                if side > 0 {
                    // Stop before the transfer building on the inner row.
                    coreLane([Point(coreWest,z),Point(outer ? coreEast:-334,z)])
                }
            } else {
                clearance = 91
                let lane = normal*clearance
                // The Y's stem has no tip exit. Leave room for a tug
                // beyond its last stand, clear of the two fork galleries.
                let stem = plan.family == .radialCore && !pier.nose && pier.a.x == pier.b.x
                let last = stem ? start+v*(gates.last!+32) : end
                coreLane([start+lane+v*(gates[0]-24),last+lane])
            }
            for (i,s) in gates.enumerated() {
                let q = start+v*s
                let scale = pier.width >= 62 && i%2 == 0 ? 1.23:1.04
                gate(q,normal,scale,clearance)
                box(q-normal*2,h+1,19,1.2,9,0xb6c8c8,angle)
                box(q-normal*2,h+2.2,15,0.4,6,0x446c78,angle)
            }
            if pier.nose {
                let lane = normal*clearance
                let corner = end+lane+v*approach
                if pier.wideTip {
                    // Leave a straight tangent to release the tug on the
                    // stand side and turn back on the outer bypass.
                    let run = 56.0
                    let cut = clearance+pier.width/2-run
                    let turn = arc(corner-v*cut,corner,tip+normal*run)
                    coreLane([end+lane]+turn)
                    let across = tip+normal*run
                    let center = tip+v*100
                    let extent = tip.x < 0 ? (-589-center.y)/n.y:run
                    let outer = side > 0 ? center+n*extent:center-n*run
                    coreLane([across,outer])
                    if side > 0 {
                        if tip.x < 0 {
                            line(across,tip-n*run,1.54,yellow,0.35,oneWay:true)
                            line(center-n*run,outer,1.54,yellow,0.35,oneWay:true)
                        } else {
                            line(tip-n*run,across,1.54,yellow,0.35,oneWay:true)
                            line(outer,center-n*run,1.54,yellow,0.35,oneWay:true)
                        }
                    }
                } else {
                    coreLane(arc(end+lane,corner,tip))
                }
            }
        }
        if pier.nose {
            gate(pier.b,v,1.06,approach,heavy:pier.wideTip)
            let end = tip
            // Continue the pier axis to the perimeter. Both arcs then
            // reach the through lane with a symmetric turn at the tip.
            let dx = abs((end.x < 0 ? coreWest:coreEast)-end.x)
            let dz = abs((end.y < 0 ? -589:601)-end.y)
            let reach = min(dx/abs(v.x),dz/abs(v.y))
            // At the NW end the bypass itself meets the perimeter.
            // Omit the axial shortcut across its two through lanes.
            if !pier.wideTip || end.x > 0 {
                coreLane([end,end+reach*v])
            }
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
        part("drum",c.center,0.182,x*2,0.045,z*2,0x83965e)
        if c.faceted { pad(c.center,x*1.68,z*1.30,0x83965e,0.224,0,4) }
        if fan {
            hotelLoop(c)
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
        let path = coreRoads(c)
        let south = c.center.y+z
        coreBridge(Point(0,south-96),Point(0,720))
        for i in 0..<Int((720-south)/53) {
            let pos = Point(0,685-Double(i)*53)
            if bay && abs(pos.y-470)<55 { continue }
            box(pos,0.25,3.6,10.95,3.8,metal)
        }
        if bay {
            domesticGarage(c.center)
        } else {
            for i in [-1.0,1] {
                for j in [-1.0,1] {
                    let w = fan ? 86.0 : 138
                    let d = fan ? 167.0 : 84
                    let p = c.center+Point(i*(w/2+23),j*(d/2+22))
                    parkingDeck(p,w,d)
                    let end = fan ? 126.0:245
                    line(p+Point(i*(w/2+1.05),0),Point(i*end,p.y),12,asphalt,0.30)
                }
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
                if i%2 == 0 && i%16 != 0 { box(a,0.25,2.6,18.55,2.6,metal) }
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
            // Circular daylit light well. Bridges meet at a low glazed rotunda.
            for (w,y,h,tint) in [(73.0,0.25,15.0,glass),(78,15.25,1,white),(62,16.25,1.8,0x51818a),(39,18.05,0.8,metal)] {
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
                stroke(c.at([0.91,Double.pi/2,2.22][i],99),p,20)
                stroke(p-Point(61,0),p+Point(61,0),122)
            }
            if c.international { stroke(Point(-270,470),Point(270,470),113) }
        case .boulevard:
            Airfield.traceBoulevard(stroke)
        case .terraces:
            Airfield.traceTerraces(stroke)
        case .starfish:
            AirportPlan.traceStar(stroke)
        case .delta,.orchard:
            traceBranches(stroke)
        default: break
        }
    }
}
