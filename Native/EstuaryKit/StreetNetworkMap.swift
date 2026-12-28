import Foundation
import simd

/// Compact, routable centrelines. All coordinates are relative to the owner
/// tile. Quantisation welds roundoff at surveyed T junctions and tile seams.
/// Crossing a line in projection alone never creates an edge in this graph.
struct StreetNetworkMap {
    enum Kind: UInt8 { case regional, metro, connector, stationDrive }
    private typealias Key = SIMD2<Int32>
    private static func key(_ p: Point) -> Key {
        Key(Int32((p.x*100).rounded()),Int32((p.y*100).rounded()))
    }
    struct Edge {
        private let start, end: SIMD2<Int32>
        let kind: Kind
        var a: Point { Point(Double(start.x),Double(start.y))/100 }
        var b: Point { Point(Double(end.x),Double(end.y))/100 }
        init(_ a: Point,_ b: Point,_ kind: Kind) {
            start = StreetNetworkMap.key(a)
            end = StreetNetworkMap.key(b)
            self.kind = kind
        }
        var valid: Bool { start != end }
    }
    private(set) var edges = [Edge]()
    private(set) var connectorWidths = [Int:Double]()
    private(set) var regionalJunctions = 0
    private(set) var connectors = 0
    private(set) var bridgeConnectors = 0
    private(set) var crossTownLinks = 0
    /// Individual survey segments widened as part of a bridge approach.
    private(set) var arterialApproaches = Set<Int>()
    private(set) var collectorApproaches = Set<Int>()
    private(set) var metroComponents = 0
    private(set) var servedComponents = 0
    private(set) var metroMetres = 0.0
    private(set) var servedMetres = 0.0
    private(set) var isValid = true
    private(set) var junctions = [Point]()
    private(set) var turningCourts = [TurningCourt]()
    private var detached = Set<Int>()
    func reservedApproach(_ i:Int) -> Bool {
        detached.contains(i) || arterialApproaches.contains(i) || collectorApproaches.contains(i)
    }

    init(regional: [RoadEdge]) {
        for e in regional { append(e.a,e.b,.regional) }
    }

    mutating func append(_ a: Point,_ b: Point,_ kind: Kind) {
        let edge = Edge(a,b,kind)
        if edge.valid { edges.append(edge) }
    }

    /// A terminal drive joins the street at a real, routable tee. Reuse
    /// the same centimetre key for both halves and the last driveway strip.
    mutating func attachStation(_ lane:Route, at i:Int) {
        let road = edges[i], tip = lane.samples.last!.point
        if Self.key(road.a) != Self.key(tip) && Self.key(road.b) != Self.key(tip) {
            edges[i] = Edge(road.a,tip,road.kind)
            append(tip,road.b,road.kind)
        }
        junctions.append(tip)
        for (a,b) in zip(lane.samples,lane.samples.dropFirst()) {
            append(a.point,b.point,.stationDrive)
        }
    }

    func route(from: Point, to: Point) -> [Point]? {
        Self.route(from:from,to:to,tiles:[(.zero,self)])
    }

    /// Build adjacency only when queried. World coordinates are kept in
    /// Double, so adjacent clips join even after a long-haul flight.
    static func route(from: Point,to: Point,tiles: [(origin:Point,network:StreetNetworkMap)]) -> [Point]? {
        var links = [Point:[Point]]()
        var start = Point.zero, goal = Point.zero
        var da = Double.infinity, db = Double.infinity
        for tile in tiles {
            for e in tile.network.edges {
                let a = e.a+tile.origin, b = e.b+tile.origin
                for p in [a,b] {
                    let x = simd_distance_squared(p,from), y = simd_distance_squared(p,to)
                    if x<da { start = p; da = x }
                    if y<db { goal = p; db = y }
                }
                links[a,default:[]].append(b)
                links[b,default:[]].append(a)
            }
        }
        guard !links.isEmpty else { return nil }
        // A long road can be a single graph edge, while a short bridge
        // has many ramp samples. Minimize metres, independent of those
        // subdivisions. Straight-line distance is a lower bound to the goal.
        typealias Visit = (p:Point, metres:Double, estimate:Double)
        var heap: [Visit] = [(start,0,simd_distance(start,goal))]
        var parent = [start:start], best = [start:0.0]
        while let next = heap.first {
            let last = heap.removeLast()
            if !heap.isEmpty {
                var i = 0
                while 2*i+1 < heap.count {
                    var child = 2*i+1
                    if child+1 < heap.count && heap[child+1].estimate < heap[child].estimate { child += 1 }
                    if heap[child].estimate >= last.estimate { break }
                    heap[i] = heap[child]
                    i = child
                }
                heap[i] = last
            }
            let p = next.p
            guard next.metres == best[p] else { continue }
            if p==goal {
                var points = [goal], node = goal
                while node != start {
                    guard let previous = parent[node] else { return nil }
                    node = previous
                    points.append(node)
                }
                return points.reversed()
            }
            for q in links[p] ?? [] {
                let length = next.metres+simd_distance(p,q)
                guard length < (best[q] ?? .infinity) else { continue }
                best[q] = length
                parent[q] = p
                let hop: Visit = (q,length,length+simd_distance(q,goal))
                var i = heap.count
                heap.append(hop)
                while i>0 && hop.estimate < heap[(i-1)/2].estimate {
                    heap[i] = heap[(i-1)/2]
                    i = (i-1)/2
                }
                heap[i] = hop
            }
        }
        return nil
    }

    /// Clip duplicate survey aprons to actual ownership before welding.
    static func clip(_ a: Point,_ b: Point) -> (Point,Point)? {
        let half = CruiseColumn.width/2
        var lo = 0.0, hi = 1.0
        for axis in 0...1 {
            let delta = b[axis]-a[axis]
            if abs(delta)<1e-10 {
                if abs(a[axis])>half { return nil }
            } else {
                let x = (-half-a[axis])/delta, y = (half-a[axis])/delta
                lo = max(lo,min(x,y))
                hi = min(hi,max(x,y))
            }
        }
        guard lo<hi else { return nil }
        return (a+(b-a)*lo,a+(b-a)*hi)
    }

    /// Fractions along the two chords. Reject a tangential merge, for
    /// which the street survey must supply a junction explicitly.
    static func intersection(_ a: Point,_ b: Point,_ c: Point,_ d: Point) -> (Double,Double)? {
        func cross(_ u: Point,_ v: Point) -> Double { u.x*v.y-u.y*v.x }
        let u = b-a, v = d-c, det = cross(u,v)
        guard abs(det)>1e-7 else { return nil }
        let x = cross(c-a,v)/det, y = cross(c-a,u)/det
        // Reprojected ends can miss the line by a few ulps.
        let epsilon = 1e-9
        guard x >= -epsilon,x<=1+epsilon,y >= -epsilon,y<=1+epsilon else { return nil }
        return (min(1,max(0,x)),min(1,max(0,y)))
    }

    /// Compare the actual wet run against shorter cross-sections of
    /// this same channel. Long dry ramps can be necessary for grade,
    /// but following a bank under a navigation deck is poor value.
    static func crossesChannel(_ a:Point, _ b:Point, wet:(Point)->Bool) -> Bool {
        let mid = (a+b)/2, axis = simd_normalize(b-a)
        func reach(_ p:Point,_ direction:Point,_ cap:Double) -> Double {
            var distance = 0.0
            while distance<cap && wet(p+direction*distance) { distance += 8 }
            return distance
        }
        let half = simd_distance(a,b)/2
        let u = reach(mid,axis,half), v = reach(mid,-axis,half)
        guard u+v>96 else { return true }
        let center = mid+axis*((u-v)/2)
        let side = Point(-axis.y,axis.x)
        let minimum = (u+v-16)/1.42
        for angle in [-60.0,-30,30,60,90] {
            let r = angle*Double.pi/180
            let normal = axis*cos(r)+side*sin(r)
            let width = reach(center,normal,minimum)+reach(center,-normal,minimum)
            if width<minimum { return false }
        }
        return true
    }

    private struct Districts {
        var parent = [Int:Int]()
        mutating func root(_ i:Int) -> Int {
            var j = i
            while let k = parent[j] { j = k }
            if i != j { parent[i] = j }
            return j
        }
        mutating func join(_ i:Int,_ j:Int) {
            let a = root(i), b = root(j)
            if a != b { parent[max(a,b)] = min(a,b) }
        }
    }

    // Recalculate reachability from the clipped centreline geometry. A
    // planning district can be split by the tile rim or a pedestrian path.
    private static func componentIDs(_ graph:CitySurvey.Graph) -> [Int] {
        var parent = Array(graph.segments.indices)
        var owner = [Key:Int]()
        owner.reserveCapacity(parent.count/2)
        func root(_ id:Int) -> Int {
            var i = id
            while parent[i] != i { parent[i] = parent[parent[i]]; i = parent[i] }
            return i
        }
        for (i,edge) in graph.segments.enumerated() where !edge.footpath {
            guard let (a,b) = clip(edge.a,edge.b) else { continue }
            for p in [a,b] {
                if let previous = owner.updateValue(i,forKey:key(p)) {
                    let x = root(i), y = root(previous)
                    parent[max(x,y)] = min(x,y)
                }
            }
        }
        for i in parent.indices { parent[i] = root(i) }
        return parent
    }

    struct Anchor {
        let p: Point
        let y: Double
        let district: Int  // -1 is the regional road system
    }
    struct Offer {
        let a, b: Anchor
        let length: Double
    }

    /// Intersect old at-grade avenues with later subdivisions, splitting
    /// both routes at each shared node. A short collector can then close a
    /// gap across undeveloped land, but never tunnel through occupied lots.
    /// Keep possible landings on the original survey until cross-bank
    /// and peninsula routes have been priced. A bend can otherwise move
    /// the only feasible ramp out of line with the opposite bank.
    struct BankSurvey {
        typealias Cell = SIMD2<Int>
        private var banks = [Cell:Bool]()
        static func cell(_ p:Point) -> Cell { Cell(Int(floor(p.x/180)),Int(floor(p.y/180))) }
        mutating func closeToWater(_ c:Cell, map:Landscape) -> Bool {
            if let found = banks[c] { return found }
            let center = (Point(Double(c.x),Double(c.y))+0.5)*180
            for dx in -4...4 {
                for dy in -4...4 where dx*dx+dy*dy<=20 {
                    if map.isWet(center+Point(Double(dx),Double(dy))*144) {
                        banks[c] = true
                        return true
                    }
                }
            }
            banks[c] = false
            return false
        }
    }

    init(regional roads:[RoadEdge], survey: CitySurvey, graph: CitySurvey.Graph,
         map: Landscape, blocked:(Point)->Bool, reserve:inout Clearing, kit:inout CivicBatch,
         railDeck: ((Point)->Double?)? = nil, railCeiling: ((Point)->Double?)? = nil,
         preciseRail: ((Point)->Double?)? = nil, crossTown: Bool = false, shorelineSurvey:BankSurvey = BankSurvey()) {
        typealias Cell = SIMD2<Int>
        func cell(_ p:Point) -> Cell { BankSurvey.cell(p) }
        func cells(_ a:Point,_ b:Point,_ visit:(Cell)->Void) {
            let lo = cell(simd_min(a,b)), hi = cell(simd_max(a,b))
            for x in lo.x...hi.x {
                for y in lo.y...hi.y { visit(Cell(x,y)) }
            }
        }
        var avenues = [Cell:[Int]](), cuts = [Int:[(Double,Point)]]()
        var anchors = [Anchor](), seen = Set<Key>()
        var groups = Districts(), districts = Set<Int>(), metres = [Int:Double]()
        func candidate(_ p:Point,_ y:Double,_ district:Int) {
            guard max(abs(p.x),abs(p.y)) < CruiseColumn.width/2-85,
                  seen.insert(Self.key(p)).inserted else { return }
            anchors.append(Anchor(p:p,y:y,district:district))
        }
        for (i,e) in roads.enumerated() {
            if e.boulevard { cells(e.a,e.b) { avenues[$0,default:[]].append(i) } }
            guard e.form.tier != .highway else { continue }
            if let levels = e.levels {
                if abs(map.ground(e.a)-levels.x)<1.1 { candidate(e.a,levels.x,-1) }
                if abs(map.ground(e.b)-levels.y)<1.1 { candidate(e.b,levels.y,-1) }
            } else if e.form.tier == .collector {
                // Town streets use a terrain-fitted strip. The outer
                // distributors can host a junction even on a tile whose
                // regional approach ends at the first town gate.
                let lift = 0.18+Double(e.form.tier.rawValue)*0.061
                if !blocked(e.a) { candidate(e.a,map.ground(e.a)+lift,-1) }
                if !blocked(e.b) { candidate(e.b,map.ground(e.b)+lift,-1) }
            }
        }
        let components = Self.componentIDs(graph)
        // Keep the original street hierarchy through clipping and junction
        // splits. The index is needed only during this bridge survey.
        var frontages = [Int]()
        if crossTown { frontages.reserveCapacity(graph.segments.count) }
        func streetWidth(_ i:Int) -> Double {
            survey.roads[graph.segments[frontages[i]].road].width
        }
        var visited = [Int](repeating:-1,count:roads.count)
        var shared = Set<Key>()
        edges.reserveCapacity(graph.segments.count+roads.count)
        for (index,s) in graph.segments.enumerated() where !s.footpath {
            guard let (a,b) = Self.clip(s.a,s.b) else { continue }
            let district = components[index]
            districts.insert(district)
            metres[district,default:0] += simd_distance(a,b)
            if survey.roads[s.road].width>=8 {
                candidate(a,map.ground(a)+0.265,district)
                candidate(b,map.ground(b)+0.265,district)
            }
            var split = [(Double,Point)]()
            if !avenues.isEmpty {
                cells(a,b) { key in
                    for i in avenues[key] ?? [] where visited[i] != index {
                        visited[i] = index
                        let e = roads[i]
                        guard let levels = e.levels,
                              let (t,u) = Self.intersection(a,b,e.a,e.b) else { continue }
                        let p = a+(b-a)*t
                        let grade = blend(levels.x,levels.y,u)
                        if abs(grade-map.ground(p)-0.265)>1 || map.isWet(p) { continue }
                        split.append((t,p))
                        cuts[i,default:[]].append((u,p))
                        groups.join(-1,district)
                        if shared.insert(Self.key(p)).inserted {
                            junctions.append(p)
                        }
                    }
                }
            }
            var previous = a
            for (_,q) in split.sorted(by:{ $0.0<$1.0 }) {
                append(previous,q,.metro)
                previous = q
            }
            append(previous,b,.metro)
            if crossTown {
                while frontages.count < edges.count { frontages.append(index) }
            }
        }
        for (i,e) in roads.enumerated() {
            var previous = e.a
            for (_,q) in (cuts[i] ?? []).sorted(by:{ $0.0<$1.0 }) {
                append(previous,q,.regional)
                previous = q
            }
            append(previous,e.b,.regional)
        }
        metroComponents = districts.count
        regionalJunctions = junctions.count
        let unserved = districts.filter { groups.root($0) != -1 }

        // Index collectors, then retain several alternatives per component
        // pair. This keeps a large dense city out of the quadratic regime.
        var byCell = [Cell:[Int]]()
        for i in anchors.indices {
            let k = cell(anchors[i].p)
            byCell[k,default:[]].append(i)
        }
        // Keep separate shortlists at several ranges. A closer anchor
        // often leaves too little run to lift a bridge at 7% grade.
        var prior = [SIMD3<Int>:[Offer]]()
        for i in anchors.indices where unserved.contains(anchors[i].district) {
            let a = anchors[i], k = cell(a.p)
            for x in -4...4 {
                for y in -4...4 {
                    for j in byCell[k &+ Cell(x,y)] ?? [] {
                        let b = anchors[j]
                        if a.district==b.district || (i>j && unserved.contains(b.district)) { continue }
                        let length = simd_distance(a.p,b.p)
                        if length<12 || length>700 || abs(b.y-a.y)>length*0.069 { continue }
                        let pair = SIMD3(min(a.district,b.district),max(a.district,b.district),Int(length/175))
                        if let list = prior[pair], list.count>=12, length>=list.last!.length { continue }
                        prior[pair,default:[]].append(Offer(a:a,b:b,length:length))
                        prior[pair]!.sort { $0.length<$1.length }
                        if prior[pair]!.count>12 { prior[pair]!.removeLast() }
                    }
                }
            }
        }
        let offers = prior.values.flatMap { $0 }.sorted { a,b in
            if a.length != b.length { return a.length < b.length }
            if a.a.p.x != b.a.p.x { return a.a.p.x < b.a.p.x }
            if a.a.p.y != b.a.p.y { return a.a.p.y < b.a.p.y }
            if a.b.p.x != b.b.p.x { return a.b.p.x < b.b.p.x }
            return a.b.p.y < b.b.p.y
        }
        // Do not lay a new unsplit crossing over any other street.
        var obstacles = [Cell:[Int]]()
        if !unserved.isEmpty || crossTown {
            for i in edges.indices {
                cells(edges[i].a,edges[i].b) { obstacles[$0,default:[]].append(i) }
            }
        }
        var planner = RoutePlanner(creeks:map.creeks,waterLevel:map.waterLevel,ground:map.ground)
        // Reserve headroom across the whole profile interval that touches
        // the railway. The rail survey includes the lateral track offsets.
        func allowed(_ sample:RouteSample, allowWater:Bool = false) -> Bool {
            if (sample.water && !allowWater) || sample.level<=sample.ground+0.05 || blocked(sample.point) { return false }
            if let ceiling = railCeiling?(sample.point), sample.level>ceiling { return false }
            return true
        }
        if let railDeck {
            planner.minimumLevel = { p in
                guard let deck = railDeck(p) else { return -.infinity }
                return deck+8.8
            }
        }
        func obstructed(_ offer:Offer) -> Bool {
            let a = offer.a, b = offer.b
            var conflict = false
            // Walk the chord, not its potentially kilometre-wide bounds.
            let n = max(1,Int(ceil(offer.length/275)))
            var start = a.p
            for j in 1...n {
                let end = j==n ? b.p:a.p+(b.p-a.p)*(Double(j)/Double(n))
                // Query beyond cell boundaries for adjacent pavements.
                cells(simd_min(start,end)-16,simd_max(start,end)+16) { key in
                    if conflict { return }
                    for i in obstacles[key] ?? [] {
                        let e = edges[i]
                        if any(simd_min(e.a,e.b) .> simd_max(start,end)+16) ||
                           any(simd_max(e.a,e.b) .< simd_min(start,end)-16) { continue }
                        let clearance = i<frontages.count ? streetWidth(i)*0.5+7.3 : 12.0
                        if Self.conflicts(a.p,b.p,with:e,clearance:clearance) { conflict = true; break }
                    }
                }
                if conflict { break }
                start = end
            }
            return conflict
        }
        func connect(_ offer:Offer,_ route:Route,bridge:Bool,width:Double = 10,tees:[PassTee] = []) {
            let a = offer.a, b = offer.b
            groups.join(a.district,b.district)
            connectors += 1
            if b.district == -1 && shared.insert(Self.key(b.p)).inserted {
                regionalJunctions += 1
                junctions.append(b.p)
            }
            func landing(_ p:Point,_ axis:Point) -> StreetMouths.Landing {
                var result = StreetMouths.Landing()
                let endpoint = Self.key(p)
                for i in obstacles[cell(p)] ?? [] {
                    let edge = edges[i], q: Point
                    if Self.key(edge.a)==endpoint { q = edge.b }
                    else if Self.key(edge.b)==endpoint { q = edge.a }
                    else { continue }
                    let w = i<frontages.count ? streetWidth(i):(connectorWidths[i] ?? 10)
                    result.include(axis:axis,width:width,arm:.init(q-p,max(w,width)))
                }
                return result
            }
            let initial = landing(a.p,simd_normalize(route.samples[1].point-a.p))
            let final = landing(b.p,simd_normalize(route.samples[route.samples.count-2].point-b.p))
            // Tight rail approaches have a much denser engineering profile
            // than other roads. Space supports in metres, not sample count.
            var lastPier = -Double.infinity
            for (u,v) in zip(route.samples,route.samples.dropFirst()) {
                let delta = v.point-u.point, mid = (u.point+v.point)/2
                let slot = edges.count
                append(u.point,v.point,.connector)
                if slot<edges.count {
                    connectorWidths[slot] = width
                    cells(u.point,v.point) { obstacles[$0,default:[]].append(slot) }
                }
                reserve.reserve(mid,19)
                if bridge && max(u.level-u.ground,v.level-v.ground)>1.15 {
                    let yaw = -atan2(delta.x,delta.y)
                    let length = simd_length(delta), axis = delta/length
                    let side = Point(cos(yaw),sin(yaw))
                    let grade = (v.level-u.level)/length
                    // Keep the centre of the deck structurally continuous.
                    // The raised walk and parapet must not extend into a
                    // crossing, even when the first sample is already high.
                    kit.add("block",mid,u.level-1.1-grade*0.065,yaw,width,1,length+0.13,0x9c9589,6,
                            rise:grade*(length+0.13))
                    for sign in [-1.0,1.0] {
                        let lo = max(0,initial.setback(sign)-u.distance)
                        let hi = min(length,route.length-final.setback(-sign)-u.distance)
                        if hi-lo<0.01 { continue }
                        let point = u.point+axis*((lo+hi)/2)
                        let height = u.level+grade*(lo-0.065)
                        let run = hi-lo+0.13
                        kit.add("block",point+side*(sign*(width/2+0.85)),height-1.1,yaw,
                                1.7,1.28,run,0xd4cabc,6,rise:grade*run)
                        kit.add("block",point+side*(sign*(width/2+1.66)),height+0.12,yaw,
                                0.23,1.04,run,0x98978f,6,rise:grade*run)
                    }
                    if u.distance-lastPier>=17 && !u.water && !v.water && !u.creek && !v.creek &&
                        railDeck?(u.point)==nil && u.level-u.ground>2.1 &&
                        preciseRail?(u.point+side*4.5)==nil && preciseRail?(u.point-side*4.5)==nil {
                        lastPier = u.distance
                        kit.add("block",u.point,u.ground-0.8,yaw,8.8,u.level-u.ground-0.2,1.25,
                                0x857f75,6)
                    }
                }
                let local = width<8
                let section = local ? width+3.3:width
                // A profile can have many short samples near a bridge.
                // Measure paint clearance from the actual landing, not
                // from each sample boundary.
                var start = max(0,initial.paint-u.distance)
                var finish = max(0,final.paint-(route.length-v.distance))
                for tee in tees {
                    if tee.at<=u.distance { start = max(start,8-(u.distance-tee.at)) }
                    if tee.at>=v.distance { finish = max(finish,8-(tee.at-v.distance)) }
                }
                func code(_ length:Double) -> Float {
                    if !local { return Float(length) }
                    return StreetMouths.Cut(negative:length,positive:length).packed()
                }
                kit.add("surface",mid,u.level,-atan2(delta.x,delta.y),section,1,simd_length(delta)+(local ? 1.3:0.12),
                        local ? 0x535758:0x505659,local ? 42:(width>=12 ? 31:30),rise:v.level-u.level,
                        trim:.init(code(start),code(finish)))
            }
        }

        // A short continuation of two local streets often closes a seam
        // between surveys. Look on both sides of that seam before resorting
        // to a longer collector. Keep this search out of settled interiors.
        func joinGaps(_ isolated:Set<Int>,limit:Double) {
            guard !isolated.isEmpty else { return }
            let repairs = Self.localGaps(graph,components:components,unserved:isolated,limit:limit)
            for gap in repairs {
                let (p,q) = (gap.a,gap.b)
                if groups.root(p.district)==groups.root(q.district) { continue }
                let pair = SIMD3(min(p.district,q.district),max(p.district,q.district),0)
                if limit<100, let wider = prior[pair]?.first, wider.length<gap.length+22 { continue }
                let a = Anchor(p:p.p,y:map.ground(p.p)+0.265,district:p.district)
                let b = Anchor(p:q.p,y:map.ground(q.p)+0.265,district:q.district)
                let offer = Offer(a:a,b:b,length:gap.length)
                guard !obstructed(offer),
                      let path = planner.profile([a.p,b.p],start:a.y,end:b.y),
                      path.samples.allSatisfy({ allowed($0) && !$0.creek && $0.level-$0.ground<1.4 }) else { continue }
                connect(offer,path,bridge:false,width:7.6)
            }
        }

        joinGaps(unserved,limit:95)

        // Dry alternatives are considered first. Crossing an inland channel
        // only makes sense if the two components would still be isolated.
        // Require dry approaches and a single span of at most 220 metres.
        var bridges = [(offer:Offer,route:Route)]()
        for offer in offers {
            let a = offer.a, b = offer.b
            if groups.root(a.district)==groups.root(b.district) || obstructed(offer) { continue }
            guard let path = planner.profile([a.p,b.p],start:a.y,end:b.y),
                  path.samples.allSatisfy({ p in
                      allowed(p)
                  }) else { continue }
            if path.usesStructure {
                let wet = path.samples.indices.filter { path.samples[$0].creek }
                guard let first = wet.first, let last = wet.last, first>0,
                      last-first+1==wet.count, wet.count<=10,
                      path.samples[first-1].distance>55,
                      path.length-path.samples[last].distance>55,
                      path.samples.allSatisfy({ $0.level-$0.ground<15 }) else { continue }
                bridges.append((offer,path))
            } else if path.samples.allSatisfy({ $0.level<$0.ground+2.7 }) {
                connect(offer,path,bridge:false)
            }
        }
        // RoutePlanner prices the wet section at ten times the dry cost.
        // Re-check against streets laid since the initial shortlist.
        for (offer,path) in bridges.sorted(by:{ $0.route.cost<$1.route.cost }) {
            if groups.root(offer.a.district)==groups.root(offer.b.district) || obstructed(offer) { continue }
            connect(offer,path,bridge:true)
            bridgeConnectors += 1
        }
        // Local grants can be too few to span a channel or a greenway.
        // Survey a second family of longer chords only for detached pieces.
        // Retain distinct approaches so a blocked shortest line does not
        // eliminate the entire district from consideration.
        var sizes = [Int:Double]()
        for district in districts.sorted() {
            sizes[groups.root(district),default:0] += metres[district,default:0]
        }
        if !roads.isEmpty && sizes.keys.contains(where:{ $0 != -1 }) {
            var buckets = [Cell:[Int]](), seen = Set<SIMD3<Int>>()
            var pool = [Int]()
            for i in anchors.indices {
                let a = anchors[i], root = groups.root(a.district)
                let k = cell(a.p)
                let step = root == -1 ? 105.0:72.0
                let q = SIMD3(Int(floor(a.p.x/step)),Int(floor(a.p.y/step)),root)
                if seen.insert(q).inserted {
                    buckets[k,default:[]].append(i)
                    if root != -1 { pool.append(i) }
                }
            }
            var nearby = [SIMD3<Int>:[Offer]]()
            for i in pool {
                let a = anchors[i], k = cell(a.p), home = groups.root(a.district)
                let radius = sizes[home,default:0]>14000 ? 14:6
                for x in -radius...radius {
                    for y in -radius...radius {
                        guard let list = buckets[k &+ Cell(x,y)] else { continue }
                        for j in list {
                            let b = anchors[j], other = groups.root(b.district)
                            guard home != other, other == -1 || j>i else { continue }
                            let r = simd_distance(a.p,b.p)
                            guard r>=12, r<=Double(radius*180), abs(a.y-b.y)<r*0.069 else { continue }
                            let key = SIMD3(min(home,other),max(home,other),Int(r/235))
                            if let prior = nearby[key], prior.count>=24, r>=prior.last!.length { continue }
                            let f = Offer(a:a,b:b,length:r)
                            if obstructed(f) { continue }
                            nearby[key,default:[]].append(f)
                            nearby[key]!.sort { $0.length<$1.length }
                            if nearby[key]!.count>24 { nearby[key]!.removeLast() }
                        }
                    }
                }
            }
            let alternatives = nearby.values.flatMap { $0 }.sorted { a,b in
                if a.length != b.length { return a.length < b.length }
                if a.a.p.x != b.a.p.x { return a.a.p.x < b.a.p.x }
                if a.a.p.y != b.a.p.y { return a.a.p.y < b.a.p.y }
                if a.b.p.x != b.b.p.x { return a.b.p.x < b.b.p.x }
                return a.b.p.y < b.b.p.y
            }
            var links = [(Offer,Route)]()
            for offer in alternatives {
                let a = offer.a, b = offer.b
                if groups.root(a.district)==groups.root(b.district) || obstructed(offer) { continue }
                guard let path = planner.profile([a.p,b.p],start:a.y,end:b.y),
                      path.samples.allSatisfy({ p in
                          allowed(p) && p.level-p.ground<22
                      }) else { continue }
                if path.usesStructure || path.samples.contains(where:{ $0.level-$0.ground>2.7 }) {
                    guard path.cost<8000 else { continue }
                    links.append((offer,path))
                } else {
                    connect(offer,path,bridge:false)
                }
            }
            for (offer,path) in links.sorted(by:{ $0.1.cost<$1.1.cost }) {
                if groups.root(offer.a.district)==groups.root(offer.b.district) || obstructed(offer) { continue }
                connect(offer,path,bridge:true)
                bridgeConnectors += 1
            }
        }
        // Rescue smaller fragments where collector chords failed the
        // grade or pavement checks. Keep these links local and dry.
        joinGaps(unserved.filter { groups.root($0) != -1 },limit:420)
        // A satellite can be kilometres from the nearest subdivision. For
        // a substantial detached town, compare a few priced interurban
        // corridors. Keep the same engineering and collision constraints
        // as local links, including the water penalty and legal ramps.
        var remaining = [Int:Double]()
        for id in districts.sorted() {
            let root = groups.root(id)
            if root != -1 { remaining[root,default:0] += metres[id,default:0] }
        }
        for id in remaining.keys.sorted() where remaining[id,default:0]>18000 && groups.root(id) != -1 {
            // A large highland district needs finer access sampling to find
            // the few contour alignments that clear both neighbourhoods.
            let spacing = remaining[id,default:0]>64000 ? 48.0 : 124
            var rim = [Anchor](), through = [Anchor](), sites = Set<SIMD3<Int>>()
            for a in anchors {
                let root = groups.root(a.district)
                if root != -1 && root != id { continue }
                let spot = SIMD3(Int(floor(a.p.x/spacing)),Int(floor(a.p.y/spacing)),root)
                if sites.contains(spot) || blocked(a.p) { continue }
                sites.insert(spot)
                if root == id { rim.append(a) } else { through.append(a) }
            }
            guard !through.isEmpty && !rim.isEmpty else { continue }
            // Restrict the inner search to the part of the through network
            // within range of each square kilometre of the detached town.
            func square(_ a:Anchor) -> Cell { Cell(Int(floor(a.p.x/1000)),Int(floor(a.p.y/1000))) }
            rim.sort { a,b in
                let u = square(a), v = square(b)
                return u.x==v.x ? u.y<v.y : u.x<v.x
            }
            var options = [Offer](), contour = [Offer]()
            var previous:Cell?, nearby = [Int]()
            for a in rim {
                let block = square(a)
                if previous != block {
                    let center = Point(Double(block.x)*1000+500,Double(block.y)*1000+500)
                    nearby = through.indices.filter { simd_distance_squared(through[$0].p,center)<13710*13710 }
                    previous = block
                }
                var closest = 13000.0*13000.0
                var landing:Anchor?
                var sidehill = 6500.0*6500.0
                var shelf:Anchor?
                for index in nearby {
                    let b = through[index]
                    let r = simd_distance_squared(a.p,b.p)
                    if r<closest { closest = r; landing = b }
                    // On a hillside the nearest street is often across the
                    // fall line. Keep an independent contour alternative
                    // that can climb over a longer, gently sloping chord.
                    guard r<sidehill, r>550*550, abs(b.y-a.y)<0.069*sqrt(r) else { continue }
                    let step = (b.p-a.p)/15, rise = 0.073*sqrt(r)/15
                    var y = a.y, feasible = true
                    for k in 1...15 {
                        let h = map.ground(a.p+step*Double(k))
                        if abs(h-y)>rise { feasible = false; break }
                        y = h
                    }
                    if feasible {
                        let test = Offer(a:a,b:b,length:sqrt(r))
                        if !obstructed(test) { sidehill = r; shelf = b }
                    }
                }
                if let b = shelf { contour.append(Offer(a:a,b:b,length:sqrt(sidehill))) }
                if let b = landing {
                    options.append(Offer(a:a,b:b,length:sqrt(closest)))
                }
            }
            var chosen:(Offer, Route)?
            // The coarse pass only ranks candidates. The full profile is
            // authoritative for gradients, clearances and water crossings.
            for f in contour.sorted(by:{ $0.length<$1.length }).prefix(64) {
                if f.length >= (chosen?.1.cost ?? .infinity) { break }
                guard let path = planner.profile([f.a.p,f.b.p],start:f.a.y,end:f.b.y),
                      path.cost < (chosen?.1.cost ?? f.length*1.7),
                      path.samples.allSatisfy({ p in
                          allowed(p) &&
                          p.level-p.ground<22
                      }) else { continue }
                chosen = (f,path)
            }
            var tested = [Point]()
            for f in options.sorted(by:{ $0.length<$1.length }).prefix(96) {
                if f.length<500 || f.length>(chosen?.1.cost ?? .infinity) { continue }
                if tested.contains(where:{ simd_distance_squared(f.a.p,$0)<210*210 }) { continue }
                let a = f.a, b = f.b
                if obstructed(f) { continue }
                tested.append(a.p)
                let axis = (b.p-a.p)/f.length
                if let path = planner.route(a.p,b.p,start:a.y,end:b.y,depart:axis,arrive:-axis),
                   path.cost < (chosen?.1.cost ?? min(f.length*2.8,17000)),
                   path.samples.allSatisfy({ p in
                       allowed(p) &&
                       p.level-p.ground<22 && max(abs(p.point.x),abs(p.point.y))<CruiseColumn.width/2-20
                   }) {
                    var crossing = false
                    for (u,v) in zip(path.samples,path.samples.dropFirst()) {
                        let part = Offer(a:Anchor(p:u.point,y:u.level,district:a.district),
                                         b:Anchor(p:v.point,y:v.level,district:b.district),
                                         length:simd_distance(u.point,v.point))
                        if obstructed(part) { crossing = true; break }
                    }
                    if !crossing { chosen = (f,path) }
                }
                if tested.count>=4 { break }
            }
            // Reserve the multi-source search for large isolated districts
            // where both direct profiles and the usual detours failed.
            if chosen == nil, let demand = remaining[id], demand > 300000, options.count>=2 {
                chosen = Self.mountainPass(from:rim,to:through,district:id,budget:min(28000,demand*0.045),
                                           map:map,planner:planner,blocked:blocked,obstructed:obstructed,
                                           allowed:{ allowed($0) })
            }
            if let (f,path) = chosen {
                let elevated = path.usesStructure || path.samples.contains { $0.level-$0.ground>2.7 }
                let tees = Self.passAccess(path,district:f.a.district,planner:planner,nearby:{ p in
                    let k = cell(p)
                    var points = [Anchor]()
                    for dx in -1...1 { for dz in -1...1 {
                        for i in byCell[k &+ Cell(dx,dz)] ?? [] { points.append(anchors[i]) }
                    } }
                    return points
                },obstructed:{ branch in
                    let p = branch.a.p, key = Self.key(p)
                    let arms = (obstacles[cell(p)] ?? []).filter {
                        Self.key(edges[$0].a)==key || Self.key(edges[$0].b)==key
                    }
                    return arms.count>=4 || obstructed(branch)
                },allowed:{ allowed($0) })
                connect(f,path,bridge:elevated,tees:tees)
                for tee in tees {
                    tee.foundation(&kit)
                    connect(tee.offer,tee.route,bridge:false)
                }
                if elevated { bridgeConnectors += 1 }
            }
        }
        // Being connected through a remote highway is little help to
        // neighbours on opposite banks. Keep a few local crossings where
        // every existing path exits a generous neighbourhood of the span.
        if crossTown && !obstacles.isEmpty {
            func nearbyPath(_ f:Offer, spacing:Double, byLand:Bool = false) -> Bool {
                let mid = (f.a.p+f.b.p)/2
                let r = max(spacing,f.length*1.17)
                let goal = Self.key(f.b.p)
                var queue = [f.a.p], seen: Set<Key> = [Self.key(f.a.p)]
                var cursor = 0
                while cursor<queue.count {
                    let p = queue[cursor], key = Self.key(p)
                    cursor += 1
                    for i in obstacles[cell(p)] ?? [] {
                        let edge = edges[i], q:Point
                        if Self.key(edge.a)==key { q = edge.b }
                        else if Self.key(edge.b)==key { q = edge.a }
                        else { continue }
                        if byLand && edge.kind == .connector && map.isWet(q) { continue }
                        if Self.key(q)==goal { return true }
                        if simd_distance_squared(q,mid)<r*r && seen.insert(Self.key(q)).inserted {
                            queue.append(q)
                        }
                    }
                }
                return false
            }
            // Trace the likely through movement beyond the landing. A wide
            // first block that ends in a tight turn onto a side street is a
            // worse feeder than several blocks of continuous main street.
            struct Approach {
                var cost: Double
                // Indices into the final survey. Non-nil only when a
                // collector actually leads to a major avenue.
                var feeder: [Int]?
            }
            func continuation(_ p:Point,_ q:Point, edge:Int) -> Approach {
                guard edge<frontages.count,streetWidth(edge)>=9.5 else { return Approach(cost:0.8) }
                var a = p,b = q,current = edge,run = 0.0,cost = 0.0
                var segments = [Int](), feeder:[Int]?
                for _ in 0..<16 {
                    let w = streetWidth(current)
                    if w>=12 && feeder==nil { feeder = segments }
                    segments.append(frontages[current])
                    let length = min(420-run,simd_distance(a,b))
                    cost += length*(w>=12 ? 0:0.16)/420
                    run += length
                    if run>=419.99 { break }
                    let axis = simd_normalize(b-a), key = Self.key(b)
                    var next: (Point, Int, Double)?
                    for index in obstacles[cell(b)] ?? [] where index<frontages.count {
                        let e = edges[index], r:Point
                        if Self.key(e.a)==key { r = e.b }
                        else if Self.key(e.b)==key { r = e.a }
                        else { continue }
                        let cosine = simd_dot(axis,simd_normalize(r-b))
                        guard streetWidth(index)>=9.5,cosine >= -0.1 else { continue }
                        let turn = (1-cosine)*(cosine<0.5 ? 0.52:0.22)
                        if turn < (next?.2 ?? .infinity) { next = (r,index,turn) }
                    }
                    guard let step = next else { cost += 0.46; break }
                    cost += step.2
                    a = b; b = step.0; current = step.1
                }
                return Approach(cost:min(0.75,cost+(feeder==nil ? 0.17:0)),feeder:feeder)
            }
            func approach(_ p:Point,_ axis:Point, straight:Bool = false) -> Approach? {
                let endpoint = Self.key(p)
                var count = 0, best:Approach?
                for i in obstacles[cell(p)] ?? [] {
                    let e = edges[i], q:Point
                    if Self.key(e.a)==endpoint { q = e.b }
                    else if Self.key(e.b)==endpoint { q = e.a }
                    else { continue }
                    count += 1
                    let cosine = simd_dot(simd_normalize(q-p),axis)
                    // No five-way intersection or shallow overlapping fork.
                    if count>3 || cosine>0.83 { return nil }
                    if straight && cosine > -0.944 { continue }
                    let turn = 0.32*(1+cosine)
                    if turn >= (best?.cost ?? .infinity) { continue }
                    var arm = straight ? Approach(cost:0):continuation(p,q,edge:i)
                    arm.cost += turn
                    if arm.cost < (best?.cost ?? .infinity) { best = arm }
                }
                return best
            }
            func junctionCost(_ f:Offer) -> Double? {
                let axis = (f.b.p-f.a.p)/f.length
                guard let a = approach(f.a.p,axis),let b = approach(f.b.p,-axis) else { return nil }
                return 1+a.cost+b.cost
            }
            // The ramps to a sea-level river may each need over 300 m
            // before the road reaches its navigable deck. A landing can
            // therefore be several blocks back from the actual bank.
            // Cache a conservative shore survey once per occupied cell.
            var banks = shorelineSurvey
            // Survey a secondary landing on the last ordinary street
            // of a peninsula. The collector grid often stops a block too
            // early, leaving a whole bank inaccessible for short trips.
            // These local approaches are only for bank-to-bank links.
            var landings = anchors
            var shoreline = Set<Cell>()
            for (i,e) in graph.segments.enumerated() where !e.footpath && survey.roads[e.road].width<8 {
                let district = components[i]
                if groups.root(district) != -1 { continue }
                for p in [e.a,e.b] {
                    guard max(abs(p.x),abs(p.y))<CruiseColumn.width/2-85,
                          !seen.contains(Self.key(p)), banks.closeToWater(cell(p),map:map) else { continue }
                    let lane = Cell(Int(floor(p.x/65)),Int(floor(p.y/65)))
                    guard shoreline.insert(lane).inserted else { continue }
                    landings.append(Anchor(p:p,y:map.ground(p)+0.265,district:district))
                }
            }
            var bins = [Cell:[Int]](), occupied = Set<SIMD3<Int>>()
            // Spend the crossing budget first where employment and homes
            // generate the most local trips. The engineering cost (including
            // the water multiplier) still breaks ties within each district.
            let limit = min(64,14+Int(districts.sorted().reduce(0.0) { $0+metres[$1,default:0] }/275000))
            var possible = [(span:Offer, path:Route, priority:Double, spacing:Double, tidal:Bool)]()
            for i in landings.indices {
                let a = landings[i]
                if a.district == -1 || groups.root(a.district) != -1 { continue }
                let c = cell(a.p)
                let shore = banks.closeToWater(c,map:map)
                let spacing = shore ? 52.0:90.0
                let bucket = SIMD3(Int(floor(a.p.x/spacing)),Int(floor(a.p.y/spacing)),shore ? 1:0)
                if !occupied.insert(bucket).inserted { continue }
                let nearBarrier = shore || [Point(155,0),Point(0,155),Point(110,110),Point(110,-110),
                                            Point(260,0),Point(0,260)].contains { step in
                    map.isWet(a.p+step) || map.isWet(a.p-step) ||
                    railDeck?(a.p+step) != nil || railDeck?(a.p-step) != nil
                }
                if !nearBarrier { continue }
                let reach = shore ? 9:4
                for x in -reach...reach {
                    for y in -reach...reach {
                        for j in bins[c &+ Cell(x,y)] ?? [] {
                            let b = landings[j], mid = (a.p+b.p)/2
                            let length = simd_distance(a.p,b.p)
                            guard length>180, length<1550, abs(a.y-b.y)<length*0.07 else { continue }
                            let wet = map.isWet(mid)
                            guard wet || (i<anchors.count && length<715 && railDeck?(mid) != nil) else { continue }
                            let f = Offer(a:a,b:b,length:length)
                            guard !obstructed(f), let path = planner.profile([a.p,b.p],start:a.y,end:b.y),
                                  path.cost<(wet ? 8800:4700) else { continue }
                            let tidal = wet && path.samples.contains { $0.water }
                            guard path.samples.allSatisfy({ p in
                                allowed(p,allowWater:tidal) && p.level-p.ground<(tidal ? 36:22)
                            }) else { continue }
                            // A long chord is justified only over a single
                            // channel, with room for both approaches. Avoid
                            // open water or roads trailing along the shore.
                            if tidal || length>=715 {
                                let channel = path.samples.filter { $0.water || $0.creek }
                                guard let first = channel.first, let last = channel.last,
                                      first.distance>70, length-last.distance>70,
                                      last.distance-first.distance<min(length*0.64,720),
                                      last.distance-first.distance<Double(channel.count+2)*22 else { continue }
                            }
                            let field = map.cruise.map { $0.metro.sample(mid+$0.origin) }
                            let demand = 0.74*(field?.density ?? 0)+0.26*(field?.jobs ?? 0)
                            let spacing = wet ? 1090-380*demand:1400-620*demand
                            guard let junctions = wet ? junctionCost(f):1 else { continue }
                            // Narrow creeks have many cheap alternatives. Give wider
                            // waterways some representation without removing the
                            // structure cost or the test for a nearby alternative.
                            let channel = path.samples.reduce(0) { $0 + ($1.creek || $1.water ? 1:0) }
                            let scarcity = 1 + min(0.7,0.06*Double(channel))
                            let priority = path.cost*junctions/((1+2*demand)*scarcity)
                            possible.append((f,path,priority,spacing,tidal))
                        }
                    }
                }
                bins[c,default:[]].append(i)
            }
            // Do not spend the whole budget on inexpensive rail crossings
            // upstream of a wide river. Allow extra links to a peninsula
            // where two nearby bridges serve independent banks. A walk
            // through all existing roads still rules out needless spans.
            var banksToServe = [Anchor]()
            var built = [Point](), tidalSpans = 0, inlandSpans = 0
            let tidalLimit = max(3,limit/5)
            let inlandLimit = limit+limit/2
            // Reserve the scarce approaches to high navigation decks
            // before laying smaller links that could sever their ramps.
            let ranked = possible.sorted { a,b in
                if a.tidal != b.tidal { return a.tidal }
                return a.priority<b.priority
            }
            for (f,path,_,spacing,major) in ranked {
                let mid = (f.a.p+f.b.p)/2
                let water = map.isWet(mid)
                if major {
                    if tidalSpans>=tidalLimit { continue }
                } else if water {
                    if inlandSpans>=inlandLimit { continue }
                } else if built.count-tidalSpans-inlandSpans>=limit { continue }
                let separation = water ? max(410,f.length*0.65):spacing
                if built.contains(where:{simd_distance_squared($0,mid)<separation*separation}) ||
                   obstructed(f) || nearbyPath(f,spacing:spacing) { continue }
                if water && (junctionCost(f)==nil || !Self.crossesChannel(f.a.p,f.b.p,wet:map.isWet)) { continue }
                // Carry the wider cross section to existing main roads on
                // both banks. A side street alone cannot justify four lanes.
                var width = 10.0
                if major {
                    let axis = (f.b.p-f.a.p)/f.length
                    if let left = approach(f.a.p,axis)?.feeder, let right = approach(f.b.p,-axis)?.feeder {
                        arterialApproaches.formUnion(left)
                        arterialApproaches.formUnion(right)
                        width = 12.6
                    }
                }
                connect(f,path,bridge:true,width:width)
                built.append(mid)
                if water { banksToServe += [f.a,f.b] }
                if major { tidalSpans += 1 } else if water { inlandSpans += 1 }
                bridgeConnectors += 1
                crossTownLinks += 1
                if built.count>=limit+tidalLimit+inlandLimit { break }
            }
            // A bridge may leave two streets on its own bank facing each
            // other across an unbuilt strip. Complete only aligned ends
            // where the existing local trip would have to leave the bank.
            // The dry route must fit the ground without any new structure.
            for a in banksToServe {
                let c = cell(a.p)
                var choice:(Offer,Route)?
                for x in -7...7 {
                    for y in -7...7 {
                        for i in bins[c &+ Cell(x,y)] ?? [] {
                            let b = landings[i], length = simd_distance(a.p,b.p)
                            guard length>170, length<(choice?.1.cost ?? 1260),
                                  abs(a.y-b.y)<length*0.07 else { continue }
                            let axis = (b.p-a.p)/length
                            guard approach(a.p,axis,straight:true) != nil,
                                  approach(b.p,-axis,straight:true) != nil else { continue }
                            let f = Offer(a:a,b:b,length:length)
                            guard !obstructed(f),
                                  let route = planner.profile([a.p,b.p],start:a.y,end:b.y),
                                  route.cost<(choice?.1.cost ?? 1260),
                                  route.samples.allSatisfy({ allowed($0) && !$0.creek && $0.level-$0.ground<2.7 }),
                                  !nearbyPath(f,spacing:780,byLand:true) else { continue }
                            choice = (f,route)
                        }
                    }
                }
                if let (offer,path) = choice {
                    connect(offer,path,bridge:false)
                    crossTownLinks += 1
                }
            }
            var promoted = Set<Int>()
            Self.localContinuity(roads:roads,anchors:anchors,map:map,planner:planner,preciseRail:preciseRail,
                                 survey:survey,graph:graph,components:components,collectorApproaches:&promoted,blocked:blocked,allowed:{ allowed($0) },neighbours:{ p in
                let key = Self.key(p)
                return (obstacles[cell(p)] ?? []).compactMap { i in
                    let e = edges[i]
                    if Self.key(e.a)==key { return e.b }
                    if Self.key(e.b)==key { return e.a }
                    return nil
                }
            },obstructed:obstructed,nearby:{ nearbyPath($0,spacing:$1) }) { offer,path in
                let elevated = path.samples.contains { $0.level-$0.ground>2.7 }
                connect(offer,path,bridge:elevated)
                if elevated { bridgeConnectors += 1 }
                crossTownLinks += 1
            }
            collectorApproaches.formUnion(promoted)
        }
        for id in districts.sorted() {
            let length = metres[id,default:0]
            metroMetres += length
            if groups.root(id) == -1 {
                servedComponents += 1
                servedMetres += length
            }
        }
        if servedComponents<districts.count {
            for i in components.indices where groups.root(components[i]) != -1 { detached.insert(i) }
        }
        // A detached settlement is allowed where no safe crossing exists.
        // Verify the welds themselves instead of requiring a road over water.
        var incidence = [Key:UInt8]()
        if !junctions.isEmpty {
            for edge in edges {
                let a = Self.key(edge.a), b = Self.key(edge.b)
                let mask: UInt8 = edge.kind == .regional ? 1:2
                if shared.contains(a) { incidence[a,default:0] |= mask }
                if shared.contains(b) { incidence[b,default:0] |= mask }
            }
        }
        isValid = shared.allSatisfy { incidence[$0]==3 }
    }

    /// Apply the same edits to the parcel survey and the measured network.
    /// Only served, unsplit streets can change. Unserved length is invariant.
    mutating func adopt(_ plan:TurningCourt.Plan, graph:inout CitySurvey.Graph) -> TurningCourt.Frontages {
        guard !plan.heads.isEmpty || !plan.removed.isEmpty else { return .init() }
        var changed = Set<Int>(), omit = Set<Int>()
        var segments = [CitySurvey.Graph.Segment]()
        var broad = Set<Int>(), promoted = Set<Int>(), unserved = Set<Int>()
        segments.reserveCapacity(graph.segments.count-plan.removed.count)
        for (i,old) in graph.segments.enumerated() {
            let drop = plan.removed.contains(i)
            let next = plan.replacements[i] ?? old
            if drop || plan.replacements[i] != nil {
                let slot = plan.slots[i]
                let reduction = simd_distance(old.a,old.b)-(drop ? 0:simd_distance(next.a,next.b))
                metroMetres -= reduction
                servedMetres -= reduction
                changed.insert(old.road)
                if drop { omit.insert(slot); continue }
                edges[slot] = Edge(next.a,next.b,.metro)
            }
            if arterialApproaches.contains(i) { broad.insert(segments.count) }
            if collectorApproaches.contains(i) { promoted.insert(segments.count) }
            if detached.contains(i) { unserved.insert(segments.count) }
            segments.append(next)
        }
        detached = unserved
        arterialApproaches = broad
        collectorApproaches = promoted
        dropEdges(omit)
        graph = .init(segments:segments,occupied:graph.occupied,components:graph.components)
        turningCourts = plan.heads
        return .init(changed,graph,heads:plan.heads)
    }

    private mutating func dropEdges(_ omit:Set<Int>) {
        guard !omit.isEmpty else { return }
        var widths = [Int:Double](), count = 0
        for i in edges.indices where !omit.contains(i) {
            if let w = connectorWidths[i] { widths[count] = w }
            if i != count { edges[count] = edges[i] }
            count += 1
        }
        edges.removeLast(omit.count)
        connectorWidths = widths
    }

    mutating func alignBridges(_ survey:CitySurvey, graph:inout CitySurvey.Graph, parks:Set<Int>,
                               frontages:inout TurningCourt.Frontages,clear:(Point,Point)->Bool) -> [Int:Double] {
        let changes = bridgeAlignments(survey,graph:graph,parks:parks,clear:clear)
        var retired = Set(changes.map { graph.segments[$0.segment].road })
        var widths = [Int:Double]()
        var lines = graph.segments
        for e in changes {
            let old = lines[e.segment], road = lines[e.collector].road
            // Carry the collector width and markings through the final
            // block to the avenue. Keep the original ID for lot access.
            widths[e.approach] = max(widths[e.approach] ?? 0,survey.roads[road].width)
            collectorApproaches.insert(e.approach)
            let delta = simd_distance(e.landing,e.junction)-simd_distance(old.a,old.b)
            metroMetres += delta
            servedMetres += delta
            edges[e.slot] = Edge(e.landing,e.junction,.metro)
            lines[e.segment] = .init(a:e.landing,b:e.junction,road:road,component:old.component,footpath:false)
            lines.append(.init(a:old.a,b:old.b,road:old.road,component:old.component,footpath:true))
        }
        if !changes.isEmpty {
            graph = .init(segments:lines,occupied:graph.occupied,components:graph.components)
        }
        let curves = bridgeCurves(survey,graph:graph,parks:parks,clear:clear)
        for curve in curves {
            // Reuse graph slots so all unrelated connector and approach
            // indices remain stable. The pedestrian frontage now has curbs.
            let walk = lines[curve.segments.last!]
            var delta = 0.0
            for index in curve.segments {
                let s = lines[index]
                retired.insert(s.road)
                if !s.footpath { delta -= simd_distance(s.a,s.b) }
            }
            for (j,pair) in zip(curve.points,curve.points.dropFirst()).enumerated() {
                let (a,b) = pair
                let i = j<curve.segments.count ? curve.segments[j]:lines.count
                let next = CitySurvey.Graph.Segment(a:a,b:b,road:walk.road,component:walk.component,footpath:false)
                if i==lines.count { lines.append(next) } else { lines[i] = next }
                if j<curve.slots.count { edges[curve.slots[j]] = Edge(a,b,.metro) }
                else { append(a,b,.metro) }
                widths[i] = j==0 ? curve.inletWidth:curve.deckWidth
                collectorApproaches.insert(i)
                delta += simd_distance(a,b)
            }
            metroMetres += delta
            servedMetres += delta
        }
        if !curves.isEmpty {
            graph = .init(segments:lines,occupied:graph.occupied,components:graph.components)
        }
        var omit = Set<Int>()
        for edit in parkWalks(survey,graph:graph,parks:parks) {
            let old = lines[edit.segment], length = simd_distance(old.a,old.b)
            lines[edit.segment] = .init(a:old.a,b:old.b,road:old.road,component:old.component,footpath:true)
            retired.insert(old.road)
            omit.insert(edit.slot)
            metroMetres -= length
            servedMetres -= length
        }
        dropEdges(omit)
        detached.removeAll()
        guard !retired.isEmpty else { return [:] }
        graph = .init(segments:lines,occupied:graph.occupied,components:graph.components)
        frontages.refresh(retired,graph:graph)
        return widths
    }
}
