import Foundation
import simd

private struct Tile: Hashable {
    let mesh: String
    let i, j, level: Int
}
private struct Gates {
    let west, east, north, south: Point
}
private struct Survey {
    var cols, rows: Int
    var w, d: Double
    init(_ n: Int,_ m: Int,_ pitch: Double,_ depth: Double) {
        cols = n; rows = m; w = pitch; d = depth
    }
}
private func offset(_ p: Point,_ angle: Double,_ x: Double,_ z: Double) -> Point {
    p + Point(x*cos(angle)-z*sin(angle),x*sin(angle)+z*cos(angle))
}
private func lerp(_ a: Point,_ b: Point,_ t: Double) -> Point { a+(b-a)*t }
private let linen = 0xe1dbc6, iron = 0x45545a, asphalt = 0x565a5e, light = 0xd4c7ad

/// Survey and develop each site as a graph of shared street corners. Avoid
/// order dependence between districts by restarting their random streams.
final class Settlements {
    let map: Landscape
    private var s: Directory.Stop
    private var state: UInt32 = 0
    private var batches: [Tile:[Float]] = [:]
    private var order = [Tile]()
    private var drives = [(Point,Point,Directory.Stop,Double,RoadForm,Bool)]()
    private var outward = [Point:Point]()
    private struct Fringe {
        let site: Directory.Stop
        let a, b, out: Point
        let length: Double
        let seed: UInt32
    }
    private var fringe = [Fringe]()
    private(set) var buildingsByLot = [BuildingPlan]()
    private var pending = [BuildingPlan]()
    private var localStops = [Point]()
    private var pendingPavement = [(Int,Directory.Stop)]()
    private var railway = RegionalRail()
    private var crossings = RailCrossings()
    private var publicSpaces = [PublicSpace]()
    private var facilities = [FacilitySite]()
    private var amenities = CivicBatch()
    private var portSeed: UInt32 = 0
    private var outskirtsEdges = [(Directory.Stop,[RoadEdge])]()
    private var planSeed: UInt32 { s.i==0 ? portSeed:(map.cruise?.seed ?? map.seed) ^ UInt32(s.i*21859) }
    private(set) var roads = [RoadEdge]()
    private(set) var addresses = [Address]()
    private let profiles: [String:SettlementProfile]
    private var district: DistrictPlan!
    private var profile: SettlementProfile { profiles[s.name]! }
    private var frontageRoad: RoadForm = .street
    private var fabric: Fabric = .extensionStreet
    private var hasArterial: Bool {
        profile.population>=44000 && !["harbour_fingers","high_streets","hillside_steps"].contains(id)
    }
    private var links = [Point:Set<Point>]()
    private var id: String { s.family }
    private var snow: Bool { s.geo=="snow" }
    private var sand: Bool { s.geo=="desert" }
    private var steep: Bool { s.geo=="mountains" }
    private(set) var buildings = 0
    private(set) var streets = 0
    private(set) var waterSpans = 0
    private(set) var forestCount = 0

    private let portGround: PortGround
    init(map: Landscape,profiles: [String:SettlementProfile],port: PortGround = PortGround()) {
        portGround = port
        self.profiles = profiles
        self.map = map
        reservation.airport = map.airport
        s = map.sites[0]
    }
    private func rand() -> Double {
        state &+= 0x6d2b79f5
        var t = state
        t = (t ^ (t >> 15)) &* (t | 1)
        t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))
        return Double(t ^ (t >> 14))/4294967296
    }
    private func color(_ a: [Int]) -> Int { a[Int(rand()*Double(a.count))] }
    private func part(_ mesh: String,_ p: Point,_ y: Double,_ w: Double,_ h: Double,_ d: Double,
                      _ tint: Int,_ kind: Int = 0,_ level: Int = 0,_ angle: Double = 0,
                      _ rise: Double = 0,_ left: Double = 0,_ right: Double = 0,_ cross: Double = 0,party: Int = 0,wall:SIMD2<Float>? = nil) {
        let tile = Tile(mesh:mesh,i:Int(floor(p.x/1024)),j:Int(floor(p.y/1024)),level:level)
        if batches[tile] == nil { order.append(tile) }
        let c = SIMD3<Float>(Float(tint >> 16),Float((tint >> 8)&255),Float(tint&255))/255
        let data: [Float] = [Float(p.x),Float(y),Float(p.y),Float(angle),Float(w),Float(h),Float(d),Float(kind),
                             c.x,c.y,c.z,party==0 ? Float(planKey(p,UInt32(kind)))/4294967296:-Float(party),
                             wall?.x ?? Float(left),wall?.y ?? Float(right),Float(rise),Float(cross)]
        batches[tile,default:[]].append(contentsOf:data)
    }
    private func line(_ a: Point,_ b: Point,_ w: Double,_ y: Double,_ end: Double,_ tint: Int,
                      _ kind: Int,_ h: Double = 0,_ extra: Double = 0,_ cross: Double = 0,
                      trim:Point = .zero) {
        let dir = b-a
        if kind==5 || kind==7 || (28...33).contains(kind) {
            let mode: Alignment = kind==7 ? .railway:.road
            if abs(end-y)>mode.grade*simd_length(dir)+1e-6 { validGrades = false }
        }
        part(h>0 ? "block":"surface",(a+b)/2,y,w,h>0 ? h:1,simd_length(dir)+extra,tint,kind,0,-atan2(dir.x,dir.y),end-y,trim.x,trim.y,cross)
    }

    // Match the cross-fall of the street to the same surface as the
    // frontage. Split long grades to resolve changes in vertical curvature.
    private func fittedStrip(_ a: Point,_ b: Point,_ w: Double,_ lift: Double,_ tint: Int,
                             _ kind: Int,_ extra: Double = 0,_ depth: Double = 0,trim:Point = .zero) {
        guard simd_distance_squared(a,b)>1e-6 else { return }
        let axis = simd_normalize(b-a), right = Point(axis.y,-axis.x)
        let begin = a-axis*extra*0.5, finish = b+axis*extra*0.5
        let n = s.relief == nil ? 1:max(1,Int(ceil(simd_distance(begin,finish)/68)))
        for i in 0..<n {
            let u = lerp(begin,finish,Double(i)/Double(n))
            let v = lerp(begin,finish,Double(i+1)/Double(n))
            let cross = simd_dot(s.streetSlope((u+v)/2),right)*w
            let paint = Point(max(0,trim.x-simd_distance(begin,u)),max(0,trim.y-simd_distance(finish,v)))
            line(u,v,w,s.elevation(u)+lift,s.elevation(v)+lift,tint,kind,depth,0,cross,trim:paint)
        }
    }

    private func groundPlate(_ p: Point,_ w: Double,_ d: Double,_ yaw: Double,
                             _ tint: Int,_ kind: Int,_ lift: Double) {
        let slope = s.streetSlope(p)
        let rise = simd_dot(slope,Point(-sin(yaw),cos(yaw)))*d
        let cross = simd_dot(slope,Point(cos(yaw),sin(yaw)))*w
        part("surface",p,s.elevation(p)+lift-rise*0.5,w,1,d,tint,kind,0,yaw,rise,0,0,cross)
    }

    // Buildings remain plumb. Grade a footing to the uphill corner,
    // extending its downhill face to meet the lowest corner of the lot.
    private func foundation(_ p: Point,_ yaw: Double,_ w: Double,_ d: Double) -> (low: Double, high: Double) {
        let a = offset(p,yaw,w/2,d/2), b = offset(p,yaw,-w/2,d/2)
        let corners = [s.elevation(a),s.elevation(b),s.elevation(2*p-a),s.elevation(2*p-b)]
        return (corners.min()!-0.06,corners.max()!+0.17)
    }
    private func tree(_ p: Point,_ h: Double,_ level: Int = 1) {
        let y = map.ground(p)
        if y<(s.i==0 ? -0.15:0.12) || y>1330 || map.isWet(p) || map.creeks.contains(where:{$0.site==s.i && $0.bankDistance(p)<2}) { return }
        let conifer = snow || steep || (s.geo=="hills" && rand()<0.54)
        let palm = sand || (s.geo=="beach" && rand()<0.55)
        let mesh = conifer ? "spruce":palm ? "fanpalm":"crown"
        let leaves = snow ? [0xb6c7c7,0x8a9c96,0x537169] : conifer ? [0x2f5443,0x3a5941,0x234d40] :
                           [0x74894a,0x53763f,0x466338,0x36543b,0x657d47]
        let w = (conifer ? 0.42:0.72)*h
        part(mesh,p,y-0.34,w,h,w,color(leaves),9,level,rand() * .pi)
    }
    private struct StreetEnd {
        var count = 0
        var width = 0.0
        var heading = Point.zero
        mutating func add(_ direction:Point,_ size:Double) {
            count += 1
            width = max(width,size)
            heading += direction
        }
        // On a curve the outside gap only needs the tangent of half
        // the deflection times the outer radius. A full half-width cap
        // leaves square spikes in the verge on every short chord.
        func cap(_ w:Double) -> Double {
            guard count==2 else { return w/2 }
            let s = min(0.9,simd_length(heading)/2)
            return min(w/2,(w/2+2.25)*s/sqrt(1-s*s)+0.09)
        }
    }

    private func pavement(_ a:Point,_ b:Point,_ form:RoadForm,ends:[Point:StreetEnd] = [:]) {
        let w = form.width, narrow = w<6
        let curb = form == .farm ? 0x938567:snow ? 0xd6dbd9:sand ? 0xb2a07e:0xaca99c
        let lift = 0.18+Double(form.tier.rawValue)*0.061
        if form.tier.frontage, let u = ends[a],let v = ends[b] {
            let axis = simd_normalize(b-a)
            let start = u.cap(w), finish = v.cap(w)
            let first = a-axis*start, last = b+axis*finish
            let trim = form.tier == .collector ? Point(u.count>=3 ? start+u.width/2+1.5:0,
                                                        v.count>=3 ? finish+v.width/2+1.5:0):.zero
            fittedStrip(first,last,w+(narrow ? 1.1:4.5),0.128,curb,6)
            fittedStrip(first,last,w,lift,form == .farm ? 0xa59474:narrow ? 0x9d9081:asphalt,form.material,trim:trim)
        } else {
            fittedStrip(a,b,w+(narrow ? 1.1:4.5),0.128,curb,6,w)
            fittedStrip(a,b,w,lift,form == .farm ? 0xa59474:narrow ? 0x9d9081:asphalt,form.material,w*0.94)
        }
    }

    /// Replace the outside elbow of a two-arm street with an actual
    /// tangent arc, before surveying lots, rails or building the graph.
    /// Junctions and intercity connection points stay exactly where they are.
    static func roundElbows(_ streets:[RoadEdge],fixed:Set<Point>) -> [RoadEdge] {
        var incident = [Point:[Int]]()
        for (i,e) in streets.enumerated() {
            incident[e.a,default:[]].append(i)
            incident[e.b,default:[]].append(i)
        }
        var result = streets
        // Traverse in survey order so the new segment IDs are seed-stable.
        for (i,e) in streets.enumerated() where e.form == .distributor {
            for p in [e.a,e.b] where !fixed.contains(p) {
                guard let pair = incident[p],pair.count == 2,pair[0] == i else { continue }
                let j = pair[1], f = streets[j]
                guard f.form == e.form else { continue }
                guard let arc = StreetArc.points(e.a == p ? e.b:e.a,p,f.a == p ? f.b:f.a,radius:23),
                      let start = arc.first, let end = arc.last else { continue }
                func cut(_ k:Int,_ q:Point) {
                    let old = result[k]
                    result[k] = RoadEdge(a:old.a == p ? q:old.a,b:old.b == p ? q:old.b,form:old.form)
                }
                cut(i,start)
                cut(j,end)
                for (u,v) in zip(arc,arc.dropFirst()) {
                    result.append(RoadEdge(a:u,b:v,form:e.form))
                }
            }
        }
        return result
    }

    // Render a continuous, grade-aligned annulus rather than overlapping
    // short rectangular street segments with square ends at every sample.
    private func plaza(_ circle: BoulevardCircle) {
        let q = circle.center, d = 2*circle.outer
        groundPlate(q,d,d,0,asphalt,64,0.39)
        let slope = s.streetSlope(q), h = s.elevation(q)
        func drum(_ width: Double, _ base: Double, _ depth: Double, _ tint: Int) {
            let rise = slope.y*width
            part("drum",q,h+base-rise/2,width,depth,width,tint,0,0,0,rise,0,0,slope.x*width)
        }
        drum(2*circle.island,0.30,0.26,light)
        drum(2*circle.island-3.4,0.55,0.28,0x5c894b)
        part("spire",q,h+0.65,3.5,22,3.5,linen)
    }

    private func road(_ a: Point,_ b: Point,_ type: RoadForm, circle: Bool = false) {
        let field = district.evaluate((a+b)/2)
        let outer = field.cover < (profile.mass>0.62 ? 0.13:0.19)
        let form: RoadForm = outer && type == .street && !snow ? .farm:type
        links[a,default:[]].insert(b)
        links[b,default:[]].insert(a)
        roads.append(RoadEdge(a:a,b:b,form:form))
        streets += 1
        if circle { return }
        // The station survey needs the original street graph. Defer the
        // cross section until its public entrances have been chosen.
        if map.cruise?.procedural == true && form.tier.frontage {
            pendingPavement.append((roads.count-1,s))
        } else { pavement(a,b,form) }
        let saved = state
        state = planKey(a,planKey(b,planSeed))
        defer { state = saved }
        let w = form.width
        let lift = 0.18+Double(form.tier.rawValue)*0.061
        if w<6 { return }
        let yaw = atan2(b.y-a.y,b.x-a.x), length = simd_distance(a,b)
        if form == .divided {
            let u = lerp(a,b,10/length), v = lerp(b,a,10/length)
            fittedStrip(u,v,2.4,lift,0x70814a,4,0,0.24)
            for i in stride(from:20.0,to:length-15,by:26) { tree(offset(a,yaw,i,-w/2-3),8) }
        }
        let bus = form.tier == .collector && profile.population>14000 &&
            district.evaluate((a+b)/2).activity>0.37 && rand()<0.09
        if bus {
            let p = offset(a,yaw,length*0.58,w/2+1.6)
            part("bench",p,s.elevation(p)+0.15,3.6,1.3,1.35,iron,0,1,yaw)
            part("block",offset(p,yaw,0,0.71),s.elevation(p),4,2.65,0.13,0x547680,0,1,yaw)
            part("block",p,s.elevation(p)+2.65,4.4,0.19,2.1,0xd68a35,0,1,yaw)
        }
        if length>28 && (bus || rand()<(w>10 ? 0.23:0.045)) { drives.append((a,b,s,lift+0.05,form,bus)) }
        if w>10 || rand()<0.35 {
            for k in stride(from:16.0,to:length-10,by:37) {
                let q = offset(a,yaw,k,w/2+1.3)
                part("lamp",q,s.elevation(q)+0.12,1.2,7,1.17,iron,0,2,yaw)
            }
        }
    }

    /// Repeat a finish across inherited frontages. Later work can take
    /// its own finish without consuming a street or floor allocation draw.
    private func roofFinish(_ key:UInt32) -> Int {
        let index = Int((key>>8)%4)
        if snow { return [0xe2e7e5,0xc8d4d8,0x657987,0xdce5ea][index] }
        if sand { return [0xe2c29e,0xc69874,0xedd6af,0xd1ad87][index] }
        if steep || s.geo=="islands" || s.geo=="beach" || id=="boulevard_cuts" {
            return [0xc16d4a,0x934a39,0xab6041,0x97614f][index]
        }
        return [0x495e70,0x9c5642,0x846657,0x487568][index]
    }

    @discardableResult
    private func house(_ p: Point,_ angle: Double,_ w: Double,_ d: Double,_ proposedFloors: Int,
                       _ style: String,_ step: Double = 0,_ tint: Int? = nil,party: Int = 0,history: FrontageHistory? = nil,
                       kerb:Point? = nil) -> Double {
        let saved = state
        state = planKey(p,planSeed)
        defer { state = saved }
        let floors = min(proposedFloors,profile.limit)
        let use: LandUse
        switch style {
        case "industry": use = .industry
        case "school": use = .civic
        case "office": use = .office
        case "gable","hip": use = .detached
        case "shop","podium": use = .mixed
        case "row": use = .row
        default: use = .apartment
        }
        if s.i != 0 {
            addresses.append(Address(point:p,site:s.i,use:use,floors:floors,access:frontageRoad.tier))
            buildings += 1
        }
        let tower = style=="tower" || style=="office", home = style=="gable" || style=="hip"
        let walls = sand ? [0xf0d5ac,0xd6ac7c,0xc78655,0xe5b47d] :
            tower ? [0x63959a,0x6d8792,0x48727c,0x6e8eaf,0x456e86] :
            id=="lane_grid" ? [0xa77155,0xbb8369,0x935d48,0xe5d2b6,0xcbbdaf,0xcfb88d,0x929e97] :
            [0xe4ddcc,0xc1b39e,0xe9d7bd,0xd5cfc8,0xbfaa99,0xc8c5b7,0xd9bfb1]
        let traditional = !tower && !sand && !snow && (history?.retained ?? (fabric == .market))
        let mill = history?.mill == true
        let batch = history?.finish ?? 0
        let streetColor = mill ? [0x9a5842,0xae6e51,0x875441,0xb48166][batch]:
            traditional ? [0xab7157,0xc18867,0xc6a581,0xdcbfa2][batch]:walls[batch]
        let repeatFinish = history != nil && !tower && style != "industry" && rand()<0.71
        let inherited = tint ?? (repeatFinish ? streetColor:color(traditional ? [0xaa7357,0xc18867,0xc6a581,0xdcbfa2,0xe0d0bb]:walls))
        let program: BuildingUse
        switch style {
        case "gable","hip": program = .house
        case "tower","office": program = .office
        case "shop","podium","arcade": program = .shop
        case "row": program = .townhouse
        case "industry": program = .workshop
        case "school": program = .school
        default: program = .apartment
        }
        let coast = ["islands","beach","coast"].contains(s.geo)
        let district: Neighborhood = mill || style=="industry" ? .industrial:traditional ? .oldTown:
            coast ? .waterfront:tower || floors>=7 ? .downtown:home ? .garden:.residential
        let skin = FacadeStyle.make(use:program,neighborhood:district,seed:planKey(p,planSeed),
                                    streetSeed:history?.run)
        let facade = tint != nil || repeatFinish || sand ? inherited:skin.color.rgb
        let separateDoors = history?.division != nil && !home && !mill
        let relief = !separateDoors && step==0 && w>5 && !tower && !mill && style != "arcade"
        let street = skin.encoded(positiveZ:true,door:!separateDoors && step==0,rails:!relief)
        let upperWall = skin.encoded(positiveZ:true,door:false)
        let roofKey = planKey(p,planSeed ^ 0x5995e209)
        let finish = roofFinish(repeatFinish ? (history?.run ?? roofKey):roofKey)
        let h = Double(floors)*(tower ? 3.5:3.19)
        let pad = foundation(p,angle,w,d)
        let y = pad.high+step
        let kind = style=="industry" ? 13:tower ? 2:home ? 12:id=="lane_grid" || traditional ? 1:19
        if step==0 { part("block",p,pad.low,w+0.26,y-pad.low,d+0.26,0x968e82,6,0,angle) }
        if home && history != nil && w>=6 && d>=7 && state%3 != 0 {
            // Replacing an individual roof still consumes the original
            // paint draw, preserving the house plan and garage position.
            let roof = snow || rand()<0.82 ? finish:roofFinish(roofKey)
            let model = SiteModel.house(width:w,depth:d,seed:state,height:h+2.1,roof:roof,wall:facade,snow:snow,style:skin)
            model.emit(to:&amenities,center:p,yaw:angle-Double.pi,datum:y)
            if let kerb {
                let front = offset(p,angle,0,d/2)
                let axis = Point(-cos(angle),-sin(angle))
                fittedStrip(kerb,front+axis*model.entryX,1.65,0.16,light,6)
                if let x = model.garageX {
                    fittedStrip(kerb+axis*x,front+axis*x,3.2,0.17,light,6)
                }
            }
            return h
        }
        if let kerb { fittedStrip(kerb,offset(p,angle,0,d/2),1.65,0.16,light,6) }
        let pitched = home || (!mill && !sand && (style=="row" || style=="shop") && floors<=4 &&
                               rand()<(snow ? 0.93:traditional ? 0.73:0.42))
        var cap = p, width = w, depth = d, terrace = h
        if tower && floors>=9 {
            // Street wall, setback, shaft and sometimes a stepped crown.
            // Each mass sits on the one below with the same floor datum.
            let plinth = Double(min(5,2+Int(4*rand())))*3.5
            let stone = color([0xb9a997,0xbcc1be,0x929a9c,0xd1c9b4,0xa48672])
            part("block",p,y,w,plinth,d,stone,19,0,angle,party:party,wall:street)
            part("block",p,y+plinth-0.52,w+0.43,0.52,d+0.45,linen,6,0,angle)
            width = w*(0.68+0.24*rand())
            depth = d*(0.66+0.21*rand())
            cap = offset(p,angle,(w-width)*(rand()-0.5)*0.74,-(d-depth)*0.21)
            let crown = floors>=17 && rand()<0.63 ? Double(2+Int(rand()*4))*3.5:0
            let glass = rand()<0.54 ? 2:40
            part("block",cap,y+plinth,width,h-plinth-crown,depth,facade,glass,0,angle,wall:upperWall)
            if crown>0 {
                width *= 0.81
                depth *= 0.77
                part("block",cap,y+h-crown,width,crown,depth,facade,glass,0,angle,wall:upperWall)
            }
        } else if history?.division != nil && !pitched && floors >= 5 {
            // Keep the old street wall below a later recessed addition.
            let podium = Double(min(4,floors-2))*3.19
            terrace = podium
            part("block",p,y,w,podium,d,streetColor,1,0,angle,party:party,wall:street)
            part("block",p,y+podium-0.4,w+0.35,0.4,d+0.35,linen,6,0,angle)
            depth = d*0.74
            width = w*0.89
            cap = offset(p,angle,0,-d*0.09)
            part("block",cap,y+podium,width,h-podium,depth,facade,kind,0,angle,wall:upperWall)
        } else {
            part("block",p,y,w,h,d,facade,kind,0,angle,party:home ? 0:party,wall:street)
        }
        // Roofs on later additions follow the recessed wall above the
        // podium. Reserve school and tower decks for the bell and plant.
        let deckWidth = width+(party==0 ? 0.42:0)
        let available = !tower && !mill && style != "school" && min(width,depth)>=9
        if mill && !tower && history?.retained == true {
            // Daylight roof and the occasional surviving boiler stack.
            part("sawtooth",p,y+h,w,3.3,d,finish,3,0,angle)
            if rand()<0.14 {
                let chimney = offset(p,angle,-0.31*w,-0.24*d)
                part("drum",chimney,y+h,2.6,14,2.6,0x8d4d36,1,0,angle)
                part("drum",chimney,y+h+14,2.95,0.7,2.95,iron,0,0,angle)
            }
        } else if style=="industry" {
            // A single roof system per workshop. Divide the entire span
            // into parallel bays, with their ridges running into the lot.
            if roofKey%4==0 && min(w,d)>=12 {
                let roof = SiteModel.roof(width:w,depth:d,seed:roofKey,form:.monitor,color:finish,limit:3)
                roof.emit(to:&amenities,center:p,yaw:angle,datum:y+h)
            } else {
                let bays = max(1,Int((w/10).rounded())), span = w/Double(bays)
                let form: RoofForm = roofKey%4==1 ? .barrel:.gable
                let rise = form.rise(span:span,limit:2.6,seed:roofKey)
                for j in 0..<bays {
                    let x = (Double(j)+0.5)*span-w/2
                    part(form.rawValue,offset(p,angle,x,0),y+h,d,rise,span,finish,3,0,angle + .pi/2)
                }
            }
        } else if pitched {
            if let seam = history?.division, !home && abs(seam)<w/2-4 {
                for (a,b) in [(-w/2,seam),(seam,w/2)] {
                    let q = offset(p,angle,(a+b)/2,0)
                    part("gable",q,y+h,d+0.7,min(3.8,(b-a)*0.29),b-a,finish,3,0,angle + .pi/2)
                }
            } else {
                let form: RoofForm
                if home { form = style=="hip" ? .hip:.gable }
                else if traditional && roofKey%3==0 { form = .mansard }
                else { form = roofKey%5<3 ? .gable:.hip }
                let rise = form.rise(span:d,limit:min(snow ? 4.8:3.8,w*0.27),seed:roofKey)
                part(form.rawValue,p,y+h,party==0 ? w+0.64:w,rise,d+0.73,finish,3,0,angle)
            }
            if rand()<0.61 { part("block",offset(p,angle,w/4,d*0.17),y+h,1,3.8,1.26,0x965f4e,1,1,angle) }
        } else if available && floors<=8 && roofKey%10<4 {
            let form: RoofForm
            if snow { form = .gable }
            else if sand || roofKey%10==0 { form = .solar }
            else if floors>=4 && roofKey%10==1 { form = .garden }
            else { form = traditional || floors>=4 ? .mansard:.hip }
            let roof = SiteModel.roof(width:width,depth:depth,seed:roofKey,form:form,color:finish,limit:3.4)
            roof.emit(to:&amenities,center:cap,yaw:angle,datum:y+h)
        } else {
            let membrane = color([0x716555,0x566a77,0xb59e81,0x9f9185,0xc5bbac,0x627d75])
            let roof = snow ? 0xe4e9e8:sand ? 0xdfbd93:membrane
            part("block",cap,y+h,deckWidth,0.47,depth+0.42,roof,6,0,angle)
            if width>8 && depth>8 {
                let r = rand()
                let plant = offset(cap,angle,-0.16*width,0.11*depth)
                if r<0.17 && !snow {
                    part("roofplant",plant,y+h+0.47,width*0.59,1.15,depth*0.68,facade,0,1,angle)
                } else if r<0.68 {
                    part("block",plant,y+h+0.47,min(6,width*0.41),1.6,depth*0.23,0xb8b8ad,0,1,angle)
                    if rand()<0.58 {
                        part("drum",offset(cap,angle,0.26*width,-0.23*depth),y+h+0.47,2.5,1.4,2.5,iron,0,1,angle)
                    }
                } else if r<0.78 && floors>3 {
                    part("surface",cap,y+h+0.5,width-1.1,1,depth-1.1,0x71804f,4,0,angle)
                }
            }
            if tower && floors>23 {
                part("block",cap,y+h+0.47,width*0.51,4.9,depth*0.55,iron,2,0,angle)
                if rand()<0.31 { part("spire",cap,y+h+5.37,1.7,15,1.7,linen,0,0,angle) }
            }
        }
        func front(_ depth: Double) -> Point { offset(p,angle,0,d/2+depth) }
        if let seam = history?.division, abs(seam)<w/2-2, !home && !mill {
            // Shops retain the entrances and lintels of both older titles.
            for (a,b) in [(-w/2,seam),(seam,w/2)] {
                let shop = offset(p,angle,(a+b)/2,d/2+0.14)
                part("block",shop,y,b-a-0.72,3.1,0.36,0x405964,14,1,angle)
                if style=="shop" || style=="office" {
                    part("awning",offset(shop,angle,0,1),y+2.9,b-a-0.9,0.68,2.1,
                         color([0x2f645c,0xa35238,0xcf9342]),0,1,angle)
                } else {
                    part("lobby",offset(shop,angle,0,0.65),y,min(3,b-a-0.7),2.9,1.45,linen,0,2,angle)
                }
            }
        } else if style=="arcade" {
            part("arcade",front(1.4),y,w,4.3,2.6,facade,0,1,angle)
        } else if relief {
            let run = style=="shop" || style=="podium" ? 2.25:1.55
            var detail = SiteModel(width:w,depth:run*2,seed:skin.seed)
            detail.frontage(skin,x:0,z:0,width:w,height:terrace,projection:run,sparse:true)
            detail.emit(to:&amenities,center:front(0),yaw:angle + .pi,datum:y,minimumLevel:1)
        } else if step==0 && w>5 {
            part("lobby",front(0.75),y,min(4.2,w*0.55),2.98,1.55,skin.trim,0,2,angle)
        }
        return h
    }
    private func park(_ c: Point,_ w: Double,_ d: Double,_ plaza: Bool = false) {
        let y = s.elevation(c)
        if s.grade==0 {
            let tint = snow ? 0xe1ebea:plaza ? 0xc9bda9:sand ? 0xb69d61:0x859c61
            groundPlate(c,w,d,0,tint,plaza ? 6:4,0.089)
            for k in [-1.0,1] {
                fittedStrip(c-Point(w/2,d*0.4*k),c+Point(w/2,d*0.4*k),2.76,0.126,light,6)
            }
            if plaza {
                part("drum",c,y+0.117,11,1.17,11,0xe6dac0)
                part("drum",c,y+1.29,9,0.12,9,0x4c9b9c)
                part("spire",c,y+1.4,1.4,5,1.4,linen)
            }
        }
        for _ in 0..<(plaza ? 8:19) {
            let p = c+Point((rand()-0.5)*w*0.88,(rand()-0.5)*d*0.88)
            if simd_distance(p,c)>7 { tree(p,6+rand()*9) }
        }
    }


    private func outskirts(_ a: Point,_ b: Point,_ out: Point,_ maxRun: Double) {
        state &+= 0x9325691d
        fringe.append(Fringe(site:s,a:a,b:b,out:out,length:maxRun,seed:state))
    }

    private func growFringe(_ parcel: Fringe) {
        s = parcel.site
        state = parcel.seed
        let a = parcel.a, b = parcel.b, out = parcel.out
        let maxRun = parcel.length
        // Reserve the main network first. Try a shorter loop if the country
        // road would cut through a crescent or cross a regional route.
        let nearby = roads.filter { simd_distance_squared($0.a,s.center)<16_000_000 }
        func open(_ u: Point,_ v: Point) -> Bool {
            let along = v-u
            for e in nearby {
                if max(u.x,v.x)+10<min(e.a.x,e.b.x) || min(u.x,v.x)-10>max(e.a.x,e.b.x) ||
                   max(u.y,v.y)+10<min(e.a.y,e.b.y) || min(u.y,v.y)-10>max(e.a.y,e.b.y) { continue }
                let other = e.b-e.a
                func near(_ p: Point,_ origin: Point,_ run: Point) -> Bool {
                    let q = p-origin
                    let t = max(0,min(1,simd_dot(q,run)/simd_length_squared(run)))
                    return simd_length_squared(q-t*run)<100
                }
                if e.a==u || e.b==u || e.a==v || e.b==v { continue }
                if near(e.a,u,along) || near(e.b,u,along) || near(u,e.a,other) || near(v,e.a,other) { return false }
                let n = Point(-along.y,along.x), m = Point(-other.y,other.x)
                if simd_dot(e.a-u,n)*simd_dot(e.b-u,n)<0 && simd_dot(u-e.a,m)*simd_dot(v-e.a,m)<0 { return false }
            }
            return true
        }
        let along = b-a, width = simd_length(along)
        guard width>90 else { return }
        var length = maxRun*(0.64+rand()*0.36)
        while length>160 {
            let c = a+out*length, d = b+out*length
            if open(a,c) && open(c,d) && open(d,b) { break }
            length *= 0.74
        }
        if length<=160 { return }
        let endA = a+out*length, endB = b+out*length
        var lines = [[Point]]()
        for (u,v) in [(a,endA),(endA,endB),(endB,b)] {
            let n = Int(ceil(simd_distance(u,v)/22))
            var path = [Point]()
            for k in 0...n {
                let p = k==n ? v:lerp(u,v,Double(k)/Double(n))
                if railway.near(p) || map.isWet(p) || map.ground(p)<1.5 || map.creeks.contains(where:{$0.site==s.i && $0.bankDistance(p)<39}) { return }
                if let prev = path.last,abs(map.ground(p)-map.ground(prev))>Alignment.road.grade*simd_distance(p,prev) { return }
                path.append(p)
            }
            lines.append(path)
        }
        let country = s.geo=="plains" || s.geo=="valley" || s.geo=="basin"
        let angle = atan2(out.y,out.x)
        for (i,path) in lines.enumerated() {
            let form: RoadForm = i==1 && country ? .farm:.street
            roads.append(.init(a:path[0],b:path.last!,form:form))
            streets += 1
            for (u,v) in zip(path,path.dropFirst()) {
                let start = map.ground(u), end = map.ground(v)
                let rural = country && simd_distance(u,a)>length*0.48
                let material = rural ? RoadForm.farm:form
                line(u,v,material.width+1.7,start-0.48,end-0.48,0x999174,6,0.61,0.8)
                line(u,v,material.width,start+0.18,end+0.18,rural ? 0x9c8968:0x656665,material.material,0,0.6)
            }
        }
        let rows = Int(length/35)
        for k in 1..<rows {
            let t = Double(k)/Double(rows)
            for side in [0,1] {
                let center = side==0 ? a:b
                let inward = (side==0 ? 1.0:-1.0)*along/width
                let gate = center+out*(length*t)
                let p = gate+inward*(17+rand()*8)
                let h = map.ground(p)
                if h<2 || abs(h-map.ground(gate))>1.75 { continue }
                if rand() < (0.18+0.81*profile.mass)*(1-t)*(1-t) {
                    homestead(gate,p,angle,h,false)
                } else if rand()<0.4 { tree(gate+inward*7,7+rand()*9,0) }
            }
        }
        if country && width>130 {
            let gate = lerp(endA,endB,0.45), p = gate-out*32
            let h = map.ground(p)
            if h>3 && abs(h-map.ground(gate))<1.6 { homestead(gate,p,angle,h,true) }
        }
        if country && s.grade==0 {
            // Align field strips with the rural survey where the ground is level.
            let size = min(155.0,length/3)
            for k in 0..<3 {
                let center = (a+b)/2 + out*(size*(Double(k)+0.5))
                let span: Point = along*0.42
                let half: Point = out*size/2
                let corners: [Point] = [center+span,center-span,center+half,center-half]
                if !map.isWet(center) && corners.allSatisfy({ !map.isWet($0) && abs(map.ground($0)-s.elevation($0))<0.04 }) {
                    groundPlate(center,size-2,width-12,angle,color([0xac9e53,0x9aa150,0xb6a46a,0x70803c]),34,0.075)
                }
            }
        }
    }

    private func homestead(_ gate: Point,_ p: Point,_ angle: Double,_ h: Double,_ farm: Bool) {
        guard !map.isWet(p), abs(h-map.ground(gate)+0.04)<=Alignment.road.grade*simd_distance(gate,p) else { return }
        let w = farm ? 23.0:13, d = farm ? 15.0:11, high = farm ? 5.0:3.4
        if map.hydrology != nil {
            for t in [0.0,0.25,0.5,0.75] where map.isWet(lerp(gate,p,t)) { return }
            for x in [-w/2,w/2] {
                for z in [-d/2,d/2] where map.isWet(offset(p,angle,x,z)) { return }
            }
        }
        let shade = farm ? 0x954731:color([0xf1e5cf,0xbda78d,0xb2bcbc,0xd0b7a0])
        line(gate,p,3.7,map.ground(gate)+0.1,h+0.14,0xad9c7f,6)
        part("block",p,h-1.45,w+0.5,1.7,d+0.5,0x847b70,6,0,angle)
        part("block",p,h+0.25,w,high,d,shade,farm ? 13:12,0,angle)
        part("gable",p,h+high+0.25,w+0.9,3.4,d+1,farm ? 0xb2afa4:0x685956,3,0,angle)
        if farm {
            for k in [-4.0,4] {
                let q = offset(p,angle,k,14)
                if map.isWet(q) { continue }
                part("cistern",q,map.ground(q)-0.3,7,11,7,0xe0dacd)
            }
        }
        addresses.append(Address(point:p,site:s.i,use:farm ? .farm:.detached,floors:1,access:.local))
        for i in -2...2 { tree(offset(p,angle,Double(i)*5,-11),7+7*rand(),0) }
        buildings += 1
    }

    private func survey(_ base: Survey, strength: Double = 1) -> Gates {
        let safe = strength==0
        let saved = state, pattern = StreetPattern.choose(s,planSeed)
        let phase = rand() * .pi, skew = blend(0.21,0.36,rand())
        let half = Point(Double(base.cols)*base.w/2,Double(base.rows)*base.d/2)
        let pitch = max(0.72,0.36+0.64*pattern.spacing)
        let aspect = sqrt(pattern.elongation)
        func count(_ c: Int,_ ratio: Double) -> Int { 2*max(c/2,Int((Double(c)/(2*ratio)).rounded())) }
        let n = snow ? base.cols:count(base.cols,pitch*aspect)
        let m = id=="boulevard_cuts" ? n:count(base.rows,pitch/aspect)
        let plan = Survey(n,m,2*half.x/Double(n),2*half.y/Double(m))
        district = DistrictPlan(s,profile,half.x,half.y,phase,0)
        var planned = [RoadEdge]()
        func propose(_ a: Point,_ b: Point,_ kind: RoadForm) {
            planned.append(RoadEdge(a:a,b:b,form:kind))
        }
        let localSurvey = DistrictSurvey(district,seed:planSeed,ground:map.naturalGround)
        // Only the four regional tie-ins use the original survey formula.
        func gatePoint(_ i: Int,_ j: Int) -> Point {
            let x = Double(i-n/2)*plan.w, z = Double(j-m/2)*plan.d
            let v: Point
            switch id {
            case "garden_estates","courtyard_blocks","terraced_towers":
                // Later extensions shift laterally along old field lines.
                // Preserve horizontal access for courtyards and podiums.
                let extent = fade(130,790,abs(x)+abs(z))
                let slip = (id=="garden_estates" ? 36.0:20.0)*sin(z*0.004+phase)
                v = Point(x+extent*slip,z)
            case "stitched_grids":
                let turn = max(0,x/1190)
                let bend = max(0,-x/1190)
                v = Point(x+turn*z*skew+bend*67*sin(z*0.006+phase),
                          z-max(0,x)*skew*0.56+bend*73*sin(x*0.004+phase))
            case "lane_grid":
                // Short service blocks follow the raised road. Farther out
                // older survey lines turn to follow the dry bank.
                let lateral = fade(0,770,abs(x))
                let u = x-55*min(1,max(-1,x/plan.w))
                let bend = 60*sin(z*0.004+phase)+24*sin(x*0.006+phase)
                let bank = 92*sin(x*0.0034+phase)+34*cos(z*0.005+x*0.004)
                v = Point(u+bend+36*lateral*cos(z*0.006+x*0.005),
                          z+bank*lateral+13*sin(z*0.011+phase))
            case "boulevard_cuts":
                // Preserve the radial avenues and their plazas.
                let r = fade(0,3,Double(abs(abs(i-n/2)-abs(j-m/2))))
                v = Point(x+r*44*sin(z*0.005+phase),z+r*53*sin(x*0.005))
            case "survey_grid":
                let rim = fade(2,5,Double(max(abs(i-n/2),abs(j-m/2))))
                v = Point(x+rim*28*sin(z*0.006+phase),z+rim*32*sin(x*0.004))
            case "station_chain":
                let dist = fade(0,532,abs(z))
                v = Point(x+sin(z*0.006)*58+dist*33*cos(x*0.006+phase),
                          z+sin(x*0.006+phase)*(37*min(1,abs(z)/130)+dist*54))
            case "basin_corridors":
                let rim = fade(305,1320,abs(x)+abs(z))
                let u = x+71*sin(z*0.004+phase)+32*rim*cos(x*0.004-z*0.002)
                v = Point(u,z+rim*(104*sin(x*0.003+phase)+32*cos(z*0.005+x*0.003)))
            default: v = Point(x,z)
            }
            return s.center+pattern.gateOffset(Point(x,z),v,phase,half,id)
        }
        let formal = id=="survey_grid" || id=="courtyard_blocks"
        func gate(_ i: Int,_ j: Int) -> Bool {
            (i==n/2 && (j==0 || j==m)) || (j==m/2 && (i==0 || i==n))
        }
        func fixed(_ i: Int,_ j: Int) -> Bool {
            if gate(i,j) || (snow && j==m/2) { return true }
            let u = i-n/2, v = j-m/2
            return (id=="boulevard_cuts" && abs(u)==abs(v)) || (id=="survey_grid" && u==v)
        }
        func surveyPoint(_ i: Int,_ j: Int) -> Point {
            let x = Double(i-n/2)*plan.w, z = Double(j-m/2)*plan.d
            let base = Point(x,z)
            if safe { return s.center+base }
            if gate(i,j) { return gatePoint(i,j) }
            if fixed(i,j) { return s.center+base }
            // Older fields have different widths and bearings. Use a
            // single hinge where the two beach subdivisions meet.
            var v = base
            if id=="stitched_grids" && x>0 {
                v += Point(z*skew*min(1,x/860),-x*skew*0.56)
            }
            if id=="lane_grid" { v.x -= 42*min(1,max(-1,x/plan.w)) }
            let hinge = pattern.turn*max(0,x)*0.32
            v.y -= hinge
            let pitch = min(plan.w,plan.d)
            let key = planKey(base,planSeed)
            let spacing = Point(Double(key & 65535),Double(key >> 16))/65535-0.5
            v += spacing*(pitch*(formal ? 0.1:0.17+pattern.bend*0.12))
            let q = localSurvey.fit(s.center+v,pitch:pitch,ground:map.naturalGround)
            let station = snow ? fade(0,245,abs(z)):1
            let edge = fade(1.04,0.7,max(abs(x)/half.x,abs(z)/half.y))
            let delta = q-(s.center+v)
            let tilt = delta*(station*edge*min(1,pitch*0.65/max(1,simd_length(delta))))
            return s.center+base+(v-base+tilt)*strength
        }
        let aims = (0...m).flatMap { j in (0...n).map { i in surveyPoint(i,j) } }
        let corners = surveyBearings(aims,columns:n,rows:m,seed:planSeed,formal:formal,fixed:fixed)
        func corner(_ i: Int,_ j: Int) -> Point { corners[j*(n+1)+i] }
        func settled(_ i: Int,_ j: Int) -> Bool {
            if i<0 || j<0 || i>=n || j>=m { return false }
            if i==n/2 || i==n/2-1 || j==m/2 || j==m/2-1 { return true }
            let x = (2*Double(i)+1)/Double(n)-1, z = (2*Double(j)+1)/Double(m)-1
            let q = (corner(i,j)+corner(i+1,j+1))/2
            let cost = map.earthwork(s,at:q)*fade(0.45,0.98,hypot(x,z))
            let rim = 0.09*cos(Double(i)*1.23+phase)+0.084*sin(Double(j)*2.09+phase*2)-cost
            switch id {
            case "station_chain","basin_corridors":
                return abs(z)<0.37+0.56*abs(cos(x*4.59))+rim-0.18*x*x
            case "lane_grid":
                let bank = 0.17*sin(x*4+phase)+0.08*cos(x*9-phase)
                return abs(z-bank)<0.84+0.185*cos(x*6-phase)-0.34*x*x+rim
            case "terraced_towers":
                return z>0.26*sin(x*6+phase)-0.68 && z<0.72+rim+0.14*cos(8*x)
            case "courtyard_blocks":
                return x*x+z*z<0.73+rim+0.22*cos(phase+x*5-z*3)
            case "stitched_grids":
                return abs(z+0.16*sin(phase+7*x))<0.58+0.22*cos(6*x)+rim+0.17*x
            default: return x*x+z*z<0.94+rim+0.12*cos(phase+x*4+z*2)
            }
        }
        // Grow from the central crossing. Eroded outliers with no access stay fields.
        var used = Set<SIMD2<Int>>(), pending = [SIMD2(n/2,m/2)]
        let directions = [SIMD2(1,0),SIMD2(-1,0),SIMD2(0,1),SIMD2(0,-1)]
        while let p = pending.popLast() {
            if settled(p.x,p.y) && used.insert(p).inserted {
                for dir in directions { pending.append(p &+ dir) }
            }
        }
        func occupied(_ i: Int,_ j: Int) -> Bool { used.contains(SIMD2(i,j)) }
        // Where a survey ends against open ground, replace selected
        // two-edge corners with a crescent. Keep its original entrances,
        // the freight reserve and the four regional gateways intact.
        let firstStreet = roads.count, firstPlot = addresses.count
        var retired = Set<Point>(), crescents = Set<SIMD2<Int>>()
        var bends = [(Point,Point,Point)]()
        if !safe {
            for j in 0...m where abs(j-m/2)>1 {
                for i in 0...n where abs(i-n/2)>1 {
                    let owners = [SIMD2(i-1,j-1),SIMD2(i,j-1),SIMD2(i-1,j),SIMD2(i,j)].filter { used.contains($0) }
                    guard owners.count==1,let cell = owners.first,!crescents.contains(cell) else { continue }
                    if (-5 ... -2).contains(cell.x-n/2) && (-4 ... -1).contains(cell.y-m/2) { continue }
                    let p = corner(i,j)
                    let a = corner(i==cell.x ? i+1:i-1,j)
                    let b = corner(i,j==cell.y ? j+1:j-1)
                    if rand()<0.03+pattern.squareCorner*0.68 { continue }
                    retired.insert(p)
                    crescents.insert(cell)
                    bends.append((a,lerp((a+b)/2,p,0.66+0.44*rand()),b))
                }
            }
        }
        for j in 0...m {
            for i in 0...n {
                let a = corner(i,j)
                if retired.contains(a) { continue }
                if occupied(i-1,j) || occupied(i-1,j-1) {
                    let main = (j-m/2)%3==0
                    let touchesSpine = i==n/2 || i==n/2+1
                    let crossing = main || j==0 || j==m
                    if (!hasArterial || !touchesSpine || crossing) && !retired.contains(corner(i-1,j)) {
                        let local: RoadForm = id=="lane_grid" && j%2==1 ? .lane:.street
                        let collector: RoadForm = profile.mass>0.69 && j==m/2 ? .avenue:.distributor
                        let kind: RoadForm = main || (hasArterial && touchesSpine) ? collector:local
                        propose(corner(i-1,j),a,kind)
                    }
                }
                if occupied(i,j-1) || occupied(i-1,j-1) {
                    let main = (i-n/2)%3==0 || (hasArterial && abs(i-n/2)==1)
                    let kind: RoadForm = hasArterial && i==n/2 ? .divided:main ? .distributor:.street
                    let b = corner(i,j-1)
                    if retired.contains(b) { continue }
                    // Join short blocks into longer ones. Never remove an
                    // exterior edge, the service streets or a collector.
                    let internalLink = !main && occupied(i-1,j-1) && occupied(i,j-1)
                    let cover = district.evaluate((a+b)/2).cover
                    let customary = district.fabric(at:(a+b)/2)
                    let survival = customary == .market ? 0.17:customary == .redevelopment ? -0.15:0
                    let retain = (formal ? 0.48:0.24)+0.39*cover+(id=="lane_grid" ? 0:survival)
                    if !internalLink || rand()<retain+0.61*pattern.retain {
                        propose(b,a,kind)
                    }
                }
            }
        }
        // Lay later radial cuts before walking faces, so the remnant
        // triangles are actual blocks with their own street addresses.
        if id=="boulevard_cuts" || id=="survey_grid" {
            let avenue = id=="boulevard_cuts"
            for j in 0..<m {
                for i in 0..<n where occupied(i,j) && !crescents.contains(SIMD2(i,j)) {
                    let x = i-n/2, y = j-m/2
                    if x==y { propose(corner(i,j),corner(i+1,j+1),avenue ? .avenue:.distributor) }
                    if avenue && x == -y-1 { propose(corner(i+1,j),corner(i,j+1),.avenue) }
                }
            }
        }
        // A rounded corner joining two distributors is still part of
        // their route. Keep the full approach through the bend, even
        // where the adjoining fields would turn a local into a farm lane.
        let distributors = Set(planned.filter { $0.form.tier == .collector }.flatMap { [$0.a,$0.b] })
        for (a,control,b) in bends {
            let form:RoadForm = distributors.contains(a) && distributors.contains(b) ? .distributor:.street
            var last = a
            for i in 1...9 {
                let t = Double(i)/9
                let v = i==9 ? b:lerp(lerp(a,control,t),lerp(control,b,t),t)
                propose(last,v,form)
                last = v
            }
        }
        if !validGeometry(planned,site:s) && !safe {
            state = saved
            return survey(base,strength:strength==1 ? 0.42:0)
        }
        planned = consolidateBlocks(planned,site:s,seed:planSeed,formal:formal)
        let offsetRate = (formal ? 0.085:0.17) + 0.31*pattern.offset
        let split = staggered(planned,offsetRate,s.center,planSeed)
        if validGeometry(split,site:s) { planned = split }
        if map.cruise?.procedural == true {
            let gates:Set<Point> = [corner(0,m/2),corner(n,m/2),corner(n/2,0),corner(n/2,m)]
            let turns = Self.roundElbows(planned,fixed:gates)
            if turns.count>planned.count && validGeometry(turns,site:s) { planned = turns }
        }
        map.restoreRelief(s,streets:planned)
        let firstArc = planned.count
        let titles = planned
        var circles = [BoulevardCircle]()
        if id=="boulevard_cuts" {
            for i in [n/2-4,n/2,n/2+4] {
                if let circle = BoulevardCircle.insert(at:corner(i,i),streets:&planned,site:s) {
                    plaza(circle)
                    circles.append(circle)
                }
            }
        }
        for (i,e) in planned.enumerated() { road(e.a,e.b,e.form,circle:i>=firstArc) }
        // Street routing follows the new ring. Earlier land titles retain
        // their original frontages and are checked against its footprint.
        var boundaries = Array(roads[firstStreet...].prefix(firstArc))
        if !circles.isEmpty {
            for i in boundaries.indices {
                boundaries[i] = RoadEdge(a:titles[i].a,b:titles[i].b,form:boundaries[i].form)
            }
        }
        let network = StreetNetwork(boundaries,hubs:district.hubs.map { s.center+$0 })
        subdivide(network,circles:circles)
        if id=="station_chain" {
            let a = corner(0,m/2), b = corner(n,m/2)
            line(a,b,10.6,s.y+7.32,s.y+7.32,iron,6,1.4)
            for k in [-2.4,2.4] {
                line(a+Point(0,k),b+Point(0,k),4.71,s.y+8.77,s.y+8.77,0x63605c,7)
            }
            for i in 0..<n {
                for t in [0.25,0.75] {
                    part("block",lerp(corner(i,m/2),corner(i+1,m/2),t),s.y,3,7.46,3,light)
                }
            }
            for i in [4,12,20] {
                let q = corner(i,m/2)
                localStops.append(q)
                for k in [-11.0,11] {
                    let p = q+Point(0,k), base = foundation(p,0,98,11).low
                    part("block",p,base,98,s.y+9.2-base,11,0x727676,14)
                }
                part("trainhall",q,s.y+9.2,127,13,35,0xadc9ca)
            }
        } else if id=="stitched_grids" || id=="terraced_towers" {
            var promenade = [Point]()
            for i in 1..<n {
                guard let a = (0...m).reversed().map({corner(i,$0)}).first(where:{links[$0] != nil}) else { continue }
                let z = id=="stitched_grids" ? 820.0:555
                let b = Point(a.x,s.z+z+12*sin(Double(i)))
                promenade.append(b)
                // Only the older beach approaches reach the strand. Break
                // up long walks with windbreaks and small clumps of shade.
                if i==1 || i==n-1 || i%3==1 || links[a]!.count>=4 {
                    let elbow = lerp(a,b,0.54)+Point(21*sin(Double(i)+phase),0)
                    for (u,v) in [(a,elbow),(elbow,b)] {
                        fittedStrip(u,v,3.6,0.27,light,6)
                    }
                    if b.y-a.y>95 {
                        for _ in 0..<32 {
                            let p = elbow+Point(12+rand()*27,rand()*47-21)
                            tree(p,6+9*rand())
                        }
                    }
                }
                if i%2==0 { part("bench",b,s.elevation(b)+0.4,2,1,0.7,linen,0,1) }
            }
            for (a,b) in zip(promenade,promenade.dropFirst()) {
                fittedStrip(a,b,6,0.3,light,6,1)
                for k in 1...6 { tree(lerp(a,b,Double(k)/7)-Point(0,5),9+rand()*6) }
            }
        }
        if !["islands","snow","desert","coast","wetland"].contains(s.geo) && !steep {
            // Stay clear of the four through routes and the active coastline.
            let reach = s.geo=="plains" ? 910.0:365
            for k in [-1,1] {
                if k==1 && ["coast","beach","wetland","estuary"].contains(s.geo) { continue }
                for sign in [-1,1] {
                    let x = n/2+sign*2
                    let y = m/2+sign*2
                    func outer(_ u: Int,_ vertical: Bool) -> Point? {
                        let end = vertical ? m:n
                        for r in 0...end {
                            let j = k<0 ? r:end-r
                            let p = vertical ? corner(u,j):corner(j,u)
                            if links[p] != nil { return p }
                        }
                        return nil
                    }
                    if let a = outer(x,true),let b = outer(x+2*sign,true) {
                        outskirts(a,b,Point(0,Double(k)),reach)
                    }
                    if let a = outer(y,false),let b = outer(y+2*sign,false) {
                        outskirts(a,b,Point(Double(k),0),reach)
                    }
                }
            }
        }
        if s.geo=="wetland" {
            var reserve = Clearing()
            for edge in roads[firstStreet...] {
                let n = Int(ceil(simd_distance(edge.a,edge.b)/18))
                for j in 0...n { reserve.reserve(lerp(edge.a,edge.b,Double(j)/Double(n)),77) }
            }
            for plot in addresses[firstPlot...] { reserve.reserve(plot.point,92) }
            for lot in self.pending where lot.lot.site==s.i { reserve.reserve(lot.center,92) }
            for cell in used {
                reserve.reserve((corner(cell.x,cell.y)+corner(cell.x+1,cell.y+1))/2,95)
            }
            // The town stands on a dry shelf. Preserve the approach levees
            // while carving inlets, so the decks can climb from their streets.
            let gates = map.cruise == nil ?
                [(corner(n/2,0),Point(0,-1)),(corner(n/2,m),Point(0,1))] :
                [(corner(0,m/2),Point(-1,0)),(corner(n,m/2),Point(1,0))]
            for (gate,direction) in gates {
                // Match the complete 330 m approach modelled by
                // restoreMarsh, including the last 30 m before its toe.
                for j in 0...15 { reserve.reserve(gate+direction*Double(j*22),86) }
            }
            map.restoreMarsh(s,reserve,gates)
        }
        return Gates(west:corner(0,m/2),east:corner(n,m/2),north:corner(n/2,0),south:corner(n/2,m))
    }

    private func town() throws -> Gates {
        let gates: Gates
        switch id {
        case "survey_grid":
            let n = 8+2*Int(3.5*profile.mass)
            gates = survey(Survey(n,n+2,132+24*rand(),86+12*rand()))
        case "basin_corridors": gates = survey(Survey(22,12,147,126))
        case "courtyard_blocks": gates = survey(Survey(14,12,120,116))
        case "station_chain": gates = survey(Survey(24,12,123,107))
        case "hillside_steps": gates = ribbon(1090,465)
        case "high_streets": gates = ribbon(1470,490)
        case "boulevard_cuts": gates = survey(Survey(14,14,143,132))
        case "lane_grid": gates = survey(Survey(16,12,130+7*rand(),98))
        case "garden_estates": gates = survey(Survey(12,8,208,196))
        case "stitched_grids": gates = survey(Survey(18,10,132,101))
        case "terraced_towers": gates = survey(Survey(16,10,151,96))
        case "harbour_fingers":
            let west = ribbon(440,316,-810), east = ribbon(440,316,810)
            for (a,k) in [(west.east,-1.0),(east.west,1.0)] {
                let dock = s.center+Point(k*95,0), hall = s.center+Point(k*128,0)
                let access = s.center+Point(k*266,0)
                line(a,access,12,8.21,8.21,asphalt,5,1)
                line(access,hall,12,8.21,-0.78,asphalt,5,1)
                line(hall,dock,17,-2.68,-2.68,light,6,1.9)
                part("block",hall,-0.77,24,5,15,0x588292,14)
                part("trainhall",hall,4.22,29,3,21,linen)
            }
            links[west.east,default:[]].insert(east.west)
            links[east.west,default:[]].insert(west.east)
            gates = west
        default: throw WorldError.invalidScene
        }
        var visited = Set<Point>(), queue = [gates.west]
        while let p = queue.popLast() {
            if visited.insert(p).inserted { queue.append(contentsOf:links[p] ?? []) }
        }
        guard visited.count==links.count, links.values.allSatisfy({$0.count>=2}),
              [gates.north,gates.east,gates.south].allSatisfy({visited.contains($0)})
        else { throw WorldError.invalidScene }
        if id=="survey_grid" || snow {
            for j in 0..<4 {
                let y = (j%2==0 ? 1.0 : -1)*(s.d+140+Double(j/2)*306)
                for k in -94...94 where rand()>0.1 {
                    tree(s.center+Point(Double(k)*15,y),8+7*rand())
                }
            }
        }
        for i in 0..<950 {
            let u = (rand()-0.5)*5570, v = (rand()-0.5)*5290
            if abs(u)<s.w+50 && abs(v)<s.d+60 { continue }
            let p = s.center+Point(u,v), h = map.ground(p)
            if h > -2.95 && h<3 && (s.geo=="wetland" || s.geo=="estuary") {
                part("reeds",p,h-0.47,9,3.3,8,0x939849,9,1,rand() * .pi)
            }
            if h<0.1 || (sand && i%13 != 0) || (s.geo=="plains" && i%4 != 0) { continue }
            for j in 0..<4 { tree(p+Point(rand()*48,rand()*43),8+12*rand(),j==0 ? 0:1) }
        }
        return gates
    }

    private var validGrades = true
    private var reservation = RoadReserve()
    private var reserved = 0
    private var turnoffs = [(point:Point,normal:Point,level:Double)]()
    private var junctionHeights = [Point:Double]()

    /// A port or border link can share an approach with an existing
    /// road when an independent route would cross or duplicate it.
    private func branch(to end: Point) throws {
        let choices = turnoffs.filter {
            simd_distance_squared($0.point,end)>360*360
        }.sorted { simd_distance_squared($0.point,end)<simd_distance_squared($1.point,end) }
        var attempted = [Point]()
        for node in choices {
            let p = node.point
            if attempted.contains(where:{simd_distance_squared(p,$0)<700*700}) { continue }
            let side = simd_dot(node.normal,end-p)>0 ? node.normal:-node.normal
            outward[p] = side
            junctionHeights[p] = node.level
            if (try? connect(p,end)) != nil { return }
            outward.removeValue(forKey:p)
            junctionHeights.removeValue(forKey:p)
            attempted.append(p)
            if attempted.count==12 { break }
        }
        throw WorldError.invalidScene
    }

    private func connect(_ start: Point,_ end: Point,express: Bool = false,
                         alternatives: [(Point,Point)] = [], sideGates:[Point:[Point]] = [:]) throws {
        for e in roads[reserved...] { reservation.add(e.a,e.b) }
        reserved = roads.count
        let planner = RoutePlanner(creeks:map.creeks,reserve:reservation,
                                   limit:map.cruise==nil ? 27648:CruiseColumn.width/2,waterLevel:map.waterLevel,ground:map.ground)
        func junction(_ p: Point) -> Double {
            if let h = junctionHeights[p] { return h }
            if map.cruise==nil && outward[p]==nil { return 0.169 }
            let datum = map.ground(p)+0.24
            if map.cruise?.procedural == true && max(abs(p.x),abs(p.y))>=CruiseColumn.width/2 {
                return max(datum,map.crossingDatum(p))
            }
            return datum
        }
        func exit(_ p: Point) -> Point {
            if let direction = outward[p] { return direction }
            if map.cruise != nil && abs(p.y)>=CruiseColumn.width/2 { return Point(0,p.y>0 ? -1:1) }
            let east = p.x<0 ? -1.0:1.0
            return Point(map.cruise==nil ? east:-east,0)
        }
        // Price alternative approaches at existing town junctions. A lake
        // between two gates need not divide the towns they serve.
        var selected: Route?
        for (a,b) in [(start,end)]+alternatives {
            if simd_distance(a,b)>=(selected?.cost ?? .infinity) { continue }
            guard let option = planner.route(a,b,start:junction(a),end:junction(b),
                                             depart:exit(a),arrive:exit(b)) else { continue }
            if option.cost<(selected?.cost ?? .infinity) { selected = option }
        }
        // A fixed outward bearing can force a bridge across a bay and
        // back before the road has even cleared the town. A turn *inside*
        // town can instead use existing streets. Reprice only the two
        // adjacent gates on each affected shore, retaining the same town,
        // outer passes, grades, structure prices and occupied corridors.
        if !sideGates.isEmpty, let initial = selected {
            let a = initial.samples.first!.point, b = initial.samples.last!.point
            let originalDeck = initial.waterLength()
            var price = initial.cost
            func offer(_ p:Point,_ q:Point) {
                // Allow for extra travel on the established street network.
                // Do not favour a different gate solely to cut road length.
                let transfer = simd_distance(a,p)+simd_distance(b,q)
                guard simd_distance(p,q)+transfer<price,
                      let option = planner.route(p,q,start:junction(p),end:junction(q),
                                                 depart:exit(p),arrive:exit(q)),
                      option.cost+transfer<price, option.waterLength()<originalDeck else { return }
                selected = option
                price = option.cost+transfer
            }
            if initial.waterLength(to:1800)>90 {
                for gate in sideGates[a] ?? [] { offer(gate,b) }
            }
            if initial.waterLength(from:initial.length-1800)>90 {
                for gate in sideGates[b] ?? [] { offer(a,gate) }
            }
        }
        // If the first crossing begins near a gate, compare nearby
        // bearings on the same approach. A few degrees can avoid a long
        // diagonal bridge. Keep the grade, deck and right-of-way checks.
        if map.cruise == nil, let initial = selected,
           let crossing = initial.samples.first(where: { $0.water }), crossing.distance < 900 {
            let a = initial.samples.first!.point, b = initial.samples.last!.point
            let tangent = exit(a), normal = Point(-tangent.y,tangent.x)
            for bias in [-0.24,-0.12,0.12,0.24] {
                let bearing = simd_normalize(tangent+bias*normal)
                if let option = planner.route(a,b,start:junction(a),end:junction(b),
                                              depart:bearing,arrive:exit(b)),
                   option.cost < selected!.cost { selected = option }
            }
        }
        guard let route = selected else { throw WorldError.invalidScene }
        let a = route.samples.first!.point, b = route.samples.last!.point
        let samples = route.samples
        let n = samples.count-1
        for i in 1...n {
            let first = samples[i-1], last = samples[i]
            let u = first.point, v = last.point, y = first.level, end = last.level
            let angle = atan2(v.y-u.y,v.x-u.x)
            let from = map.cruise != nil && outward[a]==nil ? route.length:first.distance
            let to = map.cruise != nil && outward[b]==nil ? route.length:route.length-last.distance
            let run = min(from,to)
            if last.water || last.creek { waterSpans += 1 }
            // On flat urban ground an old county route becomes a public
            // avenue. Keep grade-separated bridges and cuttings protected.
            let avenue = map.cruise.map {
                run>=350 && !express && !last.water && !first.water && !last.creek && !first.creek &&
                abs(y-first.ground)<1.1 && abs(end-last.ground)<1.1 &&
                $0.metro.sample((u+v)/2+$0.origin,elevation:first.ground).density>0.26
            } ?? false
            let form: RoadForm
            if avenue { form = .avenue }
            else if run<104 { form = .distributor }
            else if express && run>670 { form = .expressway }
            else if express || run<350 { form = .divided }
            else { form = .country }
            let width = form.width
            if map.cruise != nil && run>480 && form != .expressway &&
                !first.creek && !last.creek && !first.water && !last.water &&
                first.ground>1 && abs(y-first.ground)<1 && i%5==0 {
                turnoffs.append((u,Point(-sin(angle),cos(angle)),y))
            }
            roads.append(.init(a:u,b:v,form:form,boulevard:avenue,levels:Point(y,end)))
            if first.ground>y+4 && last.ground>end+4 { continue }
            if (first.ground>y+4) != (last.ground>end+4) {
                let p = (u+v)/2
                part("block",p,(y+end)/2,width+4.7,7.8,3.6,0x85847c,6,0,angle + .pi/2)
                part("block",p,(y+end)/2,width+1.1,6.1,3.9,0x27282b,0,0,angle + .pi/2)
            }
            crossings.road(u,v,y,end,width)
            if avenue {
                line(u,v,width+8,y-1.66,end-1.66,0xb0aa9e,6,1.64,1.8)
                // In a procedural city the later street survey owns
                // these trees, once the exact cross streets are known.
                if map.cruise?.procedural != true {
                    let side = Point(-sin(angle),cos(angle))*9.5
                    for sign in [-1.0,1.0] {
                        let p = (u+v)/2+side*sign
                        part("crown",p,(y+end)/2-0.2,8,11,8,i%2==0 ? 0x516831:0x385735,9,0,angle)
                    }
                }
            } else {
                line(u,v,width+2.2,y-1.66,end-1.66,0x8e8e80,6,1.64,1.8)
            }
            line(u,v,width,y,end,asphalt,form.material,0,1.57)
            if form == .divided || form == .expressway {
                line(u,v,form == .expressway ? 3.9:2.2,y,end,0x707b50,4,0.24,1.4)
            }
            if y-first.ground>5 && i%3==1 && !first.creek && !last.creek {
                let low = max(-5,first.ground-2)
                part("block",u,low,3.1,y-low-0.7,5,light,6,0,angle)
            }
        }
    }

    /// Populate the outer side of the last street only after farm loops,
    /// regional approaches and their grades are known. Leave room around
    /// each gateway and taper the housing into woodlots and shelter belts.
    private func outerFrontage(_ clear: inout Clearing) {
        let saved = state
        defer { state = saved }
        for (site,edges) in outskirtsEdges {
            s = site
            let industrial = addresses.filter { $0.site==site.i && $0.use == .industry }
            for e in edges where e.form.tier.frontage {
                state = planKey(e.a,planKey(e.b,planSeed))
                let side = Frontage(e)
                let n = Int(side.length/32)
                if n==0 { continue }
                let angle = atan2(side.axis.y,side.axis.x)+Double.pi
                for i in 0..<n {
                    let gate = lerp(e.a,e.b,(Double(i)+0.46+0.18*(rand()-0.5))/Double(n))
                    let p = gate+side.normal*(24+rand()*10)
                    let drift = map.noise(p.x/233,p.y/217)
                    if clear.contains(p) || map.isWet(p) || map.ground(p)<1 || abs(map.ground(p)-s.elevation(p))>0.04 { continue }
                    let shore = (s.geo=="coast" || s.geo=="beach") && side.normal.y>0.42
                    let rate = 0.17+0.26*profile.mass+drift*0.47
                    if !shore && rand()<rate && !industrial.contains(where:{simd_distance($0.point,p)<80}) &&
                        !clear.contains(p+side.axis*8) && !clear.contains(p-side.axis*8) &&
                        !clear.contains(p+side.normal*9) && !clear.contains(p-side.normal*10) {
                        frontageRoad = e.form
                        fabric = .village
                        let w = 10+rand()*4, d = 10+rand()*3
                        house(p,angle,w,d,rand()<0.52 ? 2:1,rand()<0.62 ? "gable":"hip")
                        fittedStrip(gate+side.normal*(e.form.width/2),p,2.9,0.16,light,6)
                        clear.reserve(p,13)
                    }
                    if sand && rand()<0.87 { continue }
                    let reach = 27+72*rand()
                    for j in 0..<Int(6+14*rand()) {
                        let q = p+side.normal*(reach*rand())+side.axis*((rand()-0.5)*43)
                        if !clear.contains(q) && rand()<0.7-drift*0.34 { tree(q,6+rand()*12,j%4==0 ? 1:0) }
                    }
                }
            }
        }
    }

    // Site earthworks (especially marsh restoration) must be complete
    // before setting station levels. Reuse the surveyed lots and ownership
    // IDs, then capitalize the walk to a station only on redevelopable land.
    private func buildRail(to bytes:inout Data,directory d:inout Directory) {
        for edge in roads where !edge.boulevard && simd_distance(edge.a,edge.b)>23 {
            crossings.road(edge.a,edge.b,map.ground(edge.a),map.ground(edge.b),edge.form.width)
        }
        for (a,b) in portGround.lanes { crossings.road(a,b,0.2,0.2,7) }
        railway = RegionalRail(map:map,roads:crossings,plots:pending,parks:publicSpaces + facilities.map(\.pad),
                               occupied:addresses,port:portGround,streets:roads,localStops:localStops)
        let saved = s
        if !pendingPavement.isEmpty {
            let paved = StationStreets.paving(roads,landings:railway.approaches.map { $0.route.samples.last!.point })
            let feeders = pendingPavement.filter { roads[$0.0].form.width<6 && paved.contains($0.0) }
            for (i,_) in feeders {
                let edge = roads[i]
                roads[i] = RoadEdge(a:edge.a,b:edge.b,form:.distributor)
            }
            // A farm lane promoted to station duty was not a collector
            // at parcel survey time. Round its isolated bends, protecting
            // existing junctions and the surveyed station landings.
            if feeders.count>=2 {
                let indices = Set(feeders.map { $0.0 })
                var fixed = Set<Point>()
                for (i,e) in roads.enumerated() where !indices.contains(i) {
                    fixed.insert(e.a)
                    fixed.insert(e.b)
                }
                let entries = railway.approaches.map { $0.route.samples.last!.point }
                for (i,_) in feeders {
                    for p in [roads[i].a,roads[i].b] where entries.contains(where:{ simd_distance($0,p)<42 }) {
                        fixed.insert(p)
                    }
                }
                let groups = Dictionary(grouping:feeders,by:{ $0.1.i })
                for key in groups.keys.sorted() {
                    let group = groups[key]!, site = group[0].1
                    let turns = Self.roundElbows(group.map { roads[$0.0] },fixed:fixed)
                    guard turns.count>group.count,validGeometry(turns,site:site) else { continue }
                    for (i,pair) in group.enumerated() { roads[pair.0] = turns[i] }
                    for turn in turns.dropFirst(group.count) {
                        pendingPavement.append((roads.count,site))
                        roads.append(turn)
                        streets += 1
                    }
                }
            }
            var ends = [Point:StreetEnd]()
            for e in roads where !e.boulevard && e.a != e.b {
                let axis = simd_normalize(e.b-e.a)
                ends[e.a,default:StreetEnd()].add(axis,e.form.width)
                ends[e.b,default:StreetEnd()].add(-axis,e.form.width)
            }
            for (i,site) in pendingPavement {
                s = site
                let e = roads[i]
                pavement(e.a,e.b,e.form,ends:ends)
            }
            pendingPavement.removeAll()
        }
        for var plan in pending {
            s = map.sites[plan.lot.site]
            let reach = railway.access.strength(plan.lot.door)
            plan.addStationFloors(reach,limit:profile.limit)
            if map.cruise?.procedural != false { buildingsByLot.append(plan) }
            occupy(plan)
        }
        pending.removeAll()
        s = saved
        d.regionalRail = railway
        railway.emit(map:map,crossings:crossings,bytes:&bytes,directory:&d)
    }

    private func banks() -> Clearing {
        var rightOfWay = railway.land
        for edge in roads {
            let n = Int(ceil(simd_distance(edge.a,edge.b)/10))
            for i in 0...n {
                rightOfWay.reserve(lerp(edge.a,edge.b,Double(i)/Double(n)),edge.form.width/2+3)
            }
        }
        for address in addresses { rightOfWay.reserve(address.point,14) }
        for site in publicSpaces + facilities.map(\.pad) {
            for x in stride(from:-site.width/2,through:site.width/2,by:12) {
                for z in stride(from:-site.depth/2,through:site.depth/2,by:12) {
                    rightOfWay.reserve(site.point(x,z),13)
                }
            }
        }
        var clear = rightOfWay
        for creek in map.creeks {
            s = map.sites[creek.site]
            let count = Int(ceil(creek.length/9))
            for i in 0..<count {
                let x = Double(i)*creek.length/Double(count), next = Double(i+1)*creek.length/Double(count)
                let a = creek.point(x), b = creek.point(next), y = creek.level(x), end = creek.level(next)
                let w = (creek.halfWidth(x)+creek.halfWidth(next))/2
                let delta = b-a, norm = simd_normalize(Point(-delta.y,delta.x))
                clear.reserve(a,w+6)
                // The grass mat lies just over the recessed bed, with raised
                // margins of reeds, alder, willow and patches of bare gravel.
                line(a,b,w*2+17+5*sin(x/28),y-0.19,end-0.19,0x667c42,37,0,4.8)
                line(a,b,w*2+3,y-0.09,end-0.09,0xa69a73,37,0,3.1)
                line(a,b,w*2,y,end,0x327583,36,0,1.6+0.26*w)
                for k in [-1.0,1] {
                    let p = a+norm*k*(w+2.3+rand()*4)
                    if rightOfWay.contains(p) || y < -2.3 { continue }
                    if rand()<0.78 { part("reeds",p,y-0.27,6+rand()*4,1.3+rand()*1.7,5,0x859249,9,1,rand()*6.28) }
                    if rand()<0.49 {
                        let q = a+norm*k*(w+6+rand()*12)
                        if !rightOfWay.contains(q) {
                            let h = 4+rand()*12
                            part("crown",q,map.ground(q)-0.4,h*0.85,h,h*0.83,color([0x446532,0x779445,0x496129,0x668440]),9,0,rand()*6.28)
                        }
                    }
                    if rand()<0.3 { part("crown",p,y-0.58,3.5,2.2,4.7,0x687f34,9,1,rand()*6.28) }
                }
            }
        }
        return clear
    }

    private func flush(to bytes: inout Data,directory d: inout Directory) throws {
        guard validGrades else { throw WorldError.invalidScene }
        var neighbours = BuiltFrontage(facilities)
        for a in addresses where a.use != .industry && a.use != .farm && a.use != .civic {
            neighbours.record(a.point,floors:a.floors,home:a.use == .detached,town:a.site)
        }
        for i in facilities.indices {
            facilities[i].adapt(to:neighbours)
            let site = facilities[i]
            let stop = map.sites[site.pad.town!]
            site.emit(to:&amenities,ground:stop.elevation)
        }
        d.facilities += facilities
        for site in publicSpaces {
            let stop = map.sites[site.town!]
            site.emit(to:&amenities,ground:{ stop.elevation($0) },blocked:{ _ in false })
        }
        d.publicSpaces += publicSpaces
        amenities.write(to:&bytes,directory:&d)
        amenities = CivicBatch()
        for tile in order {
            guard var values = batches[tile], d.meshes[tile.mesh] != nil else { throw WorldError.invalidScene }
            // Some shelter belts and woodlots predate the survey.
            if ["crown","spruce","fanpalm","reeds"].contains(tile.mesh) {
                var write = 0
                for start in stride(from:0,to:values.count,by:16) {
                    let p = Point(Double(values[start]),Double(values[start+2]))
                    if railway.near(p) || (map.hydrology != nil && map.isWet(p)) { continue }
                    if write != start { for i in 0..<16 { values[write+i] = values[start+i] } }
                    write += 16
                }
                if write==0 { continue }
                values.removeLast(values.count-write)
            }
            d.draws.append(.init(x:Float(tile.i*1024+512),z:Float(tile.j*1024+512),mesh:tile.mesh,
                                 level:tile.level,offset:bytes.store(values),count:values.count/16,global:false))
        }
    }

    // An arrivals / departures fork connects the public ring to the
    // nearest suitable distributor. The fence stays clear of through routes.
    private func airportAccess(_ towns: [Gates]) throws {
        guard let field = map.airport else { return }
        let shore = field.halfSize.y + (field.reclamation?.bridgeLength ?? 0)
        if let island = field.reclamation {
            // Airfield draws the deck. Keep its actual ramp joints in the
            // road graph so that route validation reaches the island itself.
            let bridge = AirportBridge(length:island.bridgeLength)
            for (a,b) in zip(bridge.joints,bridge.joints.dropFirst()) where a<b {
                let levels = Point(bridge.level(a),bridge.level(b))+field.elevation
                roads.append(.init(a:field.world(Point(0,field.halfSize.y+a)),
                                   b:field.world(Point(0,field.halfSize.y+b)),form:.distributor,levels:levels))
            }
        }
        let entry = field.world(Point(0,shore+90))
        outward[entry] = simd_normalize(entry-field.center)
        var options = [Point]()
        for g in towns {
            outward[g.north] = Point(0,-1)
            outward[g.south] = Point(0,1)
            options += [g.north,g.south,g.east,g.west]
        }
        options.sort { simd_distance_squared(entry,$0)<simd_distance_squared(entry,$1) }
        var linked = false
        for destination in options {
            if (try? connect(entry,destination)) != nil { linked = true; break }
        }
        if !linked { try branch(to:entry) }
        for x in [-42.0,42.0] {
            let via = field.world(Point(x,shore+45))
            for (a,b) in [(entry,via),(via,field.mainland)] {
                roads.append(.init(a:a,b:b,form:.distributor))
                // On reclaimed sites the detailed fork continues the
                // paired bridge carriageways up to this same junction.
                if field.reclamation == nil {
                    line(a,b,11,field.elevation+0.25,field.elevation+0.25,asphalt,30,0,6)
                }
            }
        }
    }

    @discardableResult
    func corridor(_ region: CruiseColumn,to bytes: inout Data,directory d: inout Directory) throws -> Clearing {
        var previous = region.roadWest
        var sideGates = [Point:[Point]]()
        var towns = [Gates]()
        for site in map.activeSites {
            s = site
            state = region.seed ^ UInt32(site.i*21859)
            links.removeAll(keepingCapacity:true)
            let gates = try town()
            for gate in [gates.west,gates.east,gates.north,gates.south] { map.protectApproach(gate) }
            towns.append(gates)
            outward[gates.west] = Point(-1,0)
            outward[gates.east] = Point(1,0)
            if region.procedural {
                outward[gates.north] = Point(0,-1)
                outward[gates.south] = Point(0,1)
                for p in [gates.east,gates.west] { sideGates[p] = [gates.north,gates.south] }
                for p in [gates.north,gates.south] { sideGates[p] = [gates.east,gates.west] }
            }
            if let previous { try connect(previous,gates.west,sideGates:sideGates) }
            previous = gates.east
        }
        if let previous, let east = region.roadEast { try connect(previous,east,sideGates:sideGates) }
        if towns.isEmpty && region.procedural && (region.roadWest != nil || region.roadEast != nil ||
            region.northPass != nil || region.southPass != nil) { throw WorldError.invalidScene }
        try airportAccess(towns)
        for (pass,sign) in [(region.northPass,-1.0),(region.southPass,1.0)] {
            guard let pass else { continue }
            var choices = towns.map { sign<0 ? $0.north:$0.south }
            for gate in choices { outward[gate] = Point(0,sign) }
            choices.sort { simd_distance_squared($0,pass)<simd_distance_squared($1,pass) }
            do { try connect(choices[0],pass,alternatives:choices.dropFirst().map { ($0,pass) },sideGates:sideGates) }
            catch WorldError.invalidScene { try branch(to:pass) }
        }
        buildRail(to:&bytes,directory:&d)
        for parcel in fringe { growFringe(parcel) }
        var clear = banks()
        outerFrontage(&clear)
        marshPlanting(clear)
        try flush(to:&bytes,directory:&d)
        // The sea belongs to the whole square, independent of cluster culling.
        let size = Float(CruiseColumn.width)
        let water: [Float] = [0,-3.18,0,0,size,1,size,10,0.204,0.38,0.424,0,0,0,0,0]
        d.draws.append(.init(x:0,z:0,mesh:"surface",level:0,offset:bytes.store(water),count:1,global:true))
        return clear
    }

    func generate(to bytes: inout Data,directory d: inout Directory) throws {
        if let port = d.development {
            guard port.version==1, port.roads.allSatisfy({ simd_distance($0.a,$0.b)>0.1 }) else {
                throw WorldError.invalidScene
            }
            portSeed = port.seed
            district = DistrictPlan(s,profile,s.w,s.d,map.phase,0)
            let portNetwork = StreetNetwork(port.roads.map(\.edge),hubs:port.hubs)
            let blocks = Dictionary(grouping:port.blocks,by:{$0.roads.sorted()})
            guard subdivide(portNetwork,port:blocks)==port.blocks.count else { throw WorldError.invalidScene }
            d.development = nil
        }
        var towns = [Gates]()
        for site in map.sites.dropFirst() {
            s = site
            state = map.seed ^ UInt32(site.i*21859)
            links.removeAll(keepingCapacity:true)
            towns.append(try town())
        }
        func port(_ i: Int) -> Point { Point(d.gates[i][0],d.gates[i][1]) }
        for g in towns {
            outward[g.east] = Point(1,0)
            outward[g.west] = Point(-1,0)
            outward[g.north] = Point(0,-1)
            outward[g.south] = Point(0,1)
        }
        try connect(port(0),towns[0].east)
        try connect(port(1),towns[11].north,alternatives:[(port(1),towns[11].east)])
        try connect(port(2),towns[6].west,express:true)
        for i in 0..<9 {
            let p = towns[i], q = towns[i+1]
            switch i {
            case 0: try connect(p.west,q.south,alternatives:[(p.west,q.east)])
            case 1: try connect(p.north,q.south)
            case 5: try connect(p.east,q.north)
            case 2: try connect(p.east,q.west,express:true,alternatives:[
                (p.north,q.west),(p.east,q.south),(p.north,q.south)])
            case 6: try connect(p.south,q.north,express:true,alternatives:[
                (p.south,q.west),(p.east,q.north),(p.east,q.west)])
            case 7: try connect(p.south,q.north,express:true)
            case 8: try connect(p.west,q.east)
            default: try connect(p.east,q.west)
            }
        }
        try airportAccess(towns)
        buildRail(to:&bytes,directory:&d)
        for parcel in fringe { growFringe(parcel) }
        var clear = banks()
        outerFrontage(&clear)
        let savedState = state
        floodplain(clear)
        marshPlanting(clear)
        state = savedState
        forestCount = Woodlands.plant(map:map,clear:clear,to:&bytes,directory:&d)
        try flush(to:&bytes,directory:&d)
        func motion(_ name: String,_ size: SIMD3<Float>,_ tint: Int,_ period: Double,_ count: Int,
                    _ transform: (Double)->(Point,Double,Double)) {
            var data = [Float]()
            for j in 0..<count {
                let (p,y,yaw) = transform(Double(j)/Double(count))
                data += [Float(p.x),Float(y),Float(p.y),Float(yaw)]
            }
            d.tracks.append(.init(mesh:name,tint:tint,offset:bytes.store(data),count:count,
                                  w:size.x,h:size.y,d:size.z,period:Float(period)))
        }
        let island = map.sites[11], station = map.sites[4]
        motion("ferry",SIMD3(1,1,1),0xd58023,2 * .pi/0.071,360) { t in
            (island.center-Point(75*cos(t*2 * .pi),0),-3.18,.pi/2)
        }
        for k in -3...3 {
            motion("railcar",SIMD3(3.17,3.8,19.74),0x276471,2 * .pi/0.021,720) { t in
                let x = Double(k)*20.1-1357.92*cos(t*2 * .pi)
                return (station.center+Point(x,2.4),station.y+8.82,.pi/2)
            }
        }
        for (a,b,site,lift,form,bus) in drives {
            let angle = atan2(b.x-a.x,a.y-b.y), phase = rand()
            let lane = form == .divided ? 4.1:1.72
            let size: SIMD3<Float> = bus ? SIMD3(2.55,3.1,10.8):SIMD3(1.9,1.54,4.49)
            let kph = Double(bus ? 30:form.speed)
            motion(bus ? "coach":"saloon",size,bus ? 0xe5a23d:color([0xdcd7bb,0x325676,0xa4432e]),simd_distance(a,b)*7.2/kph,96) { t in
                let f = t+phase-floor(t+phase), u = f<0.5 ? f*2:2-2*f
                let yaw = angle+(f<0.5 ? 0:Double.pi)
                let p = lerp(a,b,u)+Point(cos(yaw),sin(yaw))*lane
                return (p,site.elevation(p)+lift,yaw)
            }
        }
    }
}

private extension Settlements {
    // A valley road predates the neighbourhoods on either bank. Independently
    // subdivide each side and join each lane back to a *different* junction.
    func ribbon(_ half: Double,_ depth: Double,_ shift: Double = 0) -> Gates {
        district = DistrictPlan(s,profile,half,depth,rand()*6.28,shift)
        district.fitValley(ground:map.naturalGround)
        let island = s.geo=="islands"
        let n = Int((2*half/(island ? 51:66)).rounded())
        func spine(_ i: Int) -> Point { Point(Double(2*i-n)*half/Double(n),0) }
        func project(_ v: Point) -> Point {
            let z = district.valley(v.x)
            return s.center+Point(v.x+shift,v.y+z)
        }
        var network = [RoadEdge]()
        func lay(_ points: [Point],_ form: RoadForm) {
            for (a,b) in zip(points,points.dropFirst()) {
                let p = project(a), q = project(b)
                road(p,q,form)
                network.append(roads.last!)
            }
        }
        // A switchback can fold over the return lane after projection
        // through a steep bend. Omit the optional shortcut in that case.
        func clearRoute(_ path: [Point]) -> Bool {
            let points = path.map(project)
            func side(_ a: Point,_ b: Point,_ c: Point) -> Double {
                let u = b-a, v = c-a
                return u.x*v.y-v.x*u.y
            }
            var obstacles = network
            for (a,b) in zip(points,points.dropFirst()) {
                for e in obstacles where side(e.a,e.b,a)*side(e.a,e.b,b) < -0.00001 {
                    if side(a,b,e.a)*side(a,b,e.b) < -0.00001 { return false }
                }
                obstacles.append(.init(a:a,b:b,form:.lane))
            }
            return true
        }
        func rounded(_ points: [Point]) -> [Point] {
            var path = points
            for _ in 0..<2 {
                var next = [path[0]]
                for (a,b) in zip(path,path.dropFirst()) {
                    next.append(lerp(a,b,0.25))
                    next.append(lerp(a,b,0.75))
                }
                next.append(path.last!)
                path = next
            }
            return path
        }
        lay((0...n).map(spine),.distributor)
        var junctions = Set<Int>()
        for sign in [-1.0,1] {
            var previous: [Point]?
            var i = sign<0 ? 0:2
            let limit = sign<0 ? n-2:n
            while limit-i>=3 {
                var j = min(limit,i+3+Int(rand()*6))
                if limit-j<=3 { j = limit }
                if junctions.contains(j) && j<limit { j += 1 }
                let a = spine(i), b = spine(j), span = b.x-a.x
                let r = abs(a.x+b.x)/(2*half)
                let reach = sign*depth*(0.52+0.48*rand())*(1-0.38*r)
                let tilt = 0.08+0.34*rand()
                func p(_ t: Double,_ height: Double) -> Point {
                    Point(a.x+t*span,height*reach)
                }
                let crest = 0.22+0.56*rand()
                let lane = rounded([a,p(tilt*0.29,0.29),p(tilt*0.44,0.5+0.48*rand()),
                                    p(crest,1),p(0.79+0.16*rand(),0.46+rand()*0.52),p(0.97,0.28),b])
                let form: RoadForm = island || r>0.65 ? .lane:.street
                // A later hillside street often starts on the flank of
                // its older neighbour, leaving the main road uninterrupted.
                if let old = previous,rand()<0.63 {
                    let start = old[old.count-1-(rand()<0.5 ? 7:9)]
                    let knot = 6
                    let mid = lerp(start,lane[knot],0.46)+Point(0,sign*(rand()-0.42)*59)
                    let spur = rounded([start,mid,lane[knot]])+lane.dropFirst(knot+1)
                    if clearRoute(spur) {
                        lay(spur,form)
                    } else {
                        lay(lane,form)
                        junctions.insert(i)
                    }
                } else {
                    lay(lane,form)
                    junctions.insert(i)
                }
                if abs(reach)>205 && span>236 {
                    let fork = spine(i+(j-i)/2)
                    let l = lane[7], h = lane[lane.count-6]
                    let path: [Point]
                    if rand()<0.52 {
                        path = rounded([l,p(0.29,0.39),p(0.60,0.24+0.22*rand()),h])
                    } else {
                        let offset = i+(j-i)/2
                        path = rounded([fork,p(0.49,0.23),p(0.72,0.42),lane[13]])
                        junctions.insert(offset)
                    }
                    if clearRoute(path) { lay(path,.lane) }
                }
                previous = lane
                junctions.insert(j)
                i = j+1+Int(rand()*2)
                if junctions.contains(i) { i += 1 }
                if limit-i<3 && j<limit { i = limit-3 }
            }
        }
        map.restoreRelief(s,streets:network,shift:shift)
        ribbonLots(network)
        // Remnant groves fill the bends between lanes and continue into
        // pasture. The same clearance raster protects streets and homes.
        var clear = Clearing()
        for e in network {
            let count = Int(ceil(simd_distance(e.a,e.b)/10))
            for i in 0...count { clear.reserve(lerp(e.a,e.b,Double(i)/Double(count)),6) }
        }
        for home in addresses where home.site==s.i { clear.reserve(home.point,9) }
        for _ in 0..<Int(half*depth/3600) {
            let x = (rand()*2-1)*half*1.09
            let p = project(Point(x,(rand()*2-1)*depth*1.18))
            let scale = 15+rand()*66
            for i in 0..<Int(scale*0.58) {
                let q = p+Point(rand()-0.5,rand()-0.5)*scale*1.52
                if !clear.contains(q) { tree(q,6+rand()*14,i%3==0 ? 0:1) }
            }
        }
        let nodes = network.flatMap { [$0.a,$0.b] }
        return Gates(west:project(spine(0)),east:project(spine(n)),
                     north:nodes.min{$0.y<$1.y}!,south:nodes.max{$0.y<$1.y}!)
    }

    func ribbonLots(_ network: [RoadEdge],obstacles: [RoadEdge]? = nil,built: [(Point,Double)] = []) {
        // Use road tangents for orientation. Test the entire plot against
        // nearby bends, both legs of a junction and previously accepted lots.
        let access = StreetNetwork(network,hubs:district.hubs.map { s.center+$0 })
        var plots = built
        func free(_ p: Point,_ radius: Double) -> Bool {
            for (center,r) in plots where simd_distance_squared(p,center)<pow(r+radius,2) { return false }
            for edge in obstacles ?? network {
                let v = edge.b-edge.a
                let t = min(1,max(0,simd_dot(p-edge.a,v)/simd_length_squared(v)))
                if simd_distance_squared(p,edge.a+t*v)<pow(radius+edge.form.width/2+1.2,2) { return false }
            }
            return true
        }
        for edge in network {
            let main = edge.form.tier == .collector
            fabric = district.fabric(at:(edge.a+edge.b)/2)
            let spacing = fabric == .market ? 16.0:fabric == .village ? 28:21
            let run = simd_distance(edge.a,edge.b)
            let angle = atan2(edge.b.y-edge.a.y,edge.b.x-edge.a.x)
            frontageRoad = edge.form
            for sign in [-1.0,1] {
                let count = max(1,Int((run/(main ? spacing:spacing+3)).rounded()))
                for k in 0..<count {
                    let gate = lerp(edge.a,edge.b,(Double(k)+0.5)/Double(count))
                    let field = district.evaluate(gate)
                    let walk = access.distance(to:gate,along:edge)
                    let activity = 0.68*field.activity+0.32*exp(-walk/415)
                    let retained = fabric == .market && rand()<0.28
                    let shops = main && !retained && activity>0.37
                    let w = (shops ? 10.0:9.0)+rand()*4+(fabric == .redevelopment ? 4:0)
                    let d = (shops ? 13.0:10.0)+rand()*3
                    let radius = hypot(w,d)/2+0.6
                    let inset = radius+edge.form.width/2+2+(shops ? 0:rand()*6)
                    let p = offset(gate,angle,0,sign*inset)
                    let rate = (obstacles == nil ? 0.085:0.36)+0.94*field.cover+(main ? 0.16:0)
                    if rand()>rate {
                        if rand()<0.63 && free(p,4) { tree(p,7+rand()*8,0); plots.append((p,4)) }
                        continue
                    }
                    guard free(p,radius),abs(map.ground(p)-s.elevation(p))<0.5 else { continue }
                    plots.append((p,radius))
                    let style = shops ? "shop":retained ? "gable":activity>0.66 && rand()<0.65 ? "row":rand()<0.66 ? "gable":"hip"
                    let floors = retained ? 1+Int(rand()*2):shops ? Int(2+activity*(1+4*rand())):1+Int(1.5*rand()+activity)
                    let yaw = angle+(sign>0 ? .pi:0)
                    let yard = shops ? 0xb5a890:color([0x81925d,0x69814a,0x637448,0x958f5b])
                    // A shallow terrace steps into the hillside behind the lot.
                    groundPlate(p,w+2.5,d+3,yaw,yard,38,0.12)
                    house(p,yaw,w,d,floors,style)
                    let garden = offset(p,yaw,(rand()-0.5)*w,-d/2-6-rand()*5)
                    if rand()<0.85 && free(garden,2.8) {
                        tree(garden,7+rand()*9,0)
                        plots.append((garden,2.8))
                    }
                    let door = offset(p,angle,0,-sign*d/2)
                    let kerb = offset(gate,angle,0,sign*edge.form.width/2)
                    fittedStrip(door,kerb,shops ? 4:2.6,0.14,light,6)
                }
            }
        }
    }
}

private extension Settlements {
    func floodplain(_ clear: Clearing) {
        s = map.sites[0]
        state = map.seed ^ 0x613c38af
        var occupied = portGround.occupied
        func vacant(_ p: Point) -> Bool {
            abs(p.x)>810 && !occupied.contains(p) && !clear.contains(p) && map.ground(p) >= -0.14
        }
        // A final few homes, barns and hedges face the outward side of
        // existing lanes. An occupied opposite parcel rules out infill.
        for (a,b) in portGround.streets {
            let dir = simd_normalize(b-a)
            for side in [-1.0,1] {
                let out = Point(-dir.y,dir.x)*side
                let yaw = atan2(dir.y,dir.x)+(side>0 ? Double.pi:0)
                let n = max(1,Int(simd_distance(a,b)/50))
                for i in 0..<n {
                    let gate = lerp(a,b,(Double(i)+0.5)/Double(n))
                    let p = gate+out*(32+rand()*10)
                    guard vacant(p),vacant(p+dir*15),vacant(p-dir*15),vacant(gate+out*20) else { continue }
                    if rand()<0.30 {
                        homestead(gate,p,yaw,map.ground(p),rand()<0.32)
                        occupied.reserve(p,24)
                    } else if rand()<0.54 {
                        for j in -3...3 {
                            tree(gate+out*(9+2*rand())+dir*Double(j)*6,5+9*rand(),0)
                        }
                    }
                }
            }
        }

        // Use the same rotated land survey as the Metal crop material.
        // Break up the shelterbelts so the gaps read as pasture entrances.
        let angle = -0.188
        for i in -16...16 {
            for j in -25...25 {
                let a = offset(.zero,angle,Double(i)*288,Double(j)*181)
                let distance = simd_length(a)
                if distance<1240 || distance>4960 { continue }
                let fringe = fade(4940,2960,distance)
                for across in [true,false] where rand()<0.38*fringe {
                    let length = across ? 288.0:181.0
                    let start = rand()*0.51,end = min(1,start+0.21+rand()*0.72)
                    for t in stride(from:start*length,to:end*length,by:7.5) {
                        let bend = (rand()-0.5)*7
                        let p = offset(a,angle,across ? t:bend,across ? bend:t)
                        if vacant(p) && rand()<0.78 { tree(p,6+rand()*13,0) }
                    }
                }
                if rand()<0.39*fringe {
                    let centre = offset(a,angle,rand()*210,rand()*142)
                    let size = 25+rand()*79
                    for _ in 0..<Int(size) {
                        let p = centre+Point(rand()+rand()-1,rand()+rand()-1)*size
                        if vacant(p) { tree(p,7+rand()*15,0) }
                    }
                }
            }
        }
    }
}

private extension Settlements {
    // Vegetation follows the shared elevation field, including the banks
    // of the new tidal inlets. Gaps remain beneath bridges and on dry lots.
    func marshPlanting(_ clear: Clearing) {
        guard let site = map.activeSites.first(where:{$0.geo=="wetland"}) else { return }
        s = site
        state = map.seed ^ 0x83a62ed9
        for _ in 0..<34000 {
            let p = site.center+Point(rand()-0.5,rand()-0.5)*4240
            let v = p-site.center
            let reach = fade(2110,1420,max(abs(v.x),abs(v.y)))
            if rand()>reach || clear.contains(p) { continue }
            let h = map.ground(p)
            if h < -3.4 || h>35 { continue }
            let clump = map.noise(p.x/177,p.y/177)+map.noise(p.x/51,p.y/51)*0.41
            if h<1.6 && clump > -0.59 {
                part("reeds",p,h-0.26,10+rand()*6,1.3+rand()*2.6,9,0x939c4b,9,0,rand()*6.28)
                if h > -2.5 && rand()<0.47 {
                    part("crown",p,h-0.48,7,4.4,6,0x677d33,9,0,rand()*6.28)
                }
            } else if h>0.14 && clump>0.15 {
                let growth = fade(0.05,0.58,clump)
                if rand()<growth {
                    tree(p,7+rand()*13,0)
                    if rand()<0.5 {
                        let q = p+Point(rand()-0.5,rand()-0.5)*19
                        if !clear.contains(q) { tree(q,6+rand()*12,0) }
                    }
                }
            }
        }
    }
}

private extension Settlements {
    /// The same frontage pass handles the old port and new bounded surveys.
    /// Only reserved port uses and the original Exchange are already built.
    @discardableResult
    func subdivide(_ network: StreetNetwork, port: [[Int]:[PortPlan.Block]]? = nil, circles:[BoulevardCircle] = []) -> Int {
        let saved = state
        defer { state = saved }
        var program = [BuildingPlan]()
        let walks = network.faces(includeExterior:port==nil)
        let faces = walks.filter { $0.area>0 }
        for walk in walks where walk.area<0 { outskirtsEdges.append((s,walk.sides)) }
        let freight = ["basin_corridors","station_chain","boulevard_cuts","survey_grid"].contains(id)
        // Pick the service yard before housing. Use an existing collector,
        // leave a planted belt on all sides and retain the larger old grants.
        let aim = s.center-Point(0.48*district.halfWidth,0.46*district.halfDepth)
        let yard = freight ? faces.filter {
            $0.area>5600 && $0.sides.contains { $0.form.tier == .collector && simd_distance($0.a,$0.b)>77 }
        }.min { simd_distance_squared($0.center,aim)<simd_distance_squared($1.center,aim) }?.center:nil
        // Reserve a distributed set of destinations before valuing any
        // private building lots. Protect quay uses, mills and rail platforms.
        var proposed = [Int:PublicSpace]()
        var scores = [(Int,Point,Double,Double)]()
        for (index,face) in faces.enumerated() where face.area>2050 && face.sides.count<=14 {
            let c = face.center
            let record = port?[face.indices.sorted()]?.first
            if port != nil && record?.zone != "homes" && record?.zone != "market" { continue }
            if let yard, simd_distance(c,yard)<165 { continue }
            if snow && abs(c.y-s.z)<115 { continue }
            let field = district.evaluate(c)
            let density = record == nil ? field.cover:0.85
            if density<0.22 { continue }
            let access = face.sides.filter { $0.form.tier.frontage }
            guard !access.isEmpty else { continue }
            let edges = face.sides.map { PublicSpace.Edge(a:$0.a,b:$0.b,margin:$0.form.width/2+4.5) }
            let seed = planKey(c,planSeed)
            let site = PublicSpace.fit(edges,center:c,seed:seed,jobs:field.activity,density:density,town:s,
                ground:{ self.s.elevation($0) },blocked:{ p in
                    self.s.i != 0 && (self.map.isWet(p) || abs(self.map.ground(p)-self.s.elevation(p))>0.17 ||
                        self.map.creeks.contains { $0.site==self.s.i && $0.bankDistance(p)<4 })
                })
            guard let site, circles.allSatisfy({
                $0.clears(site.center,axis:site.axis,width:site.width,depth:site.depth)
            }) else { continue }
            proposed[index] = site
            let street = access.contains { $0.form.tier == .collector } ? 0.19:0
            let room = min(1,site.width*site.depth/7000)
            let score = Double(seed)/4294967296 + 0.39*density + street + 0.26*room
            scores.append((index,c,score,s.i==0 ? 365:280+86*profile.mass))
        }
        let selected = PublicSpace.winners(scores)
        // A second, sparser competition uses the other eligible blocks.
        // Retain historic port blocks with a specialist use.
        var bids = [CivicDistricts.Bid]()
        let greens = selected.compactMap { proposed[$0]?.center }
        let catchment = profile
        let neighbours = TownFrontages(faces,parks:selected,yard:yard) { i,p in
            if let port {
                switch port[faces[i].indices.sorted()]?.first?.zone {
                case "centre","market": return (1,1)
                case "homes": return (0.85,0)
                default: return (0,0)
                }
            }
            let field = district.evaluate(p)
            return (field.cover,field.activity)
        }
        for (index,c,_,_) in scores where !selected.contains(index) {
            guard let pad = proposed[index] else { continue }
            var rng = CitySurvey.Random(state:pad.seed ^ 0xc9b174e5)
            guard rng.draw()<0.29+0.42*catchment.intensity else { continue }
            let nearPark = greens.contains { simd_distance_squared(c,$0)<240*240 }
            let field = district.evaluate(c)
            let curbs = faces[index].sides.filter { $0.form.tier.frontage }.map {
                PublicSpace.Edge(a:$0.a,b:$0.b,margin:$0.form.width/2)
            }
            if let airport = map.airport {
                let q = simd_abs(airport.local(c))
                if q.y<1360 && q.x<7240 { continue }
            }
            let cover = port == nil ? field.cover:0.85
            let perimeter = faces[index].sides.map { PublicSpace.Edge(a:$0.a,b:$0.b,margin:$0.form.width/2) }
            guard var site = FacilitySite.fit(pad,streets:curbs,perimeter:perimeter,jobs:field.activity,density:cover,
                transit:0,industry:false,ground:s.elevation,blocked:{ p in
                    self.map.isWet(p) || circles.contains { simd_distance(p,$0.center)<$0.outer+2 }
                },
                preference:{ catchment.townWeight($0,$1,nearPark:nearPark) }) else { continue }
            let room = min(1,pad.width*pad.depth/10000)
            let context = neighbours.context(faces[index],index:index)
            site.lowRise = context.lowRise(site.use,catchment,activity:field.activity)
            let priority:Double
            switch site.use {
            case .elementary,.middle,.high:
                priority = 0.45*cover-0.25*field.activity+(nearPark ? 0.28:0)
                    + 0.24*fade(12,130,context.homes)
            case .hotel:
                guard context.shops>=18 else { continue }
                priority = 0.5*field.activity+(site.collector ? 0.22:0)+0.24*fade(18,145,context.shops)
            case .library,.hospital,.university,.fire,.police:
                priority = 0.50*field.activity+(site.collector ? 0.22:0)
            default: priority = 0.2*cover
            }
            bids.append(.init(block:index,site:site,score:priority+0.30*room+0.35*rng.draw()))
        }
        let services = CivicDistricts(bids,existing:facilities).blocks
        var count = 0
        for (index,face) in faces.enumerated() {
            let record = port?[face.indices.sorted()]?.first
            if port != nil && record==nil { continue }
            count += 1
            if let site = services[index] {
                facilities.append(site)
                continue
            }
            if selected.contains(index), let site = proposed[index] {
                publicSpaces.append(site)
                continue
            }
            let c = face.center, key = planKey(c,planSeed)
            state = key
            let field = district.evaluate(c)
            let zone = record?.zone
            let works = yard==c
            let cover = record == nil ? field.cover:zone=="homes" ? 0.64+0.34*record!.power:1
            fabric = district.fabric(at:c)
            switch record?.period {
            case "founding": fabric = .market
            case "expansion": fabric = .extensionStreet
            case "renewal": fabric = .redevelopment
            case "outskirts": fabric = .village
            default: break
            }
            let garden = !works && record==nil && (rand()<0.045 || (cover<0.31 && rand()>0.26+cover*2.1))
            if garden {
                openSpace(face,field:cover<0.35 && !snow && !sand && s.grade==0)
                continue
            }
            var claimed = [[Point]]()
            // Resolve corners by reachable street importance, then length.
            // No dependence on the order of a dictionary or buffer batch.
            let ranked = face.sides.filter { $0.form.tier.frontage }.sorted {
                if $0.form.width != $1.form.width { return $0.form.width>$1.form.width }
                return simd_distance_squared($0.a,$0.b)>simd_distance_squared($1.a,$1.b)
            }
            for e in ranked {
                let collector = e.form.tier == .collector
                if works && !collector { continue }
                let walk = Frontage(e)
                let reserve = e.form.width*0.5+(e.form == .avenue ? 4.9:2.65)
                let margin = 9.0
                let run = walk.length-2*margin
                if run<9 { continue }
                let sideKey = planKey(e.a,planKey(e.b,key))
                state = sideKey
                let pitch = works ? 43:zone=="centre" ? 24.0:zone=="mills" ? 26:
                    (fabric == .redevelopment ? 17:fabric.pitch)*(collector ? 0.91:1.04)
                let grants = zone=="market" ? 11.5:zone=="homes" ? 19:pitch
                let cuts = FrontageHistory.grants(run,margin:margin,pitch:grants,key:sideKey)
                let lots = cuts.count-1
                let first = program.count
                var i = 0
                while i<lots {
                    state = sideKey ^ (UInt32(i+1) &* 0x9e3779b1)
                    let gate = e.a+walk.axis*((cuts[i]+cuts[i+1])*0.5)
                    let local = district.evaluate(gate)
                    let travel = network.distance(to:gate,along:e)
                    let reach = exp(-pow(travel/(182+435*profile.mass),1.45))
                    var demand = 0.54*local.activity+0.46*reach
                    if let old = record {
                        let anchor = zone=="centre" ? 0.51:zone=="homes" ? 0.01:0.22
                        demand = min(1,anchor+0.32*old.power+0.35*reach)
                    }
                    let busy = min(1,demand*(0.6+0.46*profile.intensity)+(collector ? 0.07:0))
                    let reuse = fabric == .market ? 0.085:fabric == .redevelopment ? 0.65:0.28
                    // Join consecutive grants only. Try the original grant
                    // again if the enlarged footprint would clip a corner.
                    let renew = !works && i+1<lots && rand()<busy*reuse+(zone=="centre" ? 0.27:0)
                    var j = i+(renew ? 2:1)
                    let start = cuts[i]+0.11
                    let desired = works ? 49.0:zone=="centre" ? 46:28+rand()*13
                    var rear = walk.available(start,cuts[j]-0.11,reserve+desired,face,claimed)
                    if renew && rear-reserve<17 {
                        j = i+1
                        rear = walk.available(start,cuts[j]-0.11,reserve+desired,face,claimed)
                    }
                    var boundary = Array(cuts[i...j])
                    boundary[0] = start
                    boundary[boundary.count-1] -= 0.11
                    let door = e.a+walk.axis*((cuts[i]+cuts[j])*0.5)
                    let lot = Parcel(id:PlanID(planSeed,s,e,i,j-i),edge:e,breaks:boundary,front:reserve,rear:rear,
                                     travel:network.distance(to:door,along:e),key:planKey(gate,sideKey))
                    i = j
                    guard lot.depth>=12.6 && lot.width>=7.5 else { continue }
                    let p = lot.door+walk.normal*((reserve+rear)/2)
                    if map.hydrology != nil && (map.isWet(p) || lot.corners.contains(where:map.isWet)) { continue }
                    if let yard, !works && simd_distance(yard,p)<153 { continue }
                    if snow && abs(p.y-s.z)<55 && abs((p.x-s.x).remainder(dividingBy:984))<88 { continue }
                    if id=="boulevard_cuts" && face.sides.contains(where:{ simd_distance($0.a,p)<24 }) { continue }
                    if circles.contains(where:{ !$0.clears(p,axis:walk.axis,width:lot.width,depth:lot.depth) }) { continue }
                    let rate = record != nil ? cover+0.11:0.044+local.cover*(profile.mass<0.4 ? 0.86:1.06)+(collector ? 0.06:0)
                    if !works && rand()>rate {
                        if rand()<0.55 { tree(p,9+rand()*7,0) }
                        continue
                    }
                    claimed.append(lot.corners)
                    program.append(proposeBuilding(lot,busy:busy,zone:zone,works:works,street:sideKey))
                }
                // Resolve shared walls only after *both* footprints exist.
                // Along this frontage the preceding grant is local +x.
                if program.count>first+1 {
                    for j in (first+1)..<program.count {
                        let u = program[j-1], v = program[j]
                        let gap = v.lot.low-u.lot.high+0.5*(u.lot.width-u.width+v.lot.width-v.width)
                        if gap<1.7 && abs(u.setback-v.setback)<4 {
                            program[j].party |= 1
                            program[j-1].party |= 2
                        }
                    }
                }
            }
            // Give deep through-blocks and awkward remnants a planted interior.
            if !works { grove(face,excluding:claimed,count:min(46,Int(face.area/580))) }
        }
        // Preserve the freight side of the block. At the residential edge
        // keep a planted setback instead of putting homes beside the works.
        if map.cruise?.procedural == true {
            let works = program.filter { $0.style=="industry" }.map { $0.center }
            if !works.isEmpty {
                program.removeAll { plan in
                    guard !["industry","office","school","shop","podium"].contains(plan.style),
                          works.contains(where:{ simd_distance_squared($0,plan.center)<70*70 }) else { return false }
                    tree(plan.center,10)
                    return true
                }
            }
        }
        BuildingPlan.allocate(&program,profile)
        pending.append(contentsOf:program)
        return count
    }

    func grove(_ face: StreetFace,excluding plots: [[Point]],count: Int) {
        let c = face.center
        let radius = sqrt(face.area)*0.63
        for j in 0..<count {
            let p = c+Point(rand()-0.5,rand()-0.5)*radius*1.43
            var inside = false, clear = true
            for edge in face.sides {
                let a = edge.a, b = edge.b
                if (a.y>p.y) != (b.y>p.y) && p.x < a.x+(b.x-a.x)*(p.y-a.y)/(b.y-a.y) { inside.toggle() }
                let v = b-a, t = min(1,max(0,simd_dot(p-a,v)/simd_length_squared(v)))
                if simd_distance(a+t*v,p)<edge.form.width/2+4 { clear = false; break }
            }
            if !inside || !clear { continue }
            if plots.contains(where:{ q in
                let x = q[1]-q[0], y = q[3]-q[0], v = p-(q[0]+q[2])*0.5
                return abs(simd_dot(v,x))<simd_length_squared(x)/2+3*simd_length(x) &&
                    abs(simd_dot(v,y))<simd_length_squared(y)/2+3*simd_length(y)
            }) { continue }
            tree(p,7+rand()*13,j%3==0 ? 1:0)
        }
    }

    func openSpace(_ face: StreetFace,field: Bool) {
        let sides = face.sides
        if field && sides.count==4 {
            let a = sides[0].a
            let b = sides[1].a-a, c = sides[2].a-a, d = sides[3].a-a
            // Keep the full quadrilateral of the title. Short patches
            // follow changes in the slope without crossing the road verge.
            let crop = color([0xb7a464,0x879148,0xc2ae65,0x727e38,0xb6a96d,0x8b9b4f])
            let nx = max(1,Int(ceil(max(simd_length(b),simd_length(c-d))/64)))
            let nz = max(1,Int(ceil(max(simd_length(d),simd_length(c-b))/64)))
            func point(_ i: Int,_ j: Int) -> Point {
                let u = Double(i)/Double(nx), v = Double(j)/Double(nz)
                return a+lerp(b*u,lerp(d,c,u),v)
            }
            for i in 0..<nx {
                for j in 0..<nz {
                    let p = point(i,j)
                    let u = point(i+1,j)-p, v = point(i+1,j+1)-p, w = point(i,j+1)-p
                    let mid = p+(u+v+w)/4
                    let slope = s.streetSlope(mid)
                    let base = s.elevation(mid)+simd_dot(p-mid,slope)
                    part("surface",p,base+0.072,u.x,slope.y,u.y,crop,39,0,slope.x,v.y,w.x,v.x,w.y)
                }
            }
            for i in 1..<13 {
                let p = a+b*(Double(i)/13)+simd_normalize(d)*13
                if rand()<0.82 { tree(p,7+rand()*6,0) }
            }
        } else {
            if s.grade==0 && sides.count==4 {
                let c = face.center
                let d = sides.map { abs(simd_dot(c-$0.a,Frontage($0).normal))-$0.form.width*0.5 }.min()!
                if d>18 && abs(map.ground(c)-s.elevation(c))<0.08 { park(c,1.25*d,d,rand()<0.28) }
            }
            grove(face,excluding:[],count:min(165,Int(face.area/(sand ? 410:102))))
        }
    }

    func proposeBuilding(_ lot: Parcel,busy: Double,zone: String?,works: Bool,street: UInt32) -> BuildingPlan {
        let saved = state
        state = lot.key
        defer { state = saved }
        frontageRoad = lot.edge.form
        let main = frontageRoad.tier == .collector
        let joined = lot.breaks.count>2
        let center = zone=="centre"
        let history = FrontageHistory(lot,street:street,fabric:fabric,zone:zone)
        let old = history.retained
        let civic = main && !works && !history.mill && !center && busy>0.27 && lot.width>13 && rand()<0.053
        let city = profile.intensity
        let high = !old && !history.mill && ((center && rand()<(joined ? 0.81:0.4)) || (busy>0.55 && city>0.53 && lot.width>13 && lot.depth>17 &&
                              rand()<(joined ? 0.55:0.123)*busy))
        let detached = !works && !civic && !high && (!sand || busy<0.34) && zone != "mills" &&
            (zone=="homes" || (profile.mass<0.4 && busy<0.74 && rand()<0.8) || (busy<0.51 && rand()>busy*(main ? 1.72:1.18)) || (old && rand()<0.12))
        let style: String
        var floors: Int
        if works {
            style = "industry"; floors = 2+Int(rand()*2)
        } else if civic {
            style = "school"; floors = 2+Int(rand()*3)
        } else if high {
            style = main && rand()<0.69 ? "office":"tower"
            let height = 0.24+0.76*pow(rand(),1.6)
            floors = Int(5+(Double(profile.limit)-5)*busy*busy*height)
            if zone=="centre" { floors = 5+Int((lot.door.x<0 ? 37.0:17.0)*height*busy) }
            floors = min(floors,Int(min(lot.width,lot.depth)*2.26))
        } else if detached {
            style = snow || history.roof<2 || rand()<0.18 ? "gable":"hip"
            floors = 1+Int(1.8*rand()+0.57*busy)
        } else if history.mill {
            style = "flat"; floors = history.course + (joined ? 3:1)
        } else if old && (zone=="market" || fabric == .market || zone=="centre") {
            style = main ? "shop":"row"
            floors = history.course + (rand()<0.16 ? 1:0)
        } else if main && busy>0.26 {
            style = joined && busy>0.58 && rand()<0.38 ? "office":"shop"
            floors = (profile.mass<0.4 ? 1:2)+Int((1.5+busy*busy*city*9)*rand()+2.2*busy)
        } else if (busy>0.47 && rand()<0.67) || sand {
            style = sand || id=="boulevard_cuts" ? "arcade":"slab"
            floors = 2+Int(1.5*busy+rand()*(2+busy*city*6))
        } else {
            style = "row"; floors = 1+Int(2*rand()+1.5*busy)
        }
        let setback = min(lot.depth-9,detached ? 4+history.setback*2+rand():works ? 6:old ? 1.3+history.setback:2.4+rand()*1.9)
        let w = min(lot.width-1.1,detached ? 10+rand()*6:works ? 52:high ? 44:33)
        let depth = min(lot.depth-setback-1,detached ? 10+rand()*6:works || high ? 33:14+rand()*9)
        return BuildingPlan(lot:lot,fabric:fabric,style:style,width:w,depth:depth,setback:setback,
                            demand:busy,floors:min(floors,profile.limit),history:history)
    }

    // No geometry decisions feed back into the plan after this point.
    func occupy(_ plan: BuildingPlan) {
        let saved = state
        defer { state = saved }
        let lot = plan.lot, style = plan.style, floors = plan.floors
        let detached = style=="gable" || style=="hip", works = style=="industry", civic = style=="school"
        let w = plan.width, depth = plan.depth, setback = plan.setback
        let normal = lot.inward, gate = lot.door, p = plan.center, front = plan.front
        let angle = atan2(lot.axis.y,lot.axis.x)+Double.pi
        state = lot.key ^ 0x9e3779b1
        fabric = plan.fabric
        frontageRoad = lot.edge.form
        let yard = gate+normal*(lot.front+lot.depth*0.5)
        let lawn = detached || style=="row"
        let tint = snow ? 0xd9e1df:sand ? 0xc5aa83:lawn ? color([0x76894f,0x677e48,0x859555,0x92a767]):
            works ? 0x827e71:color([0x9e9888,0xb2a896,0x9e9a91,0xb7aa95])
        groundPlate(yard,lot.width,lot.depth,angle,tint,lawn ? 4:38,0.091)
        let kerb = gate+normal*(lot.edge.form.width/2)
        if !detached { fittedStrip(kerb,front,works ? 6:lawn ? 1.65:3.3,0.16,light,6) }
        house(p,angle,w,depth,floors,style,party:plan.party,history:plan.history,kerb:detached ? kerb:nil)
        if civic {
            let level = foundation(p,angle,w,depth).high+Double(floors)*3.19+0.53
            part("block",p,level,4,4.2,4,0xcba975,1,0,angle)
            part("spire",p,level+4.2,4.1,7,4.1,0x536b63,0,0,angle)
        }
        let rear = min(22,lot.depth-setback-depth-0.5)
        let garden = p+normal*((depth+rear)/2+0.25)
        func gardenClear() -> Bool {
            let x = lot.axis*lot.width/2, z = normal*rear/2
            return [garden,garden-x-z,garden+x-z,garden+x+z,garden-x+z].allSatisfy {
                !railway.near($0) && !map.isWet($0)
            }
        }
        if detached && rear>=5.5 && lot.width>=8 && !snow && lot.key%4 != 0 && gardenClear() {
            let slope = s.streetSlope(garden)
            let yard = SiteModel.yard(width:min(28,lot.width-0.6),depth:rear,seed:lot.key)
            yard.emit(to:&amenities,center:garden,yaw:angle-Double.pi,datum:s.elevation(garden)+0.1,
                      gradeX:simd_dot(slope,lot.axis),gradeZ:simd_dot(slope,normal),minimumLevel:1)
        } else if lot.depth-setback-depth>5 {
            let back = gate+normal*(lot.rear-2.7)
            if !works && rand()<0.84 {
                for k in 0..<max(1,Int(w/6)) {
                    let q = back+lot.axis*((rand()-0.5)*w*0.87)
                    tree(q,6+rand()*10,k%2)
                }
            }
        }
        if setback>4 && !works && rand()<0.65 {
            tree(front+lot.axis*(w*0.36)-normal*2.5,5+rand()*6,0)
        }
    }
}
