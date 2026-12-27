import Foundation
import simd

extension StreetNetworkMap {
    /// A town can have excellent regional access and still be a long walk
    /// from its next subdivision. Survey the gap from the old frontage to
    /// the new grid, favouring a continuation of a street over a new tee.
    /// Use the same engineering profile and reservations as through routes.
    static func localContinuity(
        roads: [RoadEdge], anchors: [Anchor], map: Landscape, planner: RoutePlanner,
        blocked: (Point)->Bool, allowed: (RouteSample)->Bool,
        neighbours: (Point)->[Point], obstructed: (Offer)->Bool,
        nearby: (Offer,Double)->Bool, install: (Offer,Route)->Void
    ) {
        guard !roads.isEmpty else { return }
        typealias Bin = SIMD2<Int>
        func bin(_ p:Point, _ pitch:Double) -> Bin {
            Bin(Int(floor(p.x/pitch)), Int(floor(p.y/pitch)))
        }
        // Keep every junction, including an earlier collector ending in a
        // tee. Sample the intermediate points on a long approach sparsely.
        var seen = Set<Point>(), along = Set<Bin>()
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
                if adjacent.count==2 && !along.insert(bin(p,74)).inserted { continue }
                origins.append((Anchor(p:p,y:level,district:-1),adjacent,local))
            }
        }
        guard !origins.isEmpty else { return }
        var bins = [Bin:[Int]]()
        for i in anchors.indices where anchors[i].district != -1 {
            bins[bin(anchors[i].p,200),default:[]].append(i)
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
        var candidates = [(Offer,Route,Double)]()
        for (b,exits,local) in origins {
            let key = bin(b.p,200)
            let reach = local ? 2:3
            var best = Double.infinity
            var choice:(Offer,Route)?
            for x in -reach...reach {
                for y in -reach...reach {
                    for i in bins[key &+ Bin(x,y)] ?? [] {
                        let a = anchors[i]
                        let length = simd_distance(a.p,b.p)
                        if length<38 || length>(local ? 385:575) ||
                           abs(a.y-b.y)>0.07*length || length>=best { continue }
                        let axis = (a.p-b.p)/length
                        guard let approach = fit(axis,at:b.p,to:exits) else { continue }
                        let f = Offer(a:a,b:b,length:length)
                        if obstructed(f) { continue }
                        let end = neighbours(a.p)
                        guard !end.isEmpty, end.count<4,
                              let arrival = fit(-axis,at:a.p,to:end),
                              let path = planner.profile([a.p,b.p],start:a.y,end:b.y),
                              path.samples.allSatisfy({ allowed($0) && !$0.creek && !$0.water &&
                                                       $0.level-$0.ground < 15 }) else { continue }
                        let rank = path.cost + 90*(1-approach) + 45*(1-arrival)
                        if rank<best { best = rank; choice = (f,path) }
                    }
                }
            }
            if let (f,path) = choice {
                // A four-way junction that continues a collector is worth
                // a little more length than two nearby, offset tees.
                let priority = best*(exits.count==3 ? 0.72:1)*(local ? 1.22:1)
                candidates.append((f,path,priority))
            }
        }
        var built = [Point](), tested = Set<Bin>()
        for (f,path,_) in candidates.sorted(by:{ $0.2 < $1.2 }) {
            let mid = (f.a.p+f.b.p)/2
            if built.contains(where:{simd_distance_squared(mid,$0)<425*425}) ||
               !tested.insert(bin(mid,180)).inserted || obstructed(f) { continue }
            if !nearby(f,690) {
                install(f,path)
                built.append(mid)
            }
            if built.count>=32 || tested.count>=160 { break }
        }
    }
}
