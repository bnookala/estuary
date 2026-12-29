import Foundation
import simd

/// Local airport coordinates in metres. Each stand's lead-in runs between
/// its nose stop and its entry on the through-taxilane network.
struct AirportNetwork {
    struct Stand {
        let nose, entry: Point
        let isContact: Bool
    }
    struct Lane {
        let a,b: Point
        let name: String
    }

    let stands: [Stand]
    let lanes: [Lane]
    private let routes: [Routes]
    private let links: [[Point]]

    init(plan: AirportPlan, model: SiteModel) {
        var sections = [Section]()
        var positions = [Stand]()
        // The existing paint widths distinguish through routes, apron
        // centre lines, lead-ins, stop bars and hold lines. Capture the
        // actual geometry rather than inferring lanes from terminal types.
        func collect(_ p:SiteModel.Part) {
            guard p.mesh == "surface", p.color == 0xffc548, p.level == 0,
                  p.depth >= 1.15, p.depth <= 1.65, p.width > 0.1 else { return }
            let cap = p.depth == 1.57 && p.y == 0.40 ? 0.5:0.1
            let h = p.axis*((p.width-cap)/2)
            let a = p.position-h, b = p.position+h
            if p.depth == 1.3 {
                positions.append(Stand(nose:a,entry:b,isContact:true))
            } else if p.depth == 1.4 || p.depth == 1.15 || p.depth == 1.25 ||
                        (p.depth == 1.5 && p.y == 0.41) || (p.depth == 1.6 && p.y == 0.39) {
                positions.append(Stand(nose:b,entry:a,isContact:false))
            } else if p.depth == 1.65 && p.y == 0.39 {
                // The maintenance hangar has a stop bar 39 m before the door.
                positions.append(Stand(nose:b-p.axis*39,entry:a,isContact:false))
            } else if simd_length(h) > 0.05 {
                sections.append(Section(a,b))
            }
        }
        // Uncut centrelines survive the removal of paint at crossings.
        for p in model.taxiSurvey { collect(p) }
        for p in model.parts[model.surveyedEnd...] { collect(p) }
        let connectors = Self.connections(plan)
        for path in connectors {
            for (a,b) in zip(path,path.dropFirst()) { sections.append(Section(a,b)) }
        }
        var graph = Graph()
        let ends = plan.runways.flatMap { r in [r.point(r.start+80),r.point(r.end-80)] }
        let portals = ends.map { graph.node($0) }
        let stops = positions.map { graph.node($0.entry) }
        graph.join(sections,stops:stops)
        stands = positions
        lanes = graph.namedLanes()
        routes = portals.map { graph.paths(to:$0,stops:stops) }
        links = connectors
    }

    func addLinks(to field: Airfield) {
        for path in links { field.pavement(path) }
    }

    /// A turn has a direction. Each lane has two directed edges, even
    /// indices for a → b and odd indices for b → a.
    private func path(_ stand:Int,_ runway:Int,_ reverse:Bool,_ arriving:Bool,
                      visit:(Int)->Void) -> Bool {
        guard stands.indices.contains(stand), runway >= 0, runway < routes.count/2 else { return false }
        let tree = routes[2*runway+(arriving != reverse ? 1:0)]
        var edge = tree.first[stand]
        guard edge >= 0 else { return false }
        while edge >= 0 {
            visit(edge)
            edge = tree.next[edge]
        }
        return true
    }

    /// A landing uses the opposite end and traverses the route in reverse.
    func route(stand:Int, runway:Int, reverse:Bool, arriving:Bool) -> [Point]? {
        guard stands.indices.contains(stand) else { return nil }
        var result = [stands[stand].entry]
        let found = path(stand,runway,reverse,arriving) { edge in
            let lane = lanes[edge/2]
            result.append(edge%2 == 0 ? lane.b:lane.a)
        }
        guard found else { return nil }
        return arriving ? result.reversed():result
    }

    /// Read signs in travel order without repeating the same name at
    /// every gate, bend and intermediate crossing along a taxiway.
    func routeNames(stand:Int, runway:Int, reverse:Bool, arriving:Bool) -> [String] {
        var names = [String]()
        _ = path(stand,runway,reverse,arriving) { edge in
            let name = lanes[edge/2].name
            if names.last != name { names.append(name) }
        }
        return arriving ? names.reversed():names
    }

    /// These two families include branches without a turn at their
    /// tips. Continue their painted lanes across the apron to the nearest
    /// through route, picking up its actual angle at the intersection.
    private static func connections(_ plan:AirportPlan) -> [[Point]] {
        var result = [[Point]]()
        switch plan.family {
        case .radialCore, .fanCore:
            let bay = plan.family == .radialCore
            let core = bay ? TerminalCore.bay : TerminalCore.fan
            for s in [-1.0,1] {
                let fork = core.piers[s < 0 ? 3:4]
                let d = (fork.b-fork.a)/fork.length
                let offset = Point(-d.y,d.x)*(s*(91+fork.width/2))
                result.append([fork.b-offset,Point(s*237,-589)])
                if bay {
                    // Join both inner faces of the Y to the taxilane
                    // between the adjacent finger and the stem.
                    let wing = core.piers[s < 0 ? 1:5]
                    let u = (wing.b-wing.a)/wing.length
                    let p = wing.a-Point(-u.y,u.x)*(s*(91+wing.width/2))
                    let join = p+u*((-270-p.y)/u.y)
                    result.append([Point(s*114,-270),join])
                    result.append([fork.b+offset,Point(s*242,-270)])
                }
            }
        default: break
        }
        return result
    }
}

private extension AirportNetwork {
    struct Routes {
        let first, next: [Int]
    }
    struct Section {
        let a,b,low,high,u: Point
        let length: Double
        init(_ a:Point,_ b:Point) {
            self.a = a
            self.b = b
            low = simd_min(a,b)
            high = simd_max(a,b)
            length = simd_distance(a,b)
            u = (b-a)/length
        }
        func parameter(_ p:Point) -> Double {
            max(0,min(length,simd_dot(p-a,u)))
        }
        func closest(_ p:Point) -> Point {
            a+parameter(p)*u
        }
    }

    struct Graph {
        struct Edge {
            let a,b: Int
            let length: Double
            let unit: Point
            func other(_ i:Int) -> Int { i == a ? b:a }
        }
        var points = [Point]()
        var edges = [Edge]()
        var incident = [[Int]]()
        private var bins = [SIMD2<Int>:[Int]]()

        /// Allow for the small chord error at a circular gate row.
        mutating func node(_ p:Point) -> Int {
            let key = SIMD2<Int>(Int(floor(p.x/2)),Int(floor(p.y/2)))
            for x in -1...1 {
                for z in -1...1 {
                    if let bin = bins[key &+ SIMD2(x,z)] {
                        for i in bin where simd_distance_squared(p,points[i]) < 1 { return i }
                    }
                }
            }
            let n = points.count
            bins[key,default:[]].append(n)
            points.append(p)
            incident.append([])
            return n
        }

        mutating func connect(_ a:Int,_ b:Int) {
            guard a != b, !incident[a].contains(where:{ edges[$0].other(a) == b }) else { return }
            let n = edges.count
            let d = points[b]-points[a], length = simd_length(d)
            edges.append(Edge(a:a,b:b,length:length,unit:d/length))
            incident[a].append(n)
            incident[b].append(n)
        }

        /// Split at X and T junctions, coincident stretches and lead-ins.
        /// A sweep in easting limits intersection work on curved terminals.
        mutating func join(_ sections:[Section],stops:[Int]) {
            let segments = sections.sorted { $0.low.x < $1.low.x }
            var splits = segments.map { [node($0.a),node($0.b)] }
            for i in segments.indices {
                let s = segments[i]
                for j in (i+1)..<segments.count {
                    let t = segments[j]
                    if t.low.x > s.high.x+1 { break }
                    if t.low.y > s.high.y+1 || s.low.y > t.high.y+1 { continue }
                    let n = Point(-t.u.y,t.u.x)
                    let denominator = simd_dot(n,s.u)
                    if abs(denominator)>1e-8 {
                        let distance = simd_dot(t.a-s.a,n)/denominator
                        let p = s.a+s.u*distance
                        let along = simd_dot(p-t.a,t.u)
                        if distance >= -1 && distance <= s.length+1 && along >= -1 && along <= t.length+1 {
                            let joint = node(p)
                            splits[i].append(joint)
                            splits[j].append(joint)
                            continue
                        }
                    }
                    for k in 0...1 {
                        let a = splits[i][k], b = splits[j][k]
                        if simd_distance_squared(points[a],t.closest(points[a])) < 1 { splits[j].append(a) }
                        if simd_distance_squared(points[b],s.closest(points[b])) < 1 { splits[i].append(b) }
                    }
                }
                for stop in stops {
                    let p = points[stop]
                    guard p.x >= s.low.x-2, p.x <= s.high.x+2,
                          p.y >= s.low.y-2, p.y <= s.high.y+2 else { continue }
                    if simd_distance_squared(s.closest(p),p) < 4 { splits[i].append(stop) }
                }
                let sorted = splits[i].sorted { simd_dot(points[$0],s.u)<simd_dot(points[$1],s.u) }
                for (a,b) in zip(sorted,sorted.dropFirst()) { connect(a,b) }
            }
        }

        /// Work backwards from the threshold, keeping independent costs
        /// for both directions of each segment. A position-only search can
        /// enter a fillet on one tangent and double back on the other.
        func paths(to end:Int,stops:[Int]) -> Routes {
            let count = edges.count*2
            var next = [Int](repeating:-1,count:count)
            var cost = [Double](repeating:.infinity,count:count)
            var waiting = [Bool](repeating:false,count:count)
            var queue = [Int](), head = 0
            func relax(_ node:Int, via:Int, direction:Point, distance:Double) {
                for i in incident[node] where via < 0 || i != via/2 {
                    let e = edges[i], forward = e.b == node
                    let edge = 2*i+(forward ? 0:1)
                    let straight = distance+e.length
                    guard straight < cost[edge] else { continue }
                    let cosine = simd_dot(forward ? e.unit:-e.unit,direction)
                    // A jet can take the other branch or go around the
                    // apron loop. Reject reversals at tangent junctions.
                    guard cosine >= -0.5 else { continue }
                    let turn = via < 0 ? 0:1-cosine
                    let candidate = straight + 26*turn*turn
                    if candidate+1e-6 < cost[edge] {
                        cost[edge] = candidate
                        next[edge] = via
                        if !waiting[edge] { queue.append(edge); waiting[edge] = true }
                    }
                }
            }
            relax(end,via:-1,direction:.zero,distance:0)
            while head < queue.count {
                let j = queue[head], e = edges[j/2]
                head += 1
                waiting[j] = false
                relax(j%2 == 0 ? e.a:e.b,via:j,direction:j%2 == 0 ? e.unit:-e.unit,distance:cost[j])
            }
            let first = stops.map { stop in
                var best = -1, distance = Double.infinity
                for i in incident[stop] {
                    let edge = 2*i+(edges[i].a == stop ? 0:1)
                    if cost[edge] < distance { best = edge; distance = cost[edge] }
                }
                return best
            }
            return Routes(first:first,next:next)
        }

        /// Continue a designation through a bend, or straight across an
        /// intersection. Give the longest runs the shortest designators.
        func namedLanes() -> [Lane] {
            var parent = Array(edges.indices)
            func root(_ i:Int) -> Int {
                var j = i
                while parent[j] != j { j = parent[j] }
                return j
            }
            for (node,branches) in incident.enumerated() where branches.count>1 {
                func continuation(_ i:Int) -> Int? {
                    let u = simd_normalize(points[node]-points[edges[i].other(node)])
                    var best: Int?
                    var cosine = 0.65
                    for j in branches where j != i {
                        let v = simd_normalize(points[edges[j].other(node)]-points[node])
                        let score = simd_dot(u,v)
                        if score>cosine { best = j; cosine = score }
                    }
                    return best
                }
                for i in branches {
                    if let j = continuation(i), j>i, continuation(j) == i { parent[root(j)] = root(i) }
                }
            }
            var lengths = [Double](repeating:0,count:edges.count)
            for i in edges.indices { lengths[root(i)] += edges[i].length }
            // A corner fillet is part of its parent taxiway, rather than
            // a separately signposted route a few metres in length.
            var members = [[Int]](repeating:[],count:edges.count)
            for i in edges.indices { members[root(i)].append(i) }
            let turns = lengths.indices.filter { lengths[$0]>0 && lengths[$0]<150 }
            for i in turns.sorted(by:{ lengths[$0]<lengths[$1] }) where lengths[i]>0 && lengths[i]<150 {
                var best = i, rating = -Double.infinity
                for j in members[i] {
                    let e = edges[j]
                    for node in [e.a,e.b] {
                        let direction = (points[node]-points[e.other(node)])/e.length
                        for k in incident[node] {
                            let r = root(k)
                            if i == r { continue }
                            let f = edges[k]
                            let v = (points[f.other(node)]-points[node])/f.length
                            let alignment = simd_dot(direction,v)
                            if lengths[i]>55 && alignment<0.65 { continue }
                            let score = alignment + min(lengths[r],200)/200
                            if score>rating { best = r; rating = score }
                        }
                    }
                }
                if best != i {
                    parent[i] = best
                    lengths[best] += lengths[i]
                    lengths[i] = 0
                    members[best] += members[i]
                }
            }
            let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWYZ")
            var names = [String](repeating:"",count:edges.count)
            let ordered = lengths.indices.filter { lengths[$0]>0 }.sorted { lengths[$0]>lengths[$1] }
            for (index,i) in ordered.enumerated() {
                let digit = index/alphabet.count
                names[i] = String(alphabet[index%alphabet.count]) + (digit == 0 ? "":String(digit))
            }
            return edges.indices.map { i in
                let e = edges[i]
                return Lane(a:points[e.a],b:points[e.b],name:names[root(i)])
            }
        }
    }
}
