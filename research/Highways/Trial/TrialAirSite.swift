import Foundation
import simd
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

extension TrialAir {
    /// Carry the surveyed strips through grading, road planning, the approach
    /// height controls and rendering. A second survey on graded ground would
    /// otherwise place the thresholds away from the selected flight paths.
    struct Survey {
        let center, half: Point
        let yaw, demand: Double
        let strips: [Strip]
        let terminalState: UInt32
    }

    private static func traffic(_ tile: CruiseColumn?, _ rng: inout CitySurvey.Random) -> Double {
        let people = tile?.populations.values.reduce(0,+) ?? 0
        let market = (tile?.metro.urbanWeight ?? 0) + min(0.26,Double(people)/280000)
        return min(1.28,market * (0.89+0.24*rng.draw()))
    }

    /// Size even the temporary embankment used to survey the flood basin.
    /// The terminal family never supplies dimensions to the dry-site trial.
    static func searchBounds(_ field: AirportPlan, _ tile: CruiseColumn) -> Point {
        var rng = CitySurvey.Random(state:field.seed ^ 0x479921bf)
        let demand = traffic(tile,&rng), market = tile.metro.urbanWeight
        return Point(1715 + market*818 + demand*149,810 + market*1087 + demand*197)
    }

    static func initial(_ field: AirportPlan, _ map: Landscape) -> Survey {
        var rng = CitySurvey.Random(state:field.seed ^ 0x479921bf)
        let demand = traffic(map.cruise,&rng)
        let strips = survey(field,map,demand,&rng)
        return Survey(center:field.center,half:field.halfSize,yaw:field.yaw,demand:demand,strips:strips,terminalState:rng.state)
    }

    /// A broad sheet of water can provide space for a low approach that
    /// otherwise passes over neighbourhoods. Survey both ends of every runway.
    /// Tiny ponds and single channel crossings do not justify turning the
    /// airfield away from the inland terrain survey.
    static func fit(_ field: AirportPlan, _ map: Landscape, _ site: Survey) -> Survey {
        guard let tile = map.cruise, field.reclamation == nil, let inner = site.strips.last else { return site }
        let center = field.center, datum = field.elevation
        let world = WorldGeography(seed:map.seed)
        let towardCity = simd_normalize(tile.metro.center - (center+tile.origin))
        // Retain runway capacity. Fit the patrol road and overrun to the
        // longest offset threshold. Limit cross-field taxi distance when the
        // terminal and the waterfront neighbourhood compete for scarce land.
        let span = site.strips.map { abs($0.x)+$0.length*0.5 }.max()!
        let length = span+276
        let pressure = tile.metro.sample(center+tile.origin,elevation:datum).density
        let spacing = 493 + 104*site.demand - 64*pressure
        let offsets = zip(site.strips,site.strips.dropFirst()).map { a,b in min(b.z-a.z,spacing) }
        let frontage = 1650 + 203*site.demand - 87*pressure
        let breadth = 0.5*(247+offsets.reduce(0,+)+frontage)
        var z = 247-breadth
        var strips = [Strip]()
        for (index,r) in site.strips.enumerated() {
            if index>0 {z += offsets[index-1]}
            strips.append(Strip(x:r.x,z:z,length:r.length,width:r.width,suffix:r.suffix,exits:r.exits))
        }
        var best: (score:Double, bearing:Double)?
        for i in 0..<96 {
            let bearing = site.yaw+Double(i)*Double.pi/48
            let axis = Point(cos(bearing),sin(bearing)), v = Point(-axis.y,axis.x)
            let bounds = simd_abs(axis)*length + simd_abs(v)*breadth + simd_abs(center)
            guard max(bounds.x,bounds.y)<CruiseColumn.width*0.5-1190 else { continue }
            var score = 0.0, water = 0.0
            for r in strips {
                var forward = 0.0
                for sign in [-1.0,1.0] {
                    let threshold = center+axis*(sign<0 ? r.start:r.end)+v*r.z
                    var wet = 0.0, exposure = 0.0
                    for j in 1...10 {
                        let d = Double(j)*260
                        let q = threshold + axis*(sign*d)
                        let width = v*(92+d*0.083)
                        let samples = [q-width,q,q+width]
                        let count = samples.filter { map.isWet($0) }.count
                        if count>=2 {wet += Double(count)/3}
                        if count<3 {
                            let p = q+tile.origin
                            let h = world.height(p)
                            let homes = tile.metro.sample(p,elevation:h).density
                            exposure += homes*(1-Double(count)/3) + max(0,h-datum-10-d*0.032)*0.2
                        }
                    }
                    forward = max(forward,wet)
                    score += wet*0.34 - exposure*0.21
                }
                water += forward
            }
            let count = Double(strips.count)
            guard water/count>=3.5 else {continue}
            score = (score+water)/count + 0.9*simd_dot(v,towardCity)
            // Reject inundated sites, large fills and a gate that empties into
            // water. Evaluate cuts against the pre-development terrain.
            let entry = center + v*(breadth+92)
            guard !map.isWet(entry), !map.isWet(entry+v*146) else {continue}
            var worst = 0.0, fill = 0.0
            for j in -4...4 {
                let point = center + axis*(length*Double(j)/4)
                for k in -2...2 {
                    let p = point + v*(breadth*Double(k)/2)
                    let h = world.height(tile.origin+p)
                    let cut = abs(h-datum)
                    worst = max(worst,cut)
                    fill += cut
                    if h<1 || map.isWet(p) { worst = .infinity }
                }
            }
            guard worst<48 else {continue}
            score -= worst*0.043 + fill*0.002
            if score > best?.score ?? -.infinity { best = (score,bearing) }
        }
        // Where no protected approach reaches water, retain the surveyed
        // inner strip and terminal location. Move the centre of the reservation
        // so the frontage and outer patrol road fit the new pair of edges.
        let normal = Point(-sin(site.yaw),cos(site.yaw))
        let offset = inner.z-z
        let fitted = center+normal*offset
        let inside = simd_abs(fitted) + simd_abs(normal)*breadth + simd_abs(Point(normal.y,normal.x))*length
        let useOffset = max(inside.x,inside.y)<CruiseColumn.width*0.5-1190 &&
            !map.isWet(fitted+normal*(breadth+90))
        let anchor = best == nil && useOffset ? fitted:center
        // Allocate the depth on *both* sides of the airfield. The best
        // compromise moves the runway group within its fitted estate. The
        // passenger frontage and the town entrance stay where surveyed.
        let yaw = best?.bearing ?? site.yaw
        let axis = Point(cos(yaw),sin(yaw))
        let lateral = Point(-axis.y,axis.x)
        let hinterland = anchor+tile.origin-lateral*breadth
        let jobs = tile.metro.sample(hinterland,elevation:datum).jobs
        let serviceLoad = 0.68*site.demand+0.41*jobs
        let budget = min(frontage-1305,292+77*serviceLoad)
        if serviceLoad>0.47, budget>287 {
            var low = 0.0, score = -Double.infinity
            // Do not give up an overwater threshold for the hangars.
            for move in stride(from:budget,through:287.0,by:-19) {
                var cost = 0.0
                for r in strips {
                    for x in [r.start,r.x,r.end] {
                        let q = anchor+axis*x+lateral*(r.z+move)
                        cost += abs(world.height(q+tile.origin)-datum)
                    }
                    for sign in [-1.0,1] {
                        let x = sign<0 ? r.start:r.end
                        for distance in [320.0,790,1300,1950] {
                            let q = anchor+axis*(x+sign*distance)+lateral*r.z
                            if map.isWet(q) && !map.isWet(q+lateral*move) {cost+=25}
                        }
                    }
                }
                let merit = 0.12*move-cost/Double(strips.count)
                if merit>score {low=move;score=merit}
            }
            if score > -34 {
                strips = strips.map { Strip(x:$0.x,z:$0.z+low,length:$0.length,width:$0.width,
                                             suffix:$0.suffix,exits:$0.exits) }
            }
        }
        return Survey(center:anchor,half:Point(length,breadth),yaw:yaw,demand:site.demand,
                      strips:strips,terminalState:site.terminalState)
    }
}
