import Foundation
import simd

/// Compact, routable centrelines. All coordinates are relative to the owner
/// tile. Quantisation welds roundoff at surveyed T junctions and tile seams.
/// Crossing a line in projection alone never creates an edge in this graph.
struct StreetNetworkMap {
    enum Kind: UInt8 { case regional, metro, connector }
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
    private(set) var regionalJunctions = 0
    private(set) var connectors = 0
    private(set) var bridgeConnectors = 0
    private(set) var metroComponents = 0
    private(set) var servedComponents = 0
    private(set) var metroMetres = 0.0
    private(set) var servedMetres = 0.0
    private(set) var isValid = true
    private(set) var junctions = [Point]()

    init(regional: [RoadEdge]) {
        for e in regional { append(e.a,e.b,.regional) }
    }

    private mutating func append(_ a: Point,_ b: Point,_ kind: Kind) {
        let edge = Edge(a,b,kind)
        if edge.valid { edges.append(edge) }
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
        var queue = [start], parent = [start:start], cursor = 0
        while cursor<queue.count {
            let p = queue[cursor]
            cursor += 1
            if p==goal {
                var points = [goal], node = goal
                while node != start {
                    guard let previous = parent[node] else { return nil }
                    node = previous
                    points.append(node)
                }
                return points.reversed()
            }
            for q in links[p] ?? [] where parent[q]==nil {
                parent[q] = p
                queue.append(q)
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
        guard x>=0,x<=1,y>=0,y<=1 else { return nil }
        return (x,y)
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

    private struct Anchor {
        let p: Point
        let y: Double
        let district: Int  // -1 is the regional road system
    }
    private struct Offer {
        let a, b: Anchor
        let length: Double
    }

    /// Intersect old at-grade avenues with later subdivisions, splitting
    /// both routes at each shared node. A short collector can then close a
    /// gap across undeveloped land, but never tunnel through occupied lots.
    init(regional roads:[RoadEdge], survey: CitySurvey, graph: CitySurvey.Graph,
         map: Landscape, blocked:(Point)->Bool, reserve:inout Clearing, kit:inout CivicBatch) {
        typealias Cell = SIMD2<Int>
        func cell(_ p:Point) -> Cell { Cell(Int(floor(p.x/180)),Int(floor(p.y/180))) }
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
        if !offers.isEmpty {
            for i in edges.indices {
                cells(edges[i].a,edges[i].b) { obstacles[$0,default:[]].append(i) }
            }
        }
        let planner = RoutePlanner(creeks:map.creeks,waterLevel:map.waterLevel,ground:map.ground)
        func obstructed(_ offer:Offer) -> Bool {
            let a = offer.a, b = offer.b
            var conflict = false
            cells(a.p,b.p) { key in
                if conflict { return }
                for i in obstacles[key] ?? [] {
                    let e = edges[i]
                    if let (t,_) = Self.intersection(a.p,b.p,e.a,e.b),
                       min(t,1-t)*offer.length>2 { conflict = true; break }
                }
            }
            return conflict
        }
        func connect(_ offer:Offer,_ route:Route,bridge:Bool) {
            let a = offer.a, b = offer.b
            groups.join(a.district,b.district)
            connectors += 1
            if b.district == -1 && shared.insert(Self.key(b.p)).inserted {
                regionalJunctions += 1
                junctions.append(b.p)
            }
            for (u,v) in zip(route.samples,route.samples.dropFirst()) {
                let delta = v.point-u.point, mid = (u.point+v.point)/2
                let slot = edges.count
                append(u.point,v.point,.connector)
                if slot<edges.count {
                    cells(u.point,v.point) { obstacles[$0,default:[]].append(slot) }
                }
                reserve.reserve(mid,19)
                if bridge {
                    let yaw = -atan2(delta.x,delta.y)
                    kit.add("block",mid,u.level-1.1,yaw,10.4,1,simd_length(delta)+0.13,
                            0x9c9589,6,rise:v.level-u.level)
                    if !u.creek && !v.creek && u.level-u.ground>2.1 {
                        kit.add("block",u.point,u.ground-0.8,yaw,8.8,u.level-u.ground-0.2,1.25,
                                0x857f75,6)
                    }
                }
                kit.add("surface",mid,u.level,-atan2(delta.x,delta.y),10,1,simd_length(delta)+0.12,
                        0x505659,30,rise:v.level-u.level)
            }
        }

        // Dry alternatives are considered first. Crossing an inland channel
        // only makes sense if the two components would still be isolated.
        // Require dry approaches and a single span of at most 220 metres.
        var bridges = [(offer:Offer,route:Route)]()
        for offer in offers {
            let a = offer.a, b = offer.b
            if groups.root(a.district)==groups.root(b.district) || obstructed(offer) { continue }
            guard let path = planner.profile([a.p,b.p],start:a.y,end:b.y),
                  path.samples.allSatisfy({ p in
                      !blocked(p.point) && !p.water && p.level>p.ground+0.05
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
        for id in districts.sorted() {
            let length = metres[id,default:0]
            metroMetres += length
            if groups.root(id) == -1 {
                servedComponents += 1
                servedMetres += length
            }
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
}
