import simd

extension StreetNetworkMap {
    struct PassTee {
        let at: Double
        let offer: Offer
        let route: Route

        /// Carry shallow fills down to the natural ground. A tee itself
        /// must meet an at-grade strip, never a bridge parapet.
        func foundation(_ kit:inout CivicBatch) {
            for (a,b) in zip(route.samples,route.samples.dropFirst()) {
                let lift = max(a.level-a.ground,b.level-b.ground)
                guard lift>0.8 else { continue }
                let delta = b.point-a.point
                kit.add("block",(a.point+b.point)*0.5,a.level-lift-0.7,-atan2(delta.x,delta.y),
                        10,lift+0.62,simd_length(delta)+0.12,0x918d82,6,rise:b.level-a.level)
            }
        }
    }

    /// A long district connector may pass the ends of several existing
    /// collectors along the way. Join only at surveyed points of the new
    /// profile so the branch and the through road share a height and a node.
    static func passAccess(_ trunk: Route, district: Int, planner: RoutePlanner,
                           nearby: (Point)->[Anchor], obstructed: (Offer)->Bool,
                           allowed: (RouteSample)->Bool) -> [PassTee] {
        guard trunk.length>1800 else { return [] }
        let s = trunk.samples
        var options = [(rank:Double,index:Int,offer:Offer)]()
        for i in 1..<(s.count-1) {
            let v = s[i]
            guard v.distance>300, trunk.length-v.distance>300,
                  s[(i-1)...(i+1)].allSatisfy({ !$0.water && !$0.creek && $0.level-$0.ground<1.1 })
            else { continue }
            let back = simd_normalize(s[i-1].point-v.point)
            let next = simd_normalize(s[i+1].point-v.point)
            guard simd_dot(back,next) < -0.90 else { continue }
            for a in nearby(v.point) where a.district >= 0 {
                let d = simd_distance(a.p,v.point)
                guard d>13, d<168, abs(a.y-v.level)<d*0.069 else { continue }
                let u = (a.p-v.point)/d
                let skew = max(abs(simd_dot(u,back)),abs(simd_dot(u,next)))
                guard skew<0.57 else { continue }
                let b = Anchor(p:v.point,y:v.level,district:district)
                options.append((d+skew*53,i,Offer(a:a,b:b,length:d)))
            }
        }
        var result = [PassTee]()
        var used = Set<Int>()
        let alignment = zip(s,s.dropFirst()).map { Edge($0.point,$1.point,.connector) }
        var survey = planner
        survey.minimumLevel = { p in max(planner.ground(p)+0.16,planner.minimumLevel?(p) ?? -.infinity) }
        // Keep at most one access per subdivision. A short, level
        // continuation should win over a steep diagonal across the lot.
        for (_,i,f) in options.sorted(by:{ $0.rank<$1.rank }) {
            let t = s[i].distance
            if used.contains(f.a.district) || result.contains(where:{
                abs($0.at-t)<300 || simd_distance(f.a.p,$0.offer.a.p)<150 ||
                conflicts(f.a.p,f.b.p,with:Edge($0.offer.a.p,$0.offer.b.p,.connector),clearance:14)
            }) { continue }
            guard !obstructed(f),
                  !alignment.contains(where:{ conflicts(f.a.p,f.b.p,with:$0,clearance:12) }),
                  let link = survey.profile([f.a.p,f.b.p],start:f.a.y,end:f.b.y),
                  link.samples.allSatisfy({ allowed($0) && !$0.water && !$0.creek && $0.level-$0.ground<2.0 })
            else { continue }
            used.insert(f.a.district)
            result.append(PassTee(at:t,offer:f,route:link))
        }
        return result
    }
}
