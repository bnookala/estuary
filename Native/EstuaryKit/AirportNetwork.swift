import Foundation
import simd

/// Local airport coordinates in metres. Each stand's lead-in runs between
/// its nose stop and its entry on the through-taxilane network.
struct AirportNetwork {
    struct Stand {
        let nose, entry: Point
        let isContact: Bool
        var isHeavy = false
        var isSatellite = false
        var outward: Point { simd_normalize(entry-nose) }
        var port: Point { Point(-outward.y,outward.x) }
    }
    struct Lane {
        let a,b: Point
        let name: String
        let oneWay: Bool
        var width=25.0

        func permitsEntry(at point:Point) -> Bool { !oneWay || point == a }
        func permitsExit(at point:Point) -> Bool { !oneWay || point == b }

        // The tug releases behind the first route point. That short
        // forward leg can span several chords of a curved taxiway.
        func blocksRelease(to point:Point,along u:Point,distance:Double,closed:Bool) -> Bool {
            let start = simd_dot(point-a,u), end = simd_dot(point-b,u)
            let along = end-start
            if !closed && along <= 0 { return false }
            let lo = max(0,min(start,end)), hi = min(distance,max(start,end))
            guard hi-lo > 0.01, abs(along) > 0.96*simd_distance(a,b) else { return false }
            // Ignore crossings and neighbouring branches. Check the
            // centre of the shared interval against the release line.
            let t = ((lo+hi)/2-start)/along
            return abs(simd_dot(a-point+(b-a)*t,Point(-u.y,u.x))) < 6
        }
    }

    var pavement:AirportPavement?
    var signs=[AirportSign]()
    var holds=[RunwayHold]()
    var obstacles=[SiteModel.Part]()
    let stands: [Stand]
    let lanes: [Lane]
    private var closedLanes = [Lane]()
    private let routes: [(departure:Routes, arrival:Routes)]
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
            if p.depth == 1.3 || p.depth == 1.31 || p.depth == 1.32 {
                positions.append(Stand(nose:a,entry:b,isContact:true,isHeavy:p.depth != 1.3,isSatellite:p.depth == 1.31))
            } else if p.depth == 1.4 || p.depth == 1.15 || p.depth == 1.25 ||
                        (p.depth == 1.5 && p.y == 0.41) || (p.depth == 1.6 && p.y == 0.39) {
                positions.append(Stand(nose:b,entry:a,isContact:false))
            } else if p.depth == 1.65 && p.y == 0.39 {
                // The maintenance hangar has a stop bar 39 m before the door.
                positions.append(Stand(nose:b-p.axis*39,entry:a,isContact:false))
            } else if simd_length(h) > 0.05 {
                sections.append(Section(a,b,oneWay:p.oneWay))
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
        let wide=model.parts.filter { $0.mesh=="surface" && $0.color==0x626564 && $0.depth==36 }
        lanes=graph.namedLanes().map { lane in
            var segment=lane
            let u=simd_normalize(lane.b-lane.a),mid=(lane.a+lane.b)*0.5
            if wide.contains(where:{ surface in
                let v=mid-surface.position
                return abs(simd_dot(u,surface.axis))>0.995 && abs(simd_dot(v,surface.axis))<=surface.width/2
                    && abs(simd_dot(v,Point(-surface.axis.y,surface.axis.x)))<1.0
            }) { segment.width=36 }
            return segment
        }
        routes = graph.routes(portals:portals,stops:stops,stands:positions)
        links = connectors
    }

    /// Re-run the two-direction search over the open links. Preserve
    /// their surveyed names, including the approach to a detour.
    init(open network:Self,plan:AirportPlan,excluding names:Set<String>,strips:Set<Int>) {
        pavement=network.pavement
        signs=network.signs
        holds=network.holds
        obstacles=network.obstacles
        stands=network.stands
        links=network.links
        let closed=strips.map { plan.runways[$0] }
        func unavailable(_ s:Lane) -> Bool {
            if names.contains(s.name) { return true }
            return closed.contains { r in
                // Segment against the runway protection rectangle. Include
                // crossings where neither endpoint falls inside the strip.
                let o=Point(r.x,r.z)
                let d=simd_abs(s.b-s.a)
                if simd_distance_squared((s.a+s.b)/2,o)>pow(r.length/2+200+simd_length(d),2) { return false }
                var lo=0.0,hi=1.0
                for (axis,bound) in [(r.axis,r.length/2+56),(r.normal,122.0)] {
                    let x=simd_dot(s.a-o,axis), dx=simd_dot(s.b-s.a,axis)
                    if abs(dx)<1e-7 {
                        if abs(x)>bound { return false }
                    } else {
                        let t=(-bound-x)/dx, u=(bound-x)/dx
                        lo=max(lo,min(t,u))
                        hi=min(hi,max(t,u))
                    }
                }
                return lo<=hi
            }
        }
        var graph=Graph()
        var segments=[Lane]()
        for s in network.lanes {
            if unavailable(s) { closedLanes.append(s); continue }
            let a=graph.node(s.a),b=graph.node(s.b)
            graph.connect(a,b,oneWay:s.oneWay)
            if graph.edges.count>segments.count { segments.append(s) }
        }
        lanes=segments
        let stops=network.stands.map { graph.node($0.entry) }
        let ends=plan.runways.flatMap { [$0.point($0.start+80),$0.point($0.end-80)] }.map { graph.node($0) }
        routes=graph.routes(portals:ends,stops:stops,stands:network.stands)
    }

    func addLinks(to field: Airfield) {
        for path in links { field.pavement(path) }
    }

    /// A turn has a direction. Each lane has two directed edges, even
    /// indices for a → b and odd indices for b → a.
    private func path(_ stand:Int,_ runway:Int,_ reverse:Bool,_ arriving:Bool,
                      visit:(Int)->Void) -> Bool {
        guard stands.indices.contains(stand), runway >= 0, runway < routes.count/2 else { return false }
        let end = routes[2*runway+(arriving != reverse ? 1:0)]
        let tree = arriving ? end.arrival:end.departure
        var edge = tree.first[stand]
        guard edge >= 0 else { return false }
        while edge >= 0 {
            visit(edge)
            edge = tree.next[edge]
        }
        return true
    }

    /// Both trees are stored stand first. Read the arrival tree from the
    /// rollout end of the runway towards the stand.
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

    /// A centre stand sometimes feeds straight out to a T. Continue the
    /// tow to that junction, then back onto a side lane. The forward taxi
    /// starts along that same lane with the tug clear of the aircraft.
    struct Tow {
        let path, taxi:[Point]
    }
    func release(stop:Point,route:[Point],radius:Double) -> Tow? {
        let lead=simd_normalize(route[0]-stop)
        for i in 0..<(route.count-1) {
            let start=route[i], exit=simd_normalize(route[i+1]-start)
            let alignment=simd_dot(lead,exit)
            var options=[Point]()
            if abs(alignment)<=0.5 { options.append(exit) }
            else if alignment>0.99 {
                for lane in lanes {
                    let vector:Point
                    if simd_distance_squared(lane.a,start)<0.01 && lane.permitsExit(at:lane.a) { vector=start-lane.b }
                    else if simd_distance_squared(lane.b,start)<0.01 { vector=start-lane.a }
                    else { continue }
                    let u=simd_normalize(vector)
                    if abs(simd_dot(u,lead))<=0.5 && simd_length(vector)>=radius+9 { options.append(u) }
                }
            }
            for tangent in options {
                let cosine=simd_dot(lead,-tangent)
                let cut=radius*sqrt((1-cosine)/(1+cosine))
                guard cut+1<simd_distance(start,stop) else { continue }
                if lanes.contains(where:{ $0.oneWay && $0.blocksRelease(to:start,along:tangent,distance:cut+9,closed:false) }) ||
                    closedLanes.contains(where:{ $0.blocksRelease(to:start,along:tangent,distance:cut+9,closed:true) }) { continue }
                let end=start-tangent*(cut+9)
                return Tow(path:[stop,start,end],taxi:[end]+route[i...])
            }
            if alignment<0.999 || simd_distance(route[i+1],stop)>240 { break }
        }
        return nil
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
        let oneWay: Bool
        init(_ a:Point,_ b:Point,oneWay:Bool = false) {
            self.a = a
            self.b = b
            self.oneWay = oneWay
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
            let oneWay: Bool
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

        mutating func connect(_ a:Int,_ b:Int,oneWay:Bool) {
            guard a != b else { return }
            let d = points[b]-points[a], length = simd_length(d)
            let edge = Edge(a:a,b:b,length:length,unit:d/length,oneWay:oneWay)
            if let existing = incident[a].first(where:{ edges[$0].other(a) == b }) {
                // An overlapping apron marking cannot reopen the reverse lane.
                if oneWay { edges[existing] = edge }
                return
            }
            let n = edges.count
            edges.append(edge)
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
                for (a,b) in zip(sorted,sorted.dropFirst()) { connect(a,b,oneWay:s.oneWay) }
            }
        }

        func routes(portals:[Int],stops:[Int],stands:[Stand]) -> [(departure:Routes,arrival:Routes)] {
            let directed = edges.contains { $0.oneWay }
            return portals.map { end in
                let out = paths(to:end,stops:stops,stands:stands,arriving:false)
                let back = directed ? paths(to:end,stops:stops,stands:stands,arriving:true):out
                return (out,back)
            }
        }

        /// Work backwards from the threshold, keeping independent costs
        /// for both directions of each segment. A position-only search can
        /// enter a fillet on one tangent and double back on the other.
        func paths(to end:Int,stops:[Int],stands:[Stand],arriving:Bool) -> Routes {
            let count = edges.count*2
            var next = [Int](repeating:-1,count:count)
            var cost = [Double](repeating:.infinity,count:count)
            var waiting = [Bool](repeating:false,count:count)
            var queue = [Int](), head = 0
            func relax(_ node:Int, via:Int, direction:Point, distance:Double) {
                for i in incident[node] where via < 0 || i != via/2 {
                    let e = edges[i], forward = e.b == node
                    // Arrivals traverse this stand-to-threshold tree backwards.
                    if e.oneWay && forward == arriving { continue }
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
            let first = stops.enumerated().map { index,stop in
                var best = -1, distance = Double.infinity
                for i in incident[stop] {
                    let edge = 2*i+(edges[i].a == stop ? 0:1)
                    // A lead-in has to work in both directions. Prefer a perpendicular
                    // branch to a shorter route that doubles back through the stand.
                    let alignment = abs(simd_dot(stands[index].outward,edges[i].unit))
                    // At the transition from a reversible lane to a one-way
                    // run, the cheaper exit can require a wrong-way start
                    // after pushback. Choose the through direction instead.
                    if !arriving && stands[index].isContact && alignment <= 0.5 {
                        let exit = edges[i].a == stop ? edges[i].unit : -edges[i].unit
                        if incident[stop].contains(where:{ j in
                            let rear = edges[j]
                            return rear.oneWay && rear.a == stop && simd_dot(exit,rear.unit) < -0.96
                        }) { continue }
                    }
                    let penalty = stands[index].isContact && alignment > 0.5 ? 100_000*alignment : 0
                    if cost[edge]+penalty < distance { best = edge; distance = cost[edge]+penalty }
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
                return Lane(a:points[e.a],b:points[e.b],name:names[root(i)],oneWay:e.oneWay)
            }
        }
    }
}
