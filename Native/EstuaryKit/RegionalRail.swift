import Foundation
import simd

/// Passenger demand is a property of an entrance, never of track mileage.
/// Use the strongest walk shed so a transfer isn't counted twice.
struct StationAccess {
    private var entrances = [Point]()
    mutating func add(_ p:Point) { entrances.append(p) }
    func strength(_ p:Point) -> Double {
        var best = 900.0*900
        for q in entrances { best = min(best,simd_distance_squared(p,q)) }
        return fade(900,110,sqrt(best))
    }
}

/// Rasterize the *deck* of roads that have already been profiled. A bridge
/// across a cutting can be quite a long way above the terrain below it.
struct RailCrossings {
    private var heights = [SIMD2<Int>:Double]()
    private func cell(_ p:Point) -> SIMD2<Int> { .init(Int(floor(p.x/16)),Int(floor(p.y/16))) }
    mutating func road(_ a:Point,_ b:Point,_ start:Double,_ end:Double,_ width:Double) {
        let n = max(1,Int(ceil(simd_distance(a,b)/10)))
        let r = width>18 ? 2:1
        for i in 0...n {
            let t = Double(i)/Double(n), c = cell(a+(b-a)*t)
            for x in -r...r {
                for y in -r...r {
                    let k = c &+ SIMD2(x,y)
                    heights[k] = max(heights[k] ?? -.infinity,blend(start,end,t))
                }
            }
        }
    }
    func deck(_ p:Point) -> Double? { heights[cell(p)] }
}

struct RegionalRail {
    static let gaugeOffset = 2.52
    struct Stop {
        enum Role { case boundary, passenger, terminal, yard, junction }
        let name:String, role:Role
        let p,axis:Point
        var level:Double
        var wharf:Double? = nil
        // The goods road is on the left looking along the line.
        var side:Point { Point(axis.y,-axis.x) }
        var passenger:Bool { role == .passenger || role == .terminal }
        var freight:Bool { role == .yard || role == .terminal }
        var half:Double { freight ? 225:passenger ? 110:0 }
        func at(_ run:Double,_ offset:Double = 0) -> Point { p+axis*run+side*offset }
    }
    struct Link {
        let from,to:Stop
        let route:Route
    }
    struct Node {
        let p:Point
        let y:Double
    }
    private(set) var links = [Link]()
    private(set) var stops = [Stop]()
    private(set) var access = StationAccess()
    private(set) var dock = [Node]()
    private(set) var inherited = [Point]()
    private(set) var land = Clearing()
    private(set) var facilities = Clearing()
    func near(_ p:Point) -> Bool { land.contains(p) }
    func goods(_ p:Point) -> Bool {
        stops.contains { $0.freight && simd_distance_squared(p,$0.at(0,170)) < 310*310 }
    }

    /// The two neighbours use the same hill pass as the county corridor,
    /// surveying only the shared row of terrain vertices. Independent of
    /// local revisions, travel direction and which neighbour loaded first.
    static func boundary(_ tile:CruiseColumn, east:Bool, map:Landscape) -> Stop {
        if tile.procedural, let p = east ? tile.railEast:tile.railWest {
            return Stop(name:east ? "East pass":"West pass",role:.boundary,p:p,axis:Point(1,0),
                        level:max(Alignment.deck,map.ground(p)+1.1,map.crossingDatum(p)))
        }
        let pass = east ? tile.eastPass:tile.westPass
        var best = Double.infinity, p = pass
        for i in -14...14 where abs(i)>=3 {
            let q = pass+Point(0,Double(i*64))
            let h = map.ground(q)
            let cross = abs(map.ground(q+Point(0,48))-map.ground(q-Point(0,48)))
            let price = abs(h-54)+3*cross+Double(abs(i))*2+(h<5 ? 500:0)
            if price<best { p = q; best = price }
        }
        return Stop(name:east ? "East pass":"West pass",role:.boundary,p:p,axis:Point(1,0),
                    level:max(Alignment.deck,map.ground(p)+1.1))
    }

    init() {}

    init(map:Landscape, roads:RailCrossings, plots:[BuildingPlan], parks:[PublicSpace],
         occupied:[Address], port:PortGround, streets:[RoadEdge], localStops:[Point]) {
        let tile = map.cruise
        let limit = tile == nil ? 27648.0:CruiseColumn.width/2
        var reserve = RoadReserve()
        reserve.airport = map.airport
        var built = Clearing()
        var industry = [Point]()
        for lot in plots where lot.lot.site != 0 {
            reserve.add(lot.center,lot.center)
            built.reserve(lot.center,hypot(lot.width,lot.depth)/2+4)
            if lot.style=="industry" { industry.append(lot.center) }
        }
        for a in occupied { reserve.add(a.point,a.point); built.reserve(a.point,17) }
        for park in parks {
            built.reserve(park.center,hypot(park.width,park.depth)/2+3)
            for x in stride(from:-park.width/2,through:park.width/2,by:30) {
                reserve.add(park.point(x,-park.depth/2),park.point(x,park.depth/2))
            }
        }
        for p in localStops { access.add(p) }
        let crosses = roads.deck
        // Bid for a level 450 m throat near the existing manufacturing
        // district. Outlying towns can take just a platform on a tight site.
        func approach(_ center:Point,_ axis:Point,_ half:Double,_ level:Double) -> Bool {
            for sign in [-1.0,1] {
                for d in stride(from:0.0,through:430,by:20) {
                    let p = center+axis*(sign*(half+d))
                    if reserve.contains(p) { return false }
                    if map.ground(p)<Alignment.sea+1 && level+d*0.028<Alignment.deck { return false }
                    if let stage = map.waterLevel(p), level+d*0.028<stage+Alignment.inlandClearance { return false }
                    for creek in map.creeks where creek.bankDistance(p)<15 {
                        if level+d*0.028<creek.level(simd_dot(p-creek.origin,creek.direction))+8 { return false }
                    }
                }
            }
            return true
        }
        func station(_ site:Directory.Stop,axis:Point) -> Stop? {
            let side = Point(axis.y,-axis.x)
            let sideways = abs(axis.x)>0.5 ? site.d:site.w
            let works = industry.filter { simd_distance_squared($0,site.center)<5e6 }
            for goods in [true,false] {
                var choice:Stop?, best = Double.infinity
                for i in 0...20 {
                    let offset = 320+Double(i)*83
                    if offset>sideways+640 { break }
                    for j in -6...6 {
                        let center = site.center+side*offset+axis*Double(j*112)
                        let aim = works.map { simd_distance($0,center) }.min() ?? offset
                        var price = offset*0.55+aim*0.65+Double(abs(j))*25
                        if price>=best { continue }
                        let half = goods ? 225:110
                        var low = Double.infinity, high = -Double.infinity
                        var valid = true
                        survey: for k in -5...5 {
                            for w in (goods ? [-32.0,0,35,66,94]:[-32.0,0,12]) {
                                let p = center+axis*(Double(k*half)/5)+side*w
                                let h = map.ground(p)
                                if h<0.1 || map.isWet(p) || reserve.contains(p) || crosses(p) != nil ||
                                    map.creeks.contains(where:{ $0.bankDistance(p)<19 }) {
                                    valid = false; break survey
                                }
                                low = min(low,h); high = max(high,h)
                            }
                        }
                        if !valid || high-low>(goods ? 6:9) { continue }
                        price += 54*(high-low)
                        let level = high+0.86
                        if price<best && approach(center,axis,Double(half),level) {
                            best = price
                            choice = Stop(name:site.name,role:goods ? .terminal:.passenger,p:center,
                                          axis:axis,level:level)
                        }
                    }
                }
                if choice != nil { return choice }
            }
            // Tidal terraces have no room for long bridge ramps at grade.
            // Use an elevated passenger deck on the dry side of the inlet.
            for i in 0...10 {
                for j in -3...3 {
                    let center = site.center+side*(330+Double(i)*83)+axis*Double(j*120)
                    let span = (-6...6).map { center+axis*Double(20*$0) }
                    if span.contains(where:{ reserve.contains($0) || map.isWet($0) || map.ground($0)<0 }) { continue }
                    let level = max(Alignment.deck,span.map(map.ground).max()!+9)
                    if level>map.ground(center)+25 || !approach(center,axis,110,level) { continue }
                    return Stop(name:site.name,role:.passenger,p:center,axis:axis,level:level)
                }
            }
            return nil
        }
        var proposed = [Stop]()
        let east = Point(1,0)
        if let tile {
            if tile.railWest != nil { proposed.append(Self.boundary(tile,east:false,map:map)) }
            for site in map.activeSites {
                if let stop = station(site,axis:east) { proposed.append(stop) }
            }
            // A metropolitan through station is carried above the street
            // network. Keep the two long platforms out of the airport zone.
            let center = tile.metro.center-tile.origin
            if EstuaryCruise.index(tile.metro.center)==tile.index && tile.metro.urbanWeight==1 {
                for i in 0..<72 {
                    let a = Double(i)*2.399963, radius = 190*sqrt(Double(i))
                    let q = center+Point(cos(a),sin(a))*radius
                    if tile.procedural && max(abs(q.x),abs(q.y))>limit-550 { continue }
                    if proposed.contains(where:{ abs($0.p.x-q.x)<3200 }) { continue }
                    let span = (-4...4).map { q+east*Double($0*40) }
                    if span.contains(where:{ reserve.contains($0) || crosses($0) != nil || map.isWet($0) || map.ground($0)<2 }) { continue }
                    let heights = span.map(map.ground)
                    if heights.max()!-heights.min()!>4 || !approach(q,east,110,heights.max()!+10) { continue }
                    proposed.append(Stop(name:"Union",role:.passenger,p:q,axis:east,level:heights.max()!+10))
                    break
                }
            }
            if tile.railEast != nil { proposed.append(Self.boundary(tile,east:true,map:map)) }
            proposed.sort { $0.p.x<$1.p.x }
            // Sites with short passenger platforms can share a separate
            // transfer yard. Prefer a low, broad shore with deep water
            // within crane reach, otherwise use the nearest dry plateau.
            // Search the flank of each long reach. A coastal cap can fall
            // six metres across the width of a yard. Orient the yard along
            // the contour and allow a deeper quay wall than inland fill.
            let needYard = !proposed.contains(where:{ $0.freight }) || proposed.contains(where:{ $0.name=="Union" })
            var yard:Stop?, best = Double.infinity
            for (a,b) in zip(proposed,proposed.dropFirst()) where b.p.x-a.p.x>5800 {
                for i in 2...8 {
                    let t = Double(i)/10, chord = a.p+(b.p-a.p)*t
                    if min(chord.x-a.p.x,b.p.x-chord.x)<2100 { continue }
                    for j in -25...25 {
                        let q = chord+Point(0,Double(j*128))
                        if tile.procedural && max(abs(q.x),abs(q.y))>limit-670 { continue }
                        let h = map.ground(q)
                        if h<1 || h>180 { continue }
                        var axis = east, normal = Point(0,-1), berth:Double?
                        if h<17 {
                            let dx = map.ground(q+Point(96,0))-map.ground(q-Point(96,0))
                            let dz = map.ground(q+Point(0,96))-map.ground(q-Point(0,96))
                            if dz>3 && abs(dx)<dz*1.7 {
                                let shore = simd_normalize(Point(-dx,-dz))
                                let tangent = Point(-shore.y,shore.x)
                                for d in stride(from:150.0,through:330,by:20) {
                                    let bank = [-75.0,0,75].map { q+shore*d+tangent*$0 }
                                    if bank.allSatisfy({ map.ground($0)<Alignment.sea-3 && (!tile.procedural || map.oceanShore($0)) }) {
                                        berth = d; axis = tangent; normal = shore
                                        break
                                    }
                                }
                            }
                        }
                        if berth==nil && (!needYard || abs(j)>14) { continue }
                        if !approach(q,axis,225,h+1) { continue }
                        var low = h, high = h, ok = true
                        survey: for z in [0.0,45,96] {
                            for dx in stride(from:-225.0,through:225,by:45) {
                                let p = q+axis*dx+normal*z, y = map.ground(p)
                                if y<0 || map.isWet(p) || reserve.contains(p) || crosses(p) != nil ||
                                    map.creeks.contains(where:{ $0.bankDistance(p)<20 }) {
                                    ok = false; break survey
                                }
                                low = min(low,y); high = max(high,y)
                            }
                        }
                        if !ok || high-low>(berth==nil ? 5:10) { continue }
                        if let d = berth {
                            for z in stride(from:100.0,through:d,by:30) {
                                for dx in [-80.0,-40,0,40,80] {
                                    let p = q+axis*dx+normal*z
                                    if reserve.contains(p) || crosses(p) != nil { ok = false }
                                }
                            }
                            if !ok { continue }
                        }
                        let price = abs(Double(j))*48+28*(high-low)+abs(h-blend(a.level,b.level,t))*3
                            + min(t,1-t)*600-(berth==nil ? 0:1600)
                        if price<best {
                            best = price
                            yard = Stop(name:berth==nil ? "Transfer yard":"Harbor freight",role:.yard,
                                        p:q,axis:axis,level:high+0.86,wharf:berth)
                        }
                    }
                }
            }
            if let yard { proposed.append(yard); proposed.sort { $0.p.x<$1.p.x } }
        } else {
            // Continue both rails of the actual port kit. Its two-rail
            // easement and quays are stable across regional seed changes.
            guard let p = port.mainLine.first, port.mainLine.count>2 else { return }
            inherited = port.mainLine
            let u = simd_normalize(p-port.mainLine[1])
            proposed.append(Stop(name:"Estuary",role:.junction,p:p,axis:u,level:port.railLevel))
            let throat = p+u*730
            let top = (-5...5).map { map.ground(throat+u*Double($0*45)) }.max()!
            proposed.append(Stop(name:"North Yard",role:.yard,p:throat,axis:u,level:max(5.1,top+0.82)))
            for i in [7,8,9] {
                if let s = station(map.sites[i],axis:i==7 ? east:Point(0,1)) { proposed.append(s) }
            }
            for p in port.platforms { access.add(p) }
            dock = Self.quay(port)
        }

        var planner = RoutePlanner(mode:.railway,creeks:map.creeks,reserve:reserve,limit:limit,waterLevel:map.waterLevel,ground:map.ground)
        planner.trackOffset = Self.gaugeOffset
        func fit(_ previous:Stop,_ next:Stop) -> Link? {
            let a = previous.at(previous.half), b = next.at(-next.half)
            planner.minimumLevel = { [start = previous.level] p in
                guard let height = crosses(p) else { return -.infinity }
                let roof = min(start+0.029*simd_distance(p,a),next.level+0.029*simd_distance(p,b))
                if height+8.8<=roof { return height+8.8 }
                return -.infinity
            }
            guard let path = planner.route(a,b,start:previous.level,end:next.level,
                                           depart:previous.axis,arrive:-next.axis) else { return nil }
            return Link(from:previous,to:next,route:path)
        }
        guard let first = proposed.first else { return }
        stops = [first]
        for next in proposed.dropFirst() {
            // If a steep town can be reached from only one side, withdraw
            // the branch and try the through route from the preceding hub.
            while let previous = stops.last {
                if let path = fit(previous,next) {
                    links.append(path)
                    stops.append(next)
                    break
                }
                if next.role != .boundary || links.isEmpty { break }
                links.removeLast()
                stops.removeLast()
            }
        }
        // A branch ends at a real station, not a free-standing transfer
        // yard. In particular an east-only branch can lose its compulsory
        // pass if an earlier station is unreachable. Refit directly from
        // that pass, trying nearby stations and alternate survey bearings.
        // Every alternative uses the same graded, obstacle-aware planner.
        if let tile, tile.procedural, (tile.railWest != nil) != (tile.railEast != nil),
           let pass = proposed.first(where:{ $0.role == .boundary }),
           !stops.contains(where:{ $0.role == .boundary }) ||
           !stops.contains(where:{ $0.passenger || $0.wharf != nil }) {
            links.removeAll()
            stops.removeAll()
            let incoming = tile.railWest != nil
            func direct(_ destination:Stop) -> Link? {
                incoming ? fit(pass,destination) : fit(destination,pass)
            }
            let candidates = proposed.filter { $0.passenger || $0.wharf != nil }.sorted {
                simd_distance_squared($0.p,pass.p) < simd_distance_squared($1.p,pass.p)
            }
            var recovered = candidates.lazy.compactMap(direct).first
            if recovered == nil {
                let sites = map.activeSites.sorted {
                    simd_distance_squared($0.center,pass.p) < simd_distance_squared($1.center,pass.p)
                }
                search: for angle in [0.36,-0.36,0.74,-0.74] {
                    let axis = Point(cos(angle),sin(angle))
                    for site in sites {
                        guard let stop = station(site,axis:axis), let link = direct(stop) else { continue }
                        recovered = link
                        break search
                    }
                }
            }
            if let link = recovered {
                stops = [link.from,link.to]
                links = [link]
            }
        }
        if links.isEmpty { stops.removeAll() }
        if tile?.procedural == true {
            // A flat terminal can force its departing track through a low
            // knoll even at maximum grade. Try modest fill at the platform
            // and refit both approaches, keeping the original pass contracts.
            for i in stops.indices {
                let s = stops[i]
                guard s.half>0, s.wharf==nil else { continue }
                let range = max(0,i-1)..<min(i+1,links.count)
                var lift = 0.0
                for j in range {
                    lift = max(lift,links[j].shallowCutLift(fromStart:j==i))
                }
                guard lift>0.05, lift<=4.8, s.level+lift<map.ground(s.p)+6.8 else { continue }
                var raised = s
                raised.level += lift
                let replacements = range.compactMap { j in
                    links[j].reprofile(using:planner,from:j==i ? raised:stops[j],
                                       to:j==i ? stops[j+1]:raised)
                }
                guard replacements.count==range.count else { continue }
                stops[i] = raised
                links.replaceSubrange(range,with:replacements)
            }
        }
        for stop in stops {
            if stop.passenger { access.add(stop.at(0,-15)) }
            guard stop.half>0 else { continue }
            for i in stride(from:-stop.half,through:stop.half,by:10) {
                let outer = abs(i)<90 ? stop.wharf:nil
                for z in stride(from:stop.passenger ? -32.0:-7,through:outer ?? (stop.freight ? 98:8),by:10) {
                    land.reserve(stop.at(i,z),12)
                    if stop.level-map.ground(stop.p)<7 { facilities.reserve(stop.at(i,z),7) }
                }
            }
        }
        for link in links {
            for node in link.route.samples where node.level+6>node.ground {
                land.reserve(node.point,15)
                if node.level<node.ground+6 { facilities.reserve(node.point,11) }
            }
        }
        let gates = port.lanes.map { RoadEdge(a:$0.0,b:$0.1,form:.lane) }
        approaches(map:map,streets:streets+gates,obstacles:built,roads:roads)
    }

    /// Service the transfer apron between the waterside container stacks
    /// and the transit sheds. Climb along the loading doors, joining the
    /// western freight rail before the first passenger platform.
    private static func quay(_ port:PortGround) -> [Node] {
        guard let end = port.mainLine.last(where:{ $0.y<=107.1 }) else { return [] }
        var points = [Point(288,700),Point(288,414)]
        for j in 1...18 {
            let a = Double(j)*Double.pi/36
            points.append(Point(386-98*cos(a),414-98*sin(a)))
        }
        let x = end.x-gaugeOffset
        points.append(Point(x-52,316))
        for j in 1...12 {
            let a = Double(j)*Double.pi/24
            points.append(Point(x-52+52*sin(a),264+52*cos(a)))
        }
        points.append(Point(x,end.y))
        return points.map { p in
            let t = min(1,max(0,(p.x-358)/345))
            return Node(p:p,y:blend(0.52,port.railLevel,t))
        }
    }

    /// Approach lanes and shopfronts are part of the station reservation.
    /// Snap the far end onto a real street, with the same grade budget as
    /// any other road. Skip a driveway rather than cross the tracks.
    struct Approach {
        let terminal:Point
        let route:Route
        let passenger:Bool
    }
    private(set) var approaches = [Approach]()
    private(set) var shops = [Point]()

    /// The first survey knows only the county network. At the urban pass,
    /// prefer a nearby existing curb on the same side of the station. Never
    /// cross a nearer road to reach a more distant one.
    mutating func attachApproaches(map:Landscape,network:inout StreetNetworkMap,
                                   kit:inout CivicBatch,blocked:(Point)->Bool) {
        let planner = RoutePlanner(creeks:map.creeks,waterLevel:map.waterLevel,ground:map.ground)
        var fitted = [Approach]()
        let survey = RailStreetSurvey(self)
        for stop in stops where stop.half>0 {
            let high = stop.level-map.ground(stop.p)>7
            for passenger in [true,false] where passenger ? stop.passenger:stop.freight {
                // A regional curb may be absent in a purely metropolitan
                // neighbourhood. Bid for the same entrance using the actual
                // street edges, including the urban passenger station.
                let preliminary = approaches.first { $0.terminal==stop.p && $0.passenger==passenger }?.route
                // The seaward face of a quay belongs to the ship cranes.
                // Admit trucks at the end of the shed circuit instead.
                let quay = !passenger && stop.wharf != nil
                let gate = quay ? stop.at(-206,72):passenger ? stop.at(0,high ? -26:-31):stop.at(18,94)
                let origin = preliminary?.samples.first?.point ?? gate
                let level = high ? map.ground(origin)+0.23:stop.level-0.03
                let out = quay ? -stop.axis:passenger ? -stop.side:stop.side
                let limit = preliminary?.length ?? 350
                var choices = [(Double,Int,Point)](), roads = [Int]()
                for (i,e) in network.edges.enumerated() {
                    let ab = e.b-e.a
                    let t = min(1,max(0,simd_dot(origin-e.a,ab)/simd_length_squared(ab)))
                    let end = e.a+ab*t
                    if simd_distance_squared(origin,end)>(limit+3)*(limit+3) { continue }
                    roads.append(i)
                    if e.kind == .regional,let p = preliminary?.samples.last?.point {
                        let u = min(1,max(0,simd_dot(p-e.a,ab)/simd_length_squared(ab)))
                        if simd_distance_squared(p,e.a+ab*u)<0.01 { choices.append((limit,i,p)) }
                    } else if e.kind == .metro {
                        for q in [end,e.a,e.b] {
                            let v = q-origin, run = simd_length(v)
                            guard run>12, run<min(limit,350), simd_dot(v,out)>run*0.4,
                                  abs(simd_dot(v,simd_normalize(ab)))<run*0.88 else { continue }
                            choices.append((run,i,q))
                        }
                    }
                }
                for (_,i,q) in choices.sorted(by:{ $0.0<$1.0 }) {
                    let route:Route
                    if let path = preliminary, q==path.samples.last!.point {
                        route = path
                    } else {
                        guard let path = planner.profile([origin,q],start:level,end:map.ground(q)+0.24),
                              !path.usesStructure,path.samples.allSatisfy({
                                !blocked($0.point) && ($0.distance<24 || !facilities.contains($0.point)) &&
                                $0.level>$0.ground && $0.level-$0.ground<6
                              }) else { continue }
                        route = path
                    }
                    if route.samples.contains(where:{
                        survey.deck($0.point) != nil || $0.level>(survey.ceiling($0.point) ?? .infinity)
                    }) { continue }
                    if roads.contains(where:{ j in
                        let e = network.edges[j]
                        for (p,r) in zip(route.samples,route.samples.dropFirst()) {
                            if let (t,_) = StreetNetworkMap.intersection(p.point,r.point,e.a,e.b) {
                                let d = blend(p.distance,r.distance,t)
                                if d>0.1 && route.length-d>0.1 { return true }
                            }
                        }
                        return false
                    }) { continue }
                    let drive = Approach(terminal:stop.p,route:route,passenger:passenger)
                    fitted.append(drive)
                    for n in route.samples { land.reserve(n.point,13) }
                    let regional = network.edges[i].kind == .regional
                    network.attachStation(route,at:i)
                    emitApproach(drive,kit:&kit,regional:regional)
                    if !high { stop.emitAccess(drive,network:&network,kit:&kit) }
                    break
                }
            }
        }
        approaches = fitted
    }

    mutating func approaches(map:Landscape,streets:[RoadEdge],obstacles:Clearing,roads:RailCrossings) {
        let planner = RoutePlanner(creeks:map.creeks,waterLevel:map.waterLevel,ground:map.ground)
        for s in stops where s.half>0 {
            for passenger in [true,false] where passenger ? s.passenger:s.freight {
                let side = passenger ? -s.side:s.side
                let high = s.level-map.ground(s.p)>7
                if high && s.name=="Union" { continue }
                let quay = !passenger && s.wharf != nil && map.cruise?.procedural == true
                let head = s.name=="North Yard" || quay
                let origin = quay ? s.at(-206,72):head ? s.at(-207,54):s.at(passenger ? 0:18,passenger ? -31:94)
                let y = high ? map.ground(origin)+0.23:s.level-0.03
                var candidates = [(Double,Point)]()
                for road in streets where road.form.tier.frontage {
                    let ab = road.b-road.a
                    let t = min(1,max(0,simd_dot(origin-road.a,ab)/simd_length_squared(ab)))
                    let end = road.a+ab*t
                    let r = simd_distance(origin,end)
                    if r<12 || r>940 || simd_dot(end-origin,head ? -s.axis:side)<r*0.38 { continue }
                    candidates.append((r,end))
                }
                let exits = candidates.sorted { $0.0<$1.0 }
                var drive:Route?
                search: for (_,end) in exits.prefix(56) {
                    var paths = [[origin,end]]
                    // A raised platform next to a parallel street may
                    // need more run than a direct drive permits. Use the
                    // far end of the drop-off bay and ramp along its wall.
                    let width = simd_dot(end-origin,side)
                    if passenger && !high && map.cruise?.procedural==true && width>24 && width<75 {
                        let axis = simd_dot(end-origin,s.axis)>0 ? s.axis:-s.axis
                        let start = origin-axis*74
                        paths.append(StationStreets.ramp(from:start,to:end,along:axis,out:side))
                    }
                    for path in paths {
                        guard let route = planner.profile(path,start:y,end:map.ground(end)+0.24),
                              !route.usesStructure, !route.samples.contains(where:{
                                  obstacles.contains($0.point) || abs($0.level-$0.ground)>6
                              }) else { continue }
                        drive = path.count>2 ? StationStreets.landing(route):route
                        break search
                    }
                }
                if let path = drive {
                    approaches.append(Approach(terminal:s.p,route:path,passenger:passenger))
                    for n in path.samples { land.reserve(n.point,13) }
                }
            }
            guard s.passenger else { continue }
            // Stagger small commercial grants facing the station, leaving
            // the centre open for the bus turn and pedestrian entrance.
            for sign in [-1.0,1] {
                for k in 0..<3 {
                    let p = s.at(sign*(31+Double(k)*23),-57)
                    let left: Point = p-s.axis*11
                    let right: Point = p+s.axis*11
                    let depth: Point = s.side*13
                    let corners: [Point] = [left-depth,left+depth,right-depth,right+depth]
                    let heights = corners.map(map.ground)
                    guard heights.min()!>0, heights.max()!-heights.min()!<2.65,
                          !corners.contains(where:{ map.isWet($0) || obstacles.contains($0) || roads.deck($0) != nil }),
                          !map.isWet(p), roads.deck(p)==nil, !obstacles.contains(p),
                          !approaches.contains(where:{ $0.route.samples.contains(where:{ simd_distance($0.point,p)<22 }) })
                    else { continue }
                    shops.append(p)
                    land.reserve(p,17)
                    facilities.reserve(p,14)
                }
            }
        }
    }
}


extension RegionalRail.Link {
    /// Recover the grade budget on the inside rail, as in RoutePlanner.
    /// Only an endpoint which constrains a shallow cut needs raising.
    /// Genuine tunnels and contract elevations on shared edges are fixed.
    func shallowCutLift(fromStart:Bool) -> Double {
        let nodes = route.samples
        var ceiling = fromStart ? from.level : to.level
        var lift = 0.0
        for i in 1..<nodes.count {
            let j = fromStart ? i : nodes.count-1-i
            let k = fromStart ? j-1 : j+1
            let a = min(j,k), b = max(j,k)
            let u = simd_normalize(nodes[b].point-nodes[max(a-1,0)].point)
            let v = simd_normalize(nodes[min(b+1,nodes.count-1)].point-nodes[a].point)
            let inside = nodes[b].distance-nodes[a].distance-RegionalRail.gaugeOffset*simd_length(v-u)
            ceiling += (Alignment.railway.grade-0.0001)*inside
            let cut = nodes[j].ground-nodes[j].level
            if cut>4 || ceiling-nodes[j].level>5 { break }
            if cut > -0.2 { lift = max(lift,nodes[j].ground+0.71-ceiling) }
        }
        return lift
    }

    /// The proposed profile cannot lower previously surveyed crossings.
    func reprofile(using planner:RoutePlanner,from a:RegionalRail.Stop,to b:RegionalRail.Stop) -> Self? {
        var survey = planner
        let floor = Dictionary(route.samples.map { ($0.point,$0.level) },uniquingKeysWith:max)
        survey.minimumLevel = { floor[$0] ?? -.infinity }
        guard let revised = survey.profile(route.samples.map(\.point),start:a.level,end:b.level) else { return nil }
        return Self(from:a,to:b,route:revised)
    }
}
