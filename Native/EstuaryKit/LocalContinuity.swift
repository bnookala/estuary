import Foundation
import simd

extension StreetNetworkMap {
    /// A town can have excellent regional access and still be a long walk
    /// from its next subdivision. Survey the gap from the old frontage to
    /// the new grid, favouring a continuation of a street over a new tee.
    /// Use the same engineering profile and reservations as through routes.
    static func localContinuity(
        roads: [RoadEdge], anchors: [Anchor], map: Landscape, planner: RoutePlanner,
        preciseRail: ((Point)->Double?)?, survey: CitySurvey, graph: CitySurvey.Graph, components: [Int],
        collectorApproaches: inout Set<Int>,
        blocked: (Point)->Bool, allowed: (RouteSample)->Bool,
        neighbours: (Point)->[Point], obstructed: (Offer)->Bool,
        nearby: (Offer,Double)->Bool, install: (Offer,Route)->Void
    ) {
        guard !roads.isEmpty else { return }
        let index = ApproachIndex(survey,graph)
        typealias Bin = SIMD2<Int>
        func bin(_ p:Point, _ pitch:Double) -> Bin {
            Bin(Int(floor(p.x/pitch)), Int(floor(p.y/pitch)))
        }
        // Keep every junction, including an earlier collector ending in a
        // tee. Sample the intermediate points on a long approach sparsely.
        var seen = Set<Point>(), along = Set<Bin>()
        var collectors = Set<Point>()
        for road in roads where road.form.tier == .collector {
            collectors.insert(road.a)
            collectors.insert(road.b)
        }
        var origins = [(Anchor, [Point], Bool)]()
        for road in roads where road.form.tier.frontage {
            let local = road.form.tier == .local
            let lift = 0.18+Double(road.form.tier.rawValue)*0.061
            for (p,y) in [(road.a,road.levels?.x),(road.b,road.levels?.y)] {
                guard max(abs(p.x),abs(p.y)) < CruiseColumn.width/2-85,
                      seen.insert(p).inserted, !blocked(p) else { continue }
                let level = y ?? map.ground(p)+lift
                if abs(level-map.ground(p))>1.1 { continue }
                let adjacent = neighbours(p)
                if adjacent.isEmpty || adjacent.count>=4 { continue }
                // A few metres of extra run can make or break an
                // overpass. Keep each bend of a perimeter distributor.
                if adjacent.count==2 && !collectors.contains(p) && !along.insert(bin(p,74)).inserted { continue }
                origins.append((Anchor(p:p,y:level,district:-1),adjacent,local && !collectors.contains(p)))
            }
        }
        guard !origins.isEmpty else { return }
        var bins = [Bin:[Int]]()
        var landings = anchors
        for i in anchors.indices where anchors[i].district != -1 {
            bins[bin(anchors[i].p,200),default:[]].append(i)
        }
        // New subdivisions sometimes have only a local T beside the old
        // town. Allow a collector to continue into such a junction, but
        // only survey these additional sites near the original town.
        let towns = Set(origins.map { bin($0.0.p,500) })
        var window = Set<Bin>()
        for t in towns {
            for x in -1...1 { for y in -1...1 { window.insert(t &+ Bin(x,y)) } }
        }
        var known = Set(anchors.map { bin($0.p,0.1) })
        let pedestrian = Set(graph.segments.filter(\.footpath).flatMap { [$0.a,$0.b] })
        for (i,e) in graph.segments.enumerated() where !e.footpath {
            for p in [e.a,e.b] where window.contains(bin(p,500)) {
                guard max(abs(p.x),abs(p.y))<CruiseColumn.width/2-85,
                      known.insert(bin(p,0.1)).inserted else { continue }
                let arms = neighbours(p)
                guard arms.count==3 || (arms.count==2 && pedestrian.contains(p)) else { continue }
                bins[bin(p,200),default:[]].append(landings.count)
                landings.append(Anchor(p:p,y:map.ground(p)+0.265,district:components[i]))
            }
        }
        // Reward approaches opposite an existing street, and rule out
        // an acute fork into a parallel lane at either end.
        func fit(_ axis:Point, at p:Point, to exits:[Point]) -> Double? {
            var best = 0.0
            for q in exits {
                let cosine = simd_dot(axis,simd_normalize(q-p))
                if cosine>0.84 { return nil }
                best = max(best,-cosine)
            }
            return best
        }
        var candidates = [(offer:Offer,path:Route,priority:Double,rail:Bool)]()
        for (b,exits,local) in origins {
            let key = bin(b.p,200)
            let reach = local ? 2:3
            var best = [Double](repeating:.infinity,count:3)
            var choice = [(Offer,Route)?](repeating:nil,count:3)
            for x in -reach...reach {
                for y in -reach...reach {
                    for i in bins[key &+ Bin(x,y)] ?? [] {
                        let a = landings[i], sideStreet = i>=anchors.count
                        let length = simd_distance(a.p,b.p)
                        if length<38 || length>(local ? 385:575) ||
                           abs(a.y-b.y)>0.07*length { continue }
                        let axis = (a.p-b.p)/length
                        guard let approach = fit(axis,at:b.p,to:exits) else { continue }
                        let f = Offer(a:a,b:b,length:length)
                        if obstructed(f) { continue }
                        let end = neighbours(a.p)
                        guard !end.isEmpty, end.count<4,
                              let arrival = fit(-axis,at:a.p,to:end),
                              let path = ramp(f,planner,preciseRail),
                              path.samples.allSatisfy({ allowed($0) && !$0.creek && !$0.water &&
                                                       $0.level-$0.ground < 15 }) else { continue }
                        // A straight extension on land cannot substitute
                        // for the only crossing over the freight line.
                        let spansRail = planner.minimumLevel.map { level in
                            path.samples.contains { level($0.point).isFinite }
                        } ?? false
                        if spansRail {
                            // Give a collector enough room for a junction
                            // outside the parapets, even on a tight bend.
                            guard !local, index.approach(a.p,from:b.p) != nil,
                                  exits.allSatisfy({ simd_dot(axis,simd_normalize($0-b.p))<0.77 }),
                                  end.allSatisfy({ simd_dot(-axis,simd_normalize($0-a.p))<0.77 }) else { continue }
                        } else if sideStreet && local { continue }
                        let kind = spansRail ? 2:sideStreet ? 1:0
                        let rank = path.cost + 90*(1-approach) + 45*(1-arrival)
                        if rank<best[kind] { best[kind] = rank; choice[kind] = (f,path) }
                    }
                }
            }
            for kind in choice.indices {
                guard let (f,path) = choice[kind] else { continue }
                // A four-way junction that continues a collector is worth
                // a little more length than two nearby, offset tees.
                let priority = best[kind]*(exits.count==3 ? 0.72:1)*(local ? 1.22:1)
                candidates.append((f,path,priority,kind==2))
            }
        }
        // Compare the fewer viable overpass sites first. Reserve room
        // for the ramps before installing streets on either side.
        var built = [Point](), tested = Set<Bin>(), overpasses = 0
        let ranked = candidates.sorted { a,b in
            a.rail != b.rail ? a.rail:a.priority<b.priority
        }
        for (f,path,_,rail) in ranked {
            let mid = (f.a.p+f.b.p)/2
            if rail && overpasses>=6 { continue }
            if built.contains(where:{simd_distance_squared(mid,$0)<310*310}) ||
               !tested.insert(bin(mid,180)).inserted || obstructed(f) { continue }
            if !nearby(f,rail ? 550:415) {
                if rail, let approach = index.approach(f.a.p,from:f.b.p) {
                    collectorApproaches.formUnion(approach)
                }
                install(f,path)
                built.append(mid)
                if rail { overpasses+=1 }
            }
            if built.count>=32 || tested.count>=160 { break }
        }
        railOverpasses(graph:graph,components:components,index:index,map:map,planner:planner,preciseRail:preciseRail,
                       collectorApproaches:&collectorApproaches,allowed:allowed,
                       neighbours:neighbours,obstructed:obstructed,install:install)
    }
}
