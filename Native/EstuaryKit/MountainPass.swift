import simd

extension StreetNetworkMap {
    /// Compare routes from many exits at once. Nearness in a straight
    /// line is a poor guide when the easiest saddle is in another valley.
    /// Coarse costs only rank proposals. The rounded geometry must pass
    /// the same profile, clearance, collision and cost checks as other roads.
    static func mountainPass(from rim:[Anchor],to through:[Anchor],district id:Int,budget:Double,
                             map:Landscape,planner:RoutePlanner,blocked:(Point)->Bool,
                             obstructed:(Offer)->Bool,allowed:(RouteSample)->Bool) -> (Offer,Route)? {
        typealias Cell = SIMD2<Int>
        var chosen:(Offer,Route)?
        let pitch = 144.0
        func key(_ p:Point) -> Cell { Cell((p/pitch).rounded(.toNearestOrAwayFromZero)) }
        func location(_ k:Cell) -> Point { Point(k)*pitch }
        var heights = [Cell:Double]()
        func node(_ k:Cell) -> Anchor {
            let p = location(k)
            if heights[k]==nil { heights[k] = map.ground(p)+0.3 }
            return Anchor(p:p,y:heights[k]!,district:id)
        }
        // Include knight moves so a road can climb diagonally across
        // a slope without requiring a staircase of right angles.
        var offsets = [Cell]()
        for x in -2...2 { for y in -2...2 where abs(x)==1 || abs(y)==1 { offsets.append(Cell(x,y)) } }
        func run(_ a:Anchor,_ b:Anchor) -> Double? {
            let d = simd_distance(a.p,b.p)
            guard d>40, abs(a.y-b.y)<d*0.063, max(abs(b.p.x),abs(b.p.y))<CruiseColumn.width/2-50 else { return nil }
            let mid = (a.p+b.p)*0.5, h = map.ground(mid)
            guard abs(h-(a.y+b.y)*0.5)<6, !blocked(mid), !blocked(b.p),
                  !obstructed(Offer(a:a,b:b,length:d)) else { return nil }
            return d * (map.isWet(mid) ? Alignment.structureCost:1)
        }
        var paths = [Cell:(length:Double,from:Cell,start:Anchor)](), frontier = [Cell]()
        var goals = [Cell:[Anchor]]()
        for b in through { goals[key(b.p),default:[]].append(b) }
        for a in rim {
            let start = key(a.p)
            for delta in offsets {
                let k = start &+ delta
                guard let d = run(a,node(k)), d < (paths[k]?.length ?? budget) else { continue }
                paths[k] = (d,k,a)
                frontier.append(k)
            }
        }
        var seen = Set<Cell>()
        var candidates = [(Double,Cell,Anchor)]()
        var expansions = 0
        search: while !frontier.isEmpty {
            // Cap repeated visits to a pass reached via a shorter trail.
            var fresh = [Cell]()
            seen.removeAll(keepingCapacity:true)
            for k in frontier {
                expansions += 1
                if expansions>64000 || candidates.count>=128 { break search }
                let a = node(k), prefix = paths[k]!
                let heading = a.p - (prefix.from==k ? prefix.start.p:location(prefix.from))
                for delta in offsets {
                    let l = k &+ delta
                    guard simd_dot(heading,Point(delta))>0 else { continue }
                    for b in goals[l] ?? [] {
                        if let d = run(a,b), d+prefix.length<budget {
                            candidates.append((d+prefix.length,k,b))
                        }
                    }
                    let limit = paths[l]?.length ?? budget
                    guard prefix.length+pitch<limit, let d = run(a,node(l)), prefix.length+d<limit else { continue }
                    paths[l] = (prefix.length+d,k,prefix.start)
                    if seen.insert(l).inserted { fresh.append(l) }
                }
            }
            frontier = fresh
            if candidates.count>50 { break }
        }
        var survey = planner
        survey.minimumLevel = { p in max(map.ground(p)+0.20,planner.minimumLevel?(p) ?? -.infinity) }
        let ranked = candidates.sorted { a,b in
            if a.0 != b.0 { return a.0<b.0 }
            if a.1.x != b.1.x { return a.1.x<b.1.x }
            if a.1.y != b.1.y { return a.1.y<b.1.y }
            if a.2.p.x != b.2.p.x { return a.2.p.x<b.2.p.x }
            return a.2.p.y<b.2.p.y
        }
        for (_,k,b) in ranked.prefix(60) {
            var points = [b.p], at = k
            while true {
                points.append(location(at))
                let prev = paths[at]!.from
                if prev==at { break }
                at = prev
            }
            let a = paths[at]!.start
            points.append(a.p)
            points.reverse()
            // Preserve the full approaches. Ease bends over short arcs,
            // then test every new chord and price the rounded route.
            var smooth = [a.p]
            for i in 1..<(points.count-1) {
                let p = points[i]
                let u = simd_normalize(points[i-1]-p), v = simd_normalize(points[i+1]-p)
                if simd_dot(u,v) < -0.999 { smooth.append(p); continue }
                smooth.append(p+u*16)
                smooth.append(p+(u+v)*4)
                smooth.append(p+v*16)
            }
            smooth.append(b.p)
            points = smooth
            guard let path = survey.profile(points,start:a.y,end:b.y),
                  path.cost < (chosen?.1.cost ?? budget),
                  path.samples.allSatisfy({ allowed($0) && $0.level-$0.ground<22 }) else { continue }
            guard zip(points,points.dropFirst()).allSatisfy({ u,v in
                !obstructed(Offer(a:Anchor(p:u,y:0,district:id),b:Anchor(p:v,y:0,district:b.district),
                                  length:simd_distance(u,v)))
            }) else { continue }
            chosen = (Offer(a:a,b:b,length:simd_distance(a.p,b.p)),path)
        }
        return chosen
    }
}
