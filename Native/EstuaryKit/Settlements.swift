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
    private var drives = [(Point,Point,Double,Double,RoadForm,Bool)]()
    private var outward = [Point:Point]()
    private struct Fringe {
        let site: Directory.Stop
        let a, b, out: Point
        let length: Double
        let seed: UInt32
    }
    private var fringe = [Fringe]()
    private var forms = [Point:[Point:RoadForm]]()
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
                      _ rise: Double = 0,_ left: Double = 0,_ right: Double = 0,_ cross: Double = 0) {
        let tile = Tile(mesh:mesh,i:Int(floor(p.x/1024)),j:Int(floor(p.y/1024)),level:level)
        if batches[tile] == nil { order.append(tile) }
        let c = SIMD3<Float>(Float(tint >> 16),Float((tint >> 8)&255),Float(tint&255))/255
        let data: [Float] = [Float(p.x),Float(y),Float(p.y),Float(angle),Float(w),Float(h),Float(d),Float(kind),
                             c.x,c.y,c.z,Float(rand()),Float(left),Float(right),Float(rise),Float(cross)]
        batches[tile,default:[]].append(contentsOf:data)
    }
    private func line(_ a: Point,_ b: Point,_ w: Double,_ y: Double,_ end: Double,_ tint: Int,
                      _ kind: Int,_ h: Double = 0,_ extra: Double = 0) {
        let dir = b-a
        if kind==5 || kind==7 || (28...33).contains(kind) {
            let mode: Alignment = kind==7 ? .railway:.road
            if abs(end-y)>mode.grade*simd_length(dir)+1e-6 { validGrades = false }
        }
        part(h>0 ? "block":"surface",(a+b)/2,y,w,h>0 ? h:1,simd_length(dir)+extra,tint,kind,0,-atan2(dir.x,dir.y),end-y)
    }
    private func tree(_ p: Point,_ h: Double,_ level: Int = 1) {
        let y = map.ground(p)
        if y<(s.i==0 ? -0.15:0.12) || y>1330 || map.creeks.contains(where:{$0.site==s.i && $0.bankDistance(p)<2}) { return }
        let conifer = snow || steep || (s.geo=="hills" && rand()<0.54)
        let palm = sand || (s.geo=="beach" && rand()<0.55)
        let mesh = conifer ? "spruce":palm ? "fanpalm":"crown"
        let leaves = snow ? [0xb6c7c7,0x8a9c96,0x537169] : conifer ? [0x2f5443,0x3a5941,0x234d40] :
                           [0x74894a,0x53763f,0x466338,0x36543b,0x657d47]
        let w = (conifer ? 0.42:0.72)*h
        part(mesh,p,y-0.34,w,h,w,color(leaves),9,level,rand() * .pi)
    }
    private func road(_ a: Point,_ b: Point,_ type: RoadForm) {
        let field = district.evaluate((a+b)/2)
        let outer = field.cover < (profile.mass>0.62 ? 0.13:0.19)
        let form: RoadForm = outer && type == .street && !snow ? .farm:type
        links[a,default:[]].insert(b)
        links[b,default:[]].insert(a)
        forms[a,default:[:]][b] = form
        forms[b,default:[:]][a] = form
        roads.append(RoadEdge(a:a,b:b,form:form))
        streets += 1
        let start = s.elevation(a), end = s.elevation(b), w = form.width
        let rural = form == .farm, narrow = w<6
        let curb = rural ? 0x938567:snow ? 0xd6dbd9:sand ? 0xb2a07e:0xaca99c
        let lift = 0.18+Double(form.tier.rawValue)*0.061
        line(a,b,w+(narrow ? 1.1:4.5),start+0.128,end+0.128,curb,6,0,w)
        line(a,b,w,start+lift,end+lift,rural ? 0xa59474:narrow ? 0x9d9081:asphalt,form.material,0,w*0.94)
        if narrow { return }
        let yaw = atan2(b.y-a.y,b.x-a.x), length = simd_distance(a,b)
        if form == .divided {
            let u = lerp(a,b,10/length), v = lerp(b,a,10/length)
            line(u,v,2.4,s.elevation(u)+lift,s.elevation(v)+lift,0x70814a,4,0.24)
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
        if length>28 && (bus || rand()<(w>10 ? 0.23:0.045)) { drives.append((a,b,start+lift+0.05,end+lift+0.05,form,bus)) }
        if w>10 || rand()<0.35 {
            for k in stride(from:16.0,to:length-10,by:37) {
                let q = offset(a,yaw,k,w/2+1.3)
                part("lamp",q,s.elevation(q)+0.12,1.2,7,1.17,iron,0,2,yaw)
            }
        }
    }

    @discardableResult
    private func house(_ p: Point,_ angle: Double,_ w: Double,_ d: Double,_ proposedFloors: Int,
                       _ style: String,_ step: Double = 0,_ tint: Int? = nil) -> Double {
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
        addresses.append(Address(point:p,site:s.i,use:use,floors:floors,access:frontageRoad.tier))
        let tower = style=="tower" || style=="office", home = style=="gable" || style=="hip"
        let walls = sand ? [0xf0d5ac,0xd6ac7c,0xc78655,0xe5b47d] :
            tower ? [0x63959a,0x6d8792,0x48727c,0x6e8eaf,0x456e86] :
            id=="lane_grid" ? [0xa77155,0xbb8369,0x935d48,0xe5d2b6,0xcbbdaf,0xcfb88d,0x929e97] :
            [0xe4ddcc,0xc1b39e,0xe9d7bd,0xd5cfc8,0xbfaa99,0xc8c5b7,0xd9bfb1]
        let traditional = !tower && !sand && !snow && id != "lane_grid" && fabric == .market
        let facade = tint ?? color(traditional ? [0xaa7357,0xc18867,0xc6a581,0xdcbfa2,0xe0d0bb]:walls)
        let h = Double(floors)*(tower ? 3.5:3.19)
        let rise = abs(s.grade)*(abs(w*sin(angle))+abs(d*cos(angle)))
        let y = s.elevation(p)+0.17+rise/2+step
        let kind = style=="industry" ? 13:tower ? 2:home ? 12:id=="lane_grid" || traditional ? 1:19
        buildings += 1
        if step==0 { part("block",p,y-rise-0.19,w+0.26,rise+0.19,d+0.26,0x968e82,6,0,angle) }
        part("block",p,y,w,h,d,facade,kind,0,angle)
        if home {
            let warm = sand || steep || s.geo=="islands" || s.geo=="beach"
            let roof = snow ? 0xe9edf1 : warm ? color([0xc16d4a,0x934a39,0xb45b42]) : color([0x655f5a,0x625c5c,0x82726b,0x595d62])
            part(style,p,y+h,w+0.86,snow ? 4:3.19,d+1,roof,3,0,angle)
            if rand()<0.61 { part("block",offset(p,angle,w/4,d*0.17),y+h,1,3.8,1.26,0x965f4e,1,1,angle) }
        } else {
            part("block",p,y+h,w+0.44,0.51,d+0.44,snow ? 0xe8eff4:sand ? 0xdfbd93:linen,6,0,angle)
            if w>9 && d>9 && style != "industry" { part("roofplant",p,y+h+0.51,w-0.4,1.5,d-0.4,facade,0,1,angle) }
            if tower && floors>23 {
                part("block",p,y+h+0.51,w*0.64,4.9,d*0.67,iron,2,0,angle)
                if rand()<0.4 { part("spire",p,y+h+5.4,1.7,15,1.7,linen,0,0,angle) }
            }
        }
        func front(_ depth: Double) -> Point { offset(p,angle,0,d/2+depth) }
        if style=="shop" || style=="podium" {
            part("block",front(0.12),y,w-0.23,3.2,0.36,0x4d6a71,14,1,angle)
            part("awning",front(1.2),y+2.9,w*0.85,0.76,2.2,color([0x28746f,0xb45232,0xd99f46]),0,2,angle)
        } else if style=="arcade" {
            part("arcade",front(1.4),y,w,4.3,2.6,facade,0,1,angle)
        } else if step==0 && w>5 {
            part(home ? "porch":"lobby",front(0.75),y,min(4.2,w*0.55),2.98,1.55,linen,0,2,angle)
        }
        if style=="slab" || steep || (tower && s.geo=="coast") {
            for j in stride(from:2,to:floors,by:tower ? 3:2) {
                part("balustrade",front(0.83),y+Double(j)*3.19,w*0.82,1.8,1.7,linen,0,1,angle)
            }
        }
        return h
    }
    private func park(_ c: Point,_ w: Double,_ d: Double,_ plaza: Bool = false) {
        let y = s.elevation(c)
        if s.grade==0 {
            let tint = snow ? 0xe1ebea:plaza ? 0xc9bda9:sand ? 0xb69d61:0x859c61
            part("surface",c,y+0.089,w,1,d,tint,plaza ? 6:4)
            for k in [-1.0,1] {
                line(c-Point(w/2,d*0.4*k),c+Point(w/2,d*0.4*k),2.76,y+0.105,y+0.105,light,6)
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


    private func fieldPlot(_ q: [Point]) {
        let a = q[0], b = q[1], c = q[2], d = q[3]
        guard a.y==b.y && d.y==c.y else { return }
        let tint = color([0xaca455,0x879148,0xc2ae65,0x727e38,0xb6a96d,0x8b9b4f,0x957640])
        part("surface",Point((a.x+b.x)/2,(a.y+d.y)/2),s.elevation(a)+0.067,b.x-a.x,1,d.y-a.y,
             tint,34,0,0,s.elevation(d)-s.elevation(a),d.x-a.x,c.x-b.x)
        for i in 1...7 where rand()<0.73 { tree(lerp(a,b,Double(i)/8)+Point(0,9),6+6*rand()) }
    }

    private func industrial(_ q: [Point],_ w: Double,_ depth: Double) {
        let p = (q[0]+q[2])/2, plant = p-Point(0,7)
        let h = house(plant,0,w*0.52,depth*0.36,2,"industry",0,0x949ca1)
        let y = s.elevation(plant)
        part("surface",p,y+0.1,w*0.75,1,depth*0.74,0x898782,6)
        part("sawtooth",plant,y+h+0.58,w*0.52,3.1,depth*0.36,0xb2babd,13)
        for k in -3...3 {
            part("container",p+Point(Double(k)*6,depth/4),y+0.16,12,2.6,2.48,color([0x965448,0x456081,0x926f36]),0,1,.pi/2)
        }
        for k in [-1.0,1] { part("cistern",p+Point(k*w*0.32,-depth*0.16),y+0.15,11,12,11,0xd8d6ce,0,0) }
        // Trucks use the collector at the service yard, never the through lane.
        for j in q.indices where forms[q[j]]?[q[(j+1)%4]]?.tier == .collector {
            let gate = lerp(q[j],q[(j+1)%4],0.6)
            let pad = lerp(gate,p,0.36)
            line(gate,pad,9,y+0.14,y+0.14,0x777978,6)
            break
        }
    }

    private func campus(_ q: [Point],_ w: Double,_ depth: Double) {
        let p = (q[0]+q[2])/2, school = p-Point(0,depth*0.12)
        house(school,0,w*0.53,depth*0.3,2,"school",0,0xb58a70)
        part("surface",p+Point(0,depth*0.19),s.elevation(p)+0.129,w*0.55,1,depth*0.2,0x656967,35)
        for i in -4...4 where rand()<0.67 {
            part("saloon",p+Point(3.1*Double(i),depth*0.17),s.elevation(p)+0.16,1.9,1.5,4.5,color([iron,linen,0x7c3529]),0,2)
        }
        for i in -3...3 { tree(p+Point(w*0.34,Double(i)*8),9) }
    }

    // Extend the last surveyed lanes in pairs. Roads at the edge return to a
    // real neighbour and field entrances terminate at a farm or a house.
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
                if map.ground(p)<1.5 || map.creeks.contains(where:{$0.site==s.i && $0.bankDistance(p)<39}) { return }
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
                let h = s.elevation(center)
                let corners = [center+along*0.42,center-along*0.42,center+out*size/2,center-out*size/2]
                if corners.allSatisfy({abs(map.ground($0)-h)<0.04}) {
                    part("surface",center,h+0.047,size-2,1,width-12,color([0xac9e53,0x9aa150,0xb6a46a,0x70803c]),34,0,angle)
                }
            }
        }
    }

    private func homestead(_ gate: Point,_ p: Point,_ angle: Double,_ h: Double,_ farm: Bool) {
        guard abs(h-map.ground(gate)+0.04)<=Alignment.road.grade*simd_distance(gate,p) else { return }
        let w = farm ? 23.0:13, d = farm ? 15.0:11, high = farm ? 5.0:3.4
        let shade = farm ? 0x954731:color([0xf1e5cf,0xbda78d,0xb2bcbc,0xd0b7a0])
        line(gate,p,3.7,map.ground(gate)+0.1,h+0.14,0xad9c7f,6)
        part("block",p,h-1.45,w+0.5,1.7,d+0.5,0x847b70,6,0,angle)
        part("block",p,h+0.25,w,high,d,shade,farm ? 13:12,0,angle)
        part("gable",p,h+high+0.25,w+0.9,3.4,d+1,farm ? 0xb2afa4:0x685956,3,0,angle)
        if farm {
            for k in [-4.0,4] {
                let q = offset(p,angle,k,14)
                part("cistern",q,map.ground(q)-0.3,7,11,7,0xe0dacd)
            }
        }
        addresses.append(Address(point:p,site:s.i,use:farm ? .farm:.detached,floors:1,access:.local))
        for i in -2...2 { tree(offset(p,angle,Double(i)*5,-11),7+7*rand(),0) }
        buildings += 1
    }

    private func develop(_ q: [Point],_ plan: Survey,_ col: Int,_ row: Int) {
        let a = q[0], b = q[1], c = q[2], d = q[3], w = plan.w, depth = plan.d
        let p = (a+c)/2, rel = p-s.center
        let field = district.evaluate(p)
        let cover = field.cover
        fabric = district.fabric(at:p)
        let density = min(1,field.activity*(0.47+0.54*profile.intensity)+0.068*cover)
        let edges = q.indices.compactMap { forms[q[$0]]?[q[($0+1)%4]] }
        guard let access = edges.filter({$0.tier.frontage}).max(by:{$0.width<$1.width}) else { return }
        frontageRoad = access
        if id=="lane_grid" {
            neighbourhood(q)
            return
        }
        let abutsTrunk = edges.contains { $0.tier == .arterial }
        let residentialEdge = cover<0.47 && !abutsTrunk
        let plain = id=="survey_grid"
        let freight = (id=="basin_corridors" || id=="station_chain" || id=="boulevard_cuts" || plain)
        let yards = freight && (-4 ... -3).contains(col) && (-3 ... -2).contains(row)
        let buffer = freight && (-5 ... -2).contains(col) && (-4 ... -1).contains(row) && !yards
        if yards && access.tier == .collector {
            industrial(q,w,depth)
            return
        }
        if yards || buffer {
            if plain { fieldPlot(q) }
            else if rand()<0.26 { park(p,w*0.61,depth*0.59) }
            else {
                // Vary the shape of the shelter belt around the workshops.
                for k in 0..<62 {
                    let t = 0.13+0.74*rand()
                    let row = 0.5+sin(t*4)*0.15+(rand()-0.5)*0.49
                    tree(lerp(lerp(a,b,t),lerp(d,c,t),row),8+rand()*12,k%2)
                }
            }
            return
        }
        if residentialEdge && rand()>cover*2.2+0.45 {
            if plain || (s.grade==0 && !sand && !snow && s.y>15) { fieldPlot(q) }
            else { for _ in 0..<7 { tree(lerp(lerp(a,b,rand()),lerp(d,c,rand()),0.18+rand()*0.64),6+10*rand()) } }
            return
        }
        let estate = id=="garden_estates" && (fabric == .redevelopment || (fabric == .extensionStreet && rand()<0.44))
        let court = id=="courtyard_blocks" && (fabric == .market || rand()<0.47)
        let podium = id=="terraced_towers" && density>0.55 && fabric != .market && rand()<0.70
        let custom = !abutsTrunk && !residentialEdge && (court || estate || podium)
        if custom && a.y==b.y && c.y==d.y {
            let urban = density>0.52 || id=="terraced_towers"
            let base = snow ? color([0xd4dee6,0xebece8]):sand ? color([0xc7a779,0xccb287]) :
                urban ? color([0xa49f94,0xa09d94,0x9d998f]):color([0x78875b,0x81905b,0x8c9b67])
            part("surface",Point((a.x+b.x)/2,p.y),s.elevation(a)+0.055,b.x-a.x,1,d.y-a.y,base,6,0,0,
                 s.elevation(d)-s.elevation(a),d.x-a.x,c.x-b.x)
        }
        // Streets, rather than the midpoint of a block, decide which
        // parcels can support shops. Protect the raised railway platforms.
        let middle = row==0 || row == -1
        if snow && middle && abs(rel.x-(rel.x/984).rounded()*984)<94 {
            if !abutsTrunk { park(p,w*0.56,depth*0.51,true) }
            return
        }
        if abutsTrunk || residentialEdge {
            neighbourhood(q)
            return
        }
        if access.tier == .collector && density>0.23 && density<0.68 && rand()<0.047 && s.grade==0 {
            campus(q,w,depth)
            return
        }
        switch id {
        case "courtyard_blocks" where custom:
            if rand()<0.1 { park(p,w-22,depth-22,true); return }
            let x = w/2-19, z = depth/2-19, f = 2+Int(density*4+rand()*1.6)
            house(p-Point(0,z),.pi,2*x+12,14,f,"arcade")
            for k in [-1.0,1] {
                house(p+Point(k*(x/2+5),z),0,x-1,14,f,"arcade")
                house(p+Point(k*x,0),-k * .pi/2,2*z-15,14,f-1,"flat")
            }
            park(p,2*x-20,2*z-20,rand()<0.23)
            return
        case "garden_estates" where custom:
            if (col==0 && row==0) || rand()<0.2 {
                park(p-Point(0,depth*0.27),w*0.58,depth*0.27)
                house(p,0,w*0.69,34,3,"arcade")
            } else {
                park(p,w*0.45,depth*0.45)
                let tint = color([0xe5e2d5,0xe9dabb,0xc7d6cc,0xe6c7b4])
                for k in [-1.0,1] {
                    house(p+Point(k*(w/2-28),0),k * .pi/2,depth*0.52,24,4+Int(density*17+rand()*5),"slab",0,tint)
                    let n = rand()<0.5 ? 2:1
                    for i in 0..<n {
                        let x = (Double(i)-Double(n-1)/2)*43
                        house(p+Point(x,k*(depth/2-30)),k>0 ? .pi:0,29,27,4+Int(density*17+rand()*5),"slab",0,tint)
                    }
                }
            }
            return
        case "terraced_towers" where custom:
            if rand()<0.18 { park(p,w*0.72,depth*0.69); return }
            let weight = density*density
            if rand()>weight+0.39 {
                for k in [-39.0,0,39] { house(p+Point(k,0),0,28,46,3+Int(rand()*7),"slab") }
            } else {
                // Rotate the public side of the podium toward a collector.
                // On local streets the whole base remains residential.
                let side = q.indices.first { forms[q[$0]]?[q[($0+1)%4]]?.tier == .collector }
                let yaw = [Double.pi,-Double.pi/2,0,Double.pi/2][side ?? 2]
                let swap = (side ?? 2)%2==1
                let h = house(p,yaw,swap ? depth-26:w-27,swap ? w-27:depth-26,
                              2+Int(rand()*4),side == nil ? "flat":"podium")
                let n = rand()<0.63 ? 3:2
                let tint = color([0xa9bbc1,0xbfc8c4,0x7797a2,0xe2d6cb,0x64909a])
                for i in 0..<n {
                    let x = (Double(i)-Double(n-1)/2)*(w-35)/Double(n)
                    let f = 6+Int(rand()*13+weight*38)
                    let base = h+0.56+abs(s.grade)*(depth*0.54-26)/2
                    house(p+Point(x,0),0,min(21+12*rand(),(w-49)/Double(n)),depth*0.46,f,
                          rand()<0.48 ? "tower":"slab",base,tint)
                }
            }
            return
        default: break
        }
        let boulevard = id=="boulevard_cuts", survey = id=="survey_grid"
        if ((boulevard || survey) && col==row) || (boulevard && col == -row-1) {
            let u = col==row ? a:b, v = col==row ? c:d
            road(u,v,boulevard ? .avenue:.distributor)
            frontageRoad = boulevard ? .avenue:.distributor
            let yaw = atan2(v.y-u.y,v.x-u.x)
            for k in [-1.0,1] {
                let center = offset(p,yaw,0,25*k)
                house(center,yaw+(k>0 ? .pi:0),boulevard ? 50:29,13,2+Int(density*5+rand()*2),"arcade")
                for r in [-12.0,12] { tree(offset(center,yaw,r,k*14),9) }
            }
            return
        }
        if (survey && col == -2 && abs(row)<3) || rand()<0.039 {
            park(p,w*0.69,depth*0.63,density>0.63)
            return
        }
        neighbourhood(q)
    }

    private func survey(_ plan: Survey) -> Gates {
        let n = plan.cols, m = plan.rows, phase = rand() * .pi, skew = blend(0.21,0.36,rand())
        district = DistrictPlan(s,profile,Double(n)*plan.w/2,Double(m)*plan.d/2,phase,0)
        func corner(_ i: Int,_ j: Int) -> Point {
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
            return s.center+v
        }
        func settled(_ i: Int,_ j: Int) -> Bool {
            if i<0 || j<0 || i>=n || j>=m { return false }
            if i==n/2 || i==n/2-1 || j==m/2 || j==m/2-1 { return true }
            let x = (2*Double(i)+1)/Double(n)-1, z = (2*Double(j)+1)/Double(m)-1
            let rim = 0.09*cos(Double(i)*1.23+phase)+0.084*sin(Double(j)*2.09+phase*2)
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
        if id != "survey_grid" {
            for j in 0...m where abs(j-m/2)>1 {
                for i in 0...n where abs(i-n/2)>1 {
                    let owners = [SIMD2(i-1,j-1),SIMD2(i,j-1),SIMD2(i-1,j),SIMD2(i,j)].filter { used.contains($0) }
                    guard owners.count==1,let cell = owners.first,!crescents.contains(cell) else { continue }
                    if (-5 ... -2).contains(cell.x-n/2) && (-4 ... -1).contains(cell.y-m/2) { continue }
                    let p = corner(i,j)
                    let a = corner(i==cell.x ? i+1:i-1,j)
                    let b = corner(i,j==cell.y ? j+1:j-1)
                    if rand()<0.18 { continue }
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
                        road(corner(i-1,j),a,kind)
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
                    let formal = id=="survey_grid" || id=="courtyard_blocks"
                    let customary = district.fabric(at:(a+b)/2)
                    let survival = customary == .market ? 0.17:customary == .redevelopment ? -0.15:0
                    let retain = (formal ? 0.48:0.24)+0.39*cover+(id=="lane_grid" ? 0:survival)
                    if internalLink && rand()>retain {
                        if rand()<0.28 {
                            line(b,a,2.4,s.elevation(b)+0.12,s.elevation(a)+0.12,light,6)
                        }
                    } else {
                        road(b,a,kind)
                    }
                }
            }
        }
        let firstBend = roads.count
        for (a,control,b) in bends {
            var last = a
            for i in 1...9 {
                let t = Double(i)/9
                let v = i==9 ? b:lerp(lerp(a,control,t),lerp(control,b,t),t)
                road(last,v,.street)
                last = v
            }
        }
        let lastBend = roads.count
        for j in 0..<m {
            for i in 0..<n where occupied(i,j) && !crescents.contains(SIMD2(i,j)) {
                develop([corner(i,j),corner(i+1,j),corner(i+1,j+1),corner(i,j+1)],plan,i-n/2,j-m/2)
            }
        }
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
                for k in [-11.0,11] { part("block",q+Point(0,k),s.y,98,9.2,11,0x727676,14) }
                part("trainhall",q,s.y+9.2,127,13,35,0xadc9ca)
            }
        } else if id=="boulevard_cuts" {
            for i in [3,7,11] {
                let q = corner(i,i)
                part("drum",q,s.y+0.28,27,0.42,27,light)
                part("drum",q,s.y+0.72,16,0.48,16,0x5c894b)
                part("spire",q,s.y+1.2,3.5,22,3.5,linen)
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
                        line(u,v,3.6,s.elevation(u)+0.27,s.elevation(v)+0.27,light,6)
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
                line(a,b,6,s.elevation(a)+0.3,s.elevation(b)+0.3,light,6,0,1)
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
        if !bends.isEmpty {
            let built = addresses[firstPlot...].map { ($0.point,17.0) }
            ribbonLots(Array(roads[firstBend..<lastBend]),obstacles:Array(roads[firstStreet...]),built:built)
        }
        if s.geo=="wetland" {
            var reserve = Clearing()
            for edge in roads[firstStreet...] {
                let n = Int(ceil(simd_distance(edge.a,edge.b)/18))
                for j in 0...n { reserve.reserve(lerp(edge.a,edge.b,Double(j)/Double(n)),77) }
            }
            for plot in addresses[firstPlot...] { reserve.reserve(plot.point,92) }
            for cell in used {
                reserve.reserve((corner(cell.x,cell.y)+corner(cell.x+1,cell.y+1))/2,95)
            }
            // The town stands on a dry shelf. Preserve the approach levees
            // while carving inlets, so the decks can climb from their streets.
            let gates = map.cruise == nil ?
                [(corner(n/2,0),Point(0,-1)),(corner(n/2,m),Point(0,1))] :
                [(corner(0,m/2),Point(-1,0)),(corner(n,m/2),Point(1,0))]
            for (gate,direction) in gates {
                for j in 0...12 { reserve.reserve(gate+direction*Double(j*25),86) }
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

    private func connect(_ start: Point,_ end: Point,express: Bool = false,
                         alternatives: [(Point,Point)] = []) throws {
        for e in roads[reserved...] { reservation.add(e.a,e.b) }
        reserved = roads.count
        let planner = RoutePlanner(creeks:map.creeks,reserve:reservation,
                                   limit:map.cruise==nil ? 27648:CruiseColumn.width/2,ground:map.ground)
        func junction(_ p: Point) -> Double {
            if map.cruise==nil && outward[p]==nil { return 0.169 }
            return map.ground(p)+0.24
        }
        func exit(_ p: Point) -> Point {
            if let direction = outward[p] { return direction }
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
            if last.water { waterSpans += 1 }
            let form: RoadForm
            if run<104 { form = .distributor }
            else if express && run>670 { form = .expressway }
            else if express || run<350 { form = .divided }
            else { form = .country }
            let width = form.width
            roads.append(.init(a:u,b:v,form:form))
            if first.ground>y+4 && last.ground>end+4 { continue }
            if (first.ground>y+4) != (last.ground>end+4) {
                let p = (u+v)/2
                part("block",p,(y+end)/2,width+4.7,7.8,3.6,0x85847c,6,0,angle + .pi/2)
                part("block",p,(y+end)/2,width+1.1,6.1,3.9,0x27282b,0,0,angle + .pi/2)
            }
            line(u,v,width+2.2,y-1.66,end-1.66,0x8e8e80,6,1.64,1.8)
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

    private func banks() -> Clearing {
        var rightOfWay = Clearing()
        for edge in roads {
            let n = Int(ceil(simd_distance(edge.a,edge.b)/10))
            for i in 0...n {
                rightOfWay.reserve(lerp(edge.a,edge.b,Double(i)/Double(n)),edge.form.width/2+3)
            }
        }
        for address in addresses { rightOfWay.reserve(address.point,14) }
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
        for tile in order {
            guard let values = batches[tile], d.meshes[tile.mesh] != nil else { throw WorldError.invalidScene }
            d.draws.append(.init(x:Float(tile.i*1024+512),z:Float(tile.j*1024+512),mesh:tile.mesh,
                                 level:tile.level,offset:bytes.store(values),count:values.count/16,global:false))
        }
    }

    func corridor(_ region: CruiseColumn,to bytes: inout Data,directory d: inout Directory) throws {
        let half = CruiseColumn.width/2
        var previous = Point(-half,0)
        for site in map.activeSites {
            s = site
            state = region.seed ^ UInt32(site.i*21859)
            links.removeAll(keepingCapacity:true)
            forms.removeAll(keepingCapacity:true)
            let gates = try town()
            outward[gates.west] = Point(-1,0)
            outward[gates.east] = Point(1,0)
            try connect(previous,gates.west)
            previous = gates.east
        }
        try connect(previous,Point(half,0))
        for parcel in fringe { growFringe(parcel) }
        let clear = banks()
        marshPlanting(clear)
        forestCount = Woodlands.plant(map:map,clear:clear,to:&bytes,directory:&d)
        try flush(to:&bytes,directory:&d)
        // The sea belongs to the whole square, independent of cluster culling.
        let size = Float(CruiseColumn.width)
        let water: [Float] = [0,-3.18,0,0,size,1,size,10,0.204,0.38,0.424,0,0,0,0,0]
        d.draws.append(.init(x:0,z:0,mesh:"surface",level:0,offset:bytes.store(water),count:1,global:true))
    }

    func generate(to bytes: inout Data,directory d: inout Directory) throws {
        var towns = [Gates]()
        for site in map.sites.dropFirst() {
            s = site
            state = map.seed ^ UInt32(site.i*21859)
            links.removeAll(keepingCapacity:true)
            forms.removeAll(keepingCapacity:true)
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
        for parcel in fringe { growFringe(parcel) }
        let clear = banks()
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
        for (a,b,y,end,form,bus) in drives {
            let angle = atan2(b.x-a.x,a.y-b.y), phase = rand()
            let lane = form == .divided ? 4.1:1.72
            let size: SIMD3<Float> = bus ? SIMD3(2.55,3.1,10.8):SIMD3(1.9,1.54,4.49)
            let kph = Double(bus ? 30:form.speed)
            motion(bus ? "coach":"saloon",size,bus ? 0xe5a23d:color([0xdcd7bb,0x325676,0xa4432e]),simd_distance(a,b)*7.2/kph,96) { t in
                let f = t+phase-floor(t+phase), u = f<0.5 ? f*2:2-2*f
                let yaw = angle+(f<0.5 ? 0:Double.pi)
                return (lerp(a,b,u)+Point(cos(yaw),sin(yaw))*lane,blend(y,end,u),yaw)
            }
        }
    }
}

private extension Settlements {
    // A valley road predates the neighbourhoods on either bank. Independently
    // subdivide each side and join each lane back to a *different* junction.
    func ribbon(_ half: Double,_ depth: Double,_ shift: Double = 0) -> Gates {
        district = DistrictPlan(s,profile,half,depth,rand()*6.28,shift)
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
                    let retained = fabric == .market && rand()<0.28
                    let shops = main && !retained && field.activity>0.37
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
                    let style = shops ? "shop":retained ? "gable":field.activity>0.66 && rand()<0.65 ? "row":rand()<0.66 ? "gable":"hip"
                    let floors = retained ? 1+Int(rand()*2):shops ? Int(2+field.activity*(1+4*rand())):1+Int(1.5*rand()+field.activity)
                    let yaw = angle+(sign>0 ? .pi:0)
                    let yard = shops ? 0xb5a890:color([0x81925d,0x69814a,0x637448,0x958f5b])
                    // A shallow terrace steps into the hillside behind the lot.
                    let rise = s.grade*cos(yaw)*(d+3)
                    part("surface",p,s.elevation(p)-rise/2+0.12,w+2.5,1,d+3,yard,38,0,yaw,rise,0,0,s.grade*sin(yaw)*(w+2.5))
                    house(p,yaw,w,d,floors,style)
                    let garden = offset(p,yaw,(rand()-0.5)*w,-d/2-6-rand()*5)
                    if rand()<0.85 && free(garden,2.8) {
                        tree(garden,7+rand()*9,0)
                        plots.append((garden,2.8))
                    }
                    let door = offset(p,angle,0,-sign*d/2)
                    let kerb = offset(gate,angle,0,sign*edge.form.width/2)
                    line(door,kerb,shops ? 4:2.6,s.elevation(door)+0.14,s.elevation(kerb)+0.14,light,6)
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
    /// Fit the most valuable street faces first. A shallow row of shops can share a block
    /// with a deeper residential court or an undeveloped bank.
    func neighbourhood(_ q: [Point]) {
        let center = (q[0]+q[1]+q[2]+q[3])/4
        let field = district.evaluate(center)
        let form = q.indices.map { forms[q[$0]]?[q[($0+1)%4]] }
        let through = form.firstIndex { $0?.tier == .arterial }
        let entry = form.firstIndex { $0?.tier == .collector }
        let phase = district.phase
        let reed = id=="lane_grid"
        let inherited = fabric == .market
        let consolidated = fabric == .redevelopment
        let age = map.noise(center.x/242+phase,center.y/158)
        let inner = field.activity>0.52
        let backs = field.cover<0.34 || (field.cover<0.63 && age < -0.22)
        let garden = (field.cover<0.18 && rand()<0.54) || (through==nil && rand()<0.065)
        var plots = [(Point,Double)]()
        func fits(_ p: Point,_ r: Double) -> Bool {
            for k in q.indices {
                let along = q[(k+1)%4]-q[k]
                let inward = simd_normalize(Point(-along.y,along.x))
                let gap = (form[k]?.width ?? 0)*0.5+1.1
                if simd_dot(p-q[k],inward)<r+gap { return false }
            }
            return !plots.contains { simd_distance_squared($0.0,p)<pow($0.1+r,2) }
        }
        if let k = through {
            let a = q[k], b = q[(k+1)%4]
            let dir = simd_normalize(b-a), normal = Point(-dir.y,dir.x)
            let start = a+normal*17, end = b+normal*17
            line(start,end,2.3,s.elevation(start)+0.10,s.elevation(end)+0.10,0xbeb697,6)
            for j in 1..<10 {
                let p = lerp(a,b,Double(j)/10)+normal*(13+rand()*2)
                tree(p,6+rand()*9,0)
                plots.append((p,3))
            }
        }
        // Block interiors retain gardens, courtyards or a small plaza.
        // The four real corner vectors map a unit quad without extending
        // pavement past a skew street or into an arterial setback.
        if !garden && through==nil && field.cover>0.35 && s.grade==0 {
            let tint = sand ? color([0xb99467,0xc5a472,0xc4a87e]):snow ? color([0xc3cecf,0xd3dcde,0xdce3e2]):inner ? color([0x978e7c,0x928878,0x838464,0x98967a]):
                               color([0x6d864b,0x637f4d,0x7c8b52,0x737e4c])
            let b = q[1]-q[0], c = q[2]-q[0], d = q[3]-q[0]
            part("surface",q[0],s.y+0.035,b.x,1,b.y,tint,39,0,0,d.x,c.x,c.y,d.y)
        }
        // Let a market or school face its own collector. Houses on the
        // short sides are fitted after the anchor and keep their own doors.
        let civic = entry != nil && !backs && !inner && rand()<0.13
        if let k = entry,civic && !garden {
            let a = q[k], b = q[(k+1)%4]
            let yaw = atan2(b.y-a.y,b.x-a.x)
            let p = offset((a+b)/2,yaw,0,32)
            if fits(p,22) {
                frontageRoad = form[k]!
                house(p,yaw + .pi,36,20,2,"school",0,0xc59673)
                plots.append((p,23))
                let door = offset(p,yaw,0,-10)
                line(door,(a+b)/2,6,s.elevation(door)+0.11,s.elevation((a+b)/2)+0.11,light,6)
            }
        }
        // Change which frontage is continuous. Only some of the older
        // market blocks retain the narrow rear lane.
        let cross = age>0.12 && through==nil && form[1] != nil && form[3] != nil
        let primary = cross ? 1:0
        let alley = inner && !garden && !civic && through==nil && rand()<(reed ? 0.33:inherited ? 0.59:0.19) &&
                    form[(primary+1)%4] != nil && form[(primary+3)%4] != nil
        if alley {
            let a = (q[primary]+q[(primary+3)%4])/2
            let b = (q[(primary+1)%4]+q[(primary+2)%4])/2
            line(a,b,3.2,s.elevation(a)+0.1,s.elevation(b)+0.1,0x938d73,6)
            for i in 0...14 { plots.append((lerp(a,b,Double(i)/14),2.7)) }
        }
        var sides = [primary,primary+2,1-primary,3-primary]
        if let entry,entry != primary && rand()<0.79 {
            sides.removeAll { $0==entry }
            sides.insert(entry,at:0)
        }
        for k in sides where !garden {
            guard let access = form[k],access.tier.frontage else { continue }
            let a = q[k], b = q[(k+1)%4]
            let yaw = atan2(b.y-a.y,b.x-a.x)
            let length = simd_distance(a,b)
            let shops = access.tier == .collector && field.activity>0.44
            let oldPitch = backs ? 23.0:shops ? 16:inner ? 12:16
            let pitch = reed ? oldPitch:fabric.pitch*(backs ? 1.19:shops ? 0.94:1)
            let occupied = plots.count
            var cursor = 6+rand()*9
            while cursor<length-10 {
                let merged = !reed && !backs && rand()<(inherited ? 0.08:0.16)
                let lot = pitch*(0.84+0.46*rand())*(merged ? 1.64:1)
                let gate = offset(a,yaw,cursor+lot/2,0)
                cursor += lot
                let sample = district.evaluate(gate)
                let intensity = min(1,sample.activity*(0.45+0.6*profile.intensity))
                if rand()>(reed ? 0.22:0.125)+sample.cover*1.08+(shops ? 0.21:0) { continue }
                let business = shops && rand()<0.79
                let chance = reed ? 0.22:consolidated ? 0.66:inherited && !merged ? 0.08:0.32
                let office = business && intensity>0.68 && rand()<chance && profile.limit>9
                let apartments = !reed && !business && intensity>0.68 && profile.limit>10 &&
                    (consolidated || merged) && rand()<0.45
                let houseLot = !business && !apartments && (intensity<0.42 || (age<0.08 && rand()<0.32))
                let style: String
                if office { style = "office" }
                else if apartments { style = "tower" }
                else if business { style = "shop" }
                else if houseLot { style = rand()<0.53 ? "gable":"hip" }
                else { style = rand()<(age>0 ? 0.63:0.31) ? "row":"slab" }
                let w = min(lot*(houseLot ? 0.67:0.94),reed ? (office ? 21:17):houseLot ? 18:consolidated || merged ? 33:21)
                let d = (business ? 15.0:houseLot ? 11:13)+rand()*3+(!reed && (consolidated || merged) ? 4:0)
                let radius = hypot(w,d)/2+0.4
                let set = radius+access.width/2+1.6+(houseLot ? 2+rand()*7:rand()*2)
                let p = offset(gate,yaw,0,set)
                // Consecutive parcels along the same straight frontage
                // can share a party wall. Use separate extents along and
                // across that street, retaining the corner clearances.
                let xAxis = Point(cos(yaw),sin(yaw))
                let zAxis = Point(-xAxis.y,xAxis.x)
                let inside = q.indices.allSatisfy { j in
                    let v = q[(j+1)%4]-q[j]
                    let n = simd_normalize(Point(-v.y,v.x))
                    let gap = (form[j]?.width ?? 0)/2+1.3
                    let room = simd_dot(p-q[j],n)-gap
                    return room>=abs(simd_dot(n,xAxis))*w/2+abs(simd_dot(n,zAxis))*d/2
                }
                if !inside || plots.prefix(occupied).contains(where:{ simd_distance_squared($0.0,p)<pow($0.1+radius,2) }) { continue }
                let height: Int
                if office || apartments { height = 5+Int((Double(profile.limit)-5)*pow(intensity,3)*(0.27+0.72*rand())) }
                else if houseLot { height = 1+Int(1.63*rand()) }
                else if style=="row" { height = 2+Int(2*rand()) }
                else if !reed && inherited && !merged { height = 2+Int(3*rand()) }
                else { height = 2+Int(1.3*rand()+intensity*(2+4*rand())) }
                frontageRoad = access
                let yard = business ? 0xa99b86:houseLot ? color([0x81965f,0x9c9f70,0x778953,0x61794d]):0x968f7b
                let rear = d/2+(houseLot ? 4:2)
                let front = set-access.width/2
                let yardCenter = offset(p,yaw,0,(rear-front)/2)
                let depth = rear+front, rise = s.grade*cos(yaw)*depth
                let paving = snow ? 0xc1cdca:sand ? 0xc4a57e:yard
                part("surface",yardCenter,s.elevation(yardCenter)+0.06-rise/2,w+0.6,1,depth,paving,4,0,yaw,
                     rise,0,0,s.grade*sin(yaw)*(w+0.6))
                house(p,yaw + .pi,w,d,height,style)
                let door = offset(p,yaw,0,-d/2)
                let kerb = offset(gate,yaw,0,access.width/2-0.2)
                line(kerb,door,business ? w:2.8,s.elevation(kerb)+0.105,s.elevation(door)+0.105,0xb1a696,6)
                plots.append((p,radius))
            }
        }
        let amount = sand ? (garden ? 19:5):garden ? 90:backs ? 52:through==nil ? 25:44
        for j in 0..<amount {
            let t = rand()
            let p = lerp(lerp(q[0],q[1],t),lerp(q[3],q[2],t),rand())
            if fits(p,2.9) {
                tree(p,6+rand()*12,j%4==0 ? 1:0)
                plots.append((p,2.6))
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
