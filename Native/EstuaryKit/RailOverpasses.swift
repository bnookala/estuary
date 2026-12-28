import simd

extension StreetNetworkMap {
    /// Screen cheaply with the padded track raster. If that rules out a
    /// short approach, sample its actual crossing every metre across the
    /// complete 13.6 m road deck, including both parapets.
    static func ramp(_ f:Offer, _ planner:RoutePlanner,
                     _ preciseRail:((Point)->Double?)? = nil) -> Route? {
        guard let deck = planner.minimumLevel else {
            return planner.profile([f.a.p,f.b.p],start:f.a.y,end:f.b.y)
        }
        let axis = simd_normalize(f.b.p-f.a.p), offset = Point(axis.y,-axis.x)*6.8
        let count = Int(ceil(f.length/22))
        let step = (f.b.p-f.a.p)/Double(count)
        var survey = planner
        survey.minimumLevel = { q in max(deck(q),deck(q+step),deck(q-step)) }
        if let result = survey.profile([f.a.p,f.b.p],start:f.a.y,end:f.b.y) { return result }
        guard let preciseRail else { return nil }
        var points = [f.a.p]
        for i in 1...count {
            let p = points.last!, q = i==count ? f.b.p:f.a.p+step*Double(i)
            if deck(p).isFinite || deck(q).isFinite || deck((p+q)/2).isFinite {
                for t in 1..<22 { points.append(p+(q-p)*(Double(t)/22)) }
            }
            points.append(q)
        }
        guard points.count>count+1 else { return nil }
        survey.minimumLevel = { q in
            var h = -Double.infinity
            for j in -4...4 {
                if let rail = preciseRail(q+offset*(Double(j)/4)) { h = max(h,rail+8.9) }
            }
            return h
        }
        return survey.profile(points,start:f.a.y,end:f.b.y)
    }

    /// Straight-line distance is an admissible lower bound even through a
    /// subdivision of tiny edges. Cap the search by distance, rather than by
    /// junction count. A candidate with a link beyond the cap gets no extra
    /// credit for the unobserved part of the trip.
    static func detour(_ start:Point,_ end:Point,limit:Double,
                        neighbours:(Point)->[Point]) -> Double {
        let a = ApproachIndex.node(start), b = ApproachIndex.node(end)
        var queue = [a], cursor = 0, best = [a:0.0], ceiling = limit
        while cursor<queue.count {
            let p = queue[cursor], cost = best[p]!
            cursor += 1
            if cost+simd_distance(p,b)>=ceiling { continue }
            for q in neighbours(p) {
                let run = cost+simd_distance(p,q)
                if q==b { ceiling = min(ceiling,run); continue }
                guard run+simd_distance(q,b)<ceiling,run<(best[q] ?? ceiling) else { continue }
                queue.append(q)
                best[q] = run
            }
        }
        return ceiling
    }

    /// Local tees often face across the tracks after the collector grid
    /// has already ended. Pair opposing vacant arms with room for both
    /// ramps, rather than requiring the rail to pass through the midpoint.
    static func railOverpasses(
        graph:CitySurvey.Graph, components:[Int], index:ApproachIndex,
        map:Landscape, planner:RoutePlanner, preciseRail:((Point)->Double?)?, collectorApproaches:inout Set<Int>,
        allowed:(RouteSample)->Bool, neighbours:(Point)->[Point],
        obstructed:(Offer)->Bool, install:(Offer,Route)->Void
    ) {
        guard let deck = planner.minimumLevel else { return }
        typealias Bin = SIMD2<Int>
        struct Tee {
            let start:Anchor, axis:Point
        }
        struct Span {
            let f:Offer, path:Route, promote:[Int], score:Double
        }
        var bins = [Bin:[Tee]](), proposals = [Span]()
        for (i,e) in graph.segments.enumerated() where !e.footpath {
            for p in [e.a,e.b] {
                guard let arms = index.streets[ApproachIndex.node(p)],
                      arms.count==3, arms[0].index==i,
                      max(abs(p.x),abs(p.y))<CruiseColumn.width/2-100 else { continue }
                let v = arms.map { simd_normalize($0.point-p) }
                // End of a cross street with two through arms.
                guard let k = (0..<3).first(where:{ simd_dot(v[($0+1)%3],v[($0+2)%3]) < -0.95 }),
                      abs(simd_dot(v[k],v[(k+1)%3]))<0.46 else { continue }
                let axis = -v[k]
                guard stride(from:106.0, through:372, by:28).contains(where:{
                    deck(p+axis*$0).isFinite
                }), neighbours(p).count==3 else { continue }
                let a = Anchor(p:p,y:map.ground(p)+0.265,district:components[i])
                let cell = Bin(Int(floor(p.x/350)),Int(floor(p.y/350)))
                for x in -2...2 { for y in -2...2 {
                    for tee in bins[cell &+ Bin(x,y)] ?? [] {
                        let b = tee.start, length = simd_distance(p,b.p)
                        guard length>295, length<=700, abs(a.y-b.y)<length*0.0699 else { continue }
                        let direction = (b.p-p)/length
                        guard simd_dot(direction,axis)>0.92,
                              simd_dot(-direction,tee.axis)>0.92 else { continue }
                        let f = Offer(a:a,b:b,length:length)
                        guard !obstructed(f), let u = index.approach(p,from:b.p),
                              let v = index.approach(b.p,from:p) else { continue }
                        guard let path = ramp(f,planner,preciseRail),
                              path.cost<3400, path.samples.contains(where:{deck($0.point).isFinite}),
                              path.samples.allSatisfy({ allowed($0) && !$0.water && !$0.creek &&
                                  $0.level-$0.ground<19 }) else { continue }
                        let saving = detour(p,b.p,limit:3800,neighbours:neighbours)-length
                        if saving>max(850,1.65*length) {
                            let score = saving/(path.cost+70*Double(u.count+v.count))
                            proposals.append(Span(f:f,path:path,promote:u+v,score:score))
                        }
                    }
                }}
                bins[cell,default:[]].append(Tee(start:a,axis:axis))
            }
        }
        var built = [Point]()
        for span in proposals.sorted(by:{ $0.score>$1.score }) {
            let f = span.f, mid = (f.a.p+f.b.p)/2
            guard !built.contains(where:{ simd_distance_squared(mid,$0)<800*800 }),
                  !obstructed(f), neighbours(f.a.p).count==3,neighbours(f.b.p).count==3,
                  detour(f.a.p,f.b.p,limit:2500,neighbours:neighbours)>max(2.65*f.length,850+f.length) else { continue }
            install(f,span.path)
            collectorApproaches.formUnion(span.promote)
            built.append(mid)
            if built.count>=6 { break }
        }
    }
}
