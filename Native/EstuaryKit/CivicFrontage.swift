import simd

/// Find rows of lots with a direct walk to a gate. A bridge, a missing
/// block or a break in the original cadastral street ends the walk.
struct CivicFrontage {
    struct Reach {
        let origin, axis:Point
        let lo, hi:Double
        let use:Facility
        let lowRise:Bool

        init?(entrance:Point, use:Facility, lowRise:Bool, streets:[PublicSpace.Edge]) {
            guard let segment = streets.first(where:{ e in
                let v = e.b-e.a, d = simd_length(v)
                guard d>0.1 else { return false }
                let t = simd_dot(entrance-e.a,v/d)
                return t>=0 && t<=d && abs(simd_distance(entrance,e.a+v*(t/d))-e.margin)<0.1
            }) else { return nil }
            let u = simd_normalize(segment.b-segment.a), n = Point(-u.y,u.x)
            let gate = segment.a+u*simd_dot(entrance-segment.a,u)
            var start = simd_dot(segment.a-gate,u), end = simd_dot(segment.b-gate,u)
            let runs = streets.compactMap { e -> (Double,Double)? in
                guard abs(simd_dot(e.a-gate,n))<1, abs(simd_dot(e.b-gate,n))<1 else { return nil }
                let x = simd_dot(e.a-gate,u), y = simd_dot(e.b-gate,u)
                return (min(x,y),max(x,y))
            }.sorted { $0.0<$1.0 }
            for (a,b) in runs.reversed() where b>=start-0.1 && a<start { start = a }
            for (a,b) in runs where a<=end+0.1 && b>end { end = b }
            origin = gate
            axis = u
            lo = max(-245,start)
            hi = min(245,end)
            self.use = use
            self.lowRise = lowRise
        }

        func strength(from a:Point,to b:Point) -> Double {
            let n = Point(-axis.y,axis.x)
            guard max(abs(simd_dot(a-origin,n)),abs(simd_dot(b-origin,n)))<1.5 else { return 0 }
            let x = simd_dot(a-origin,axis), y = simd_dot(b-origin,axis)
            let first = max(lo,min(x,y)), last = min(hi,max(x,y))
            guard last-first>=12 else { return 0 }
            let closest = max(0,first,-last)
            return fade(235,45,closest)*min(1,(last-first)/max(25,abs(y-x)*0.55))
        }
    }
    struct Activity {
        var shops = 0.0, homes = 0.0
    }
    private var gates = [Int:[Reach]]()

    mutating func add(_ site:FacilitySite,block:CitySurvey.Block,roads:[[PublicSpace.Edge]]) {
        switch site.use {
        case .hospital,.university,.library,.hotel,.elementary,.middle,.high: break
        default: return
        }
        for edge in block.outline {
            let road = edge.incoming
            if let reach = Reach(entrance:site.entrance,use:site.use,lowRise:site.lowRise,streets:roads[road]) {
                gates[road,default:[]].append(reach)
                return
            }
        }
    }

    func activity(_ road:Int,from a:Point,to b:Point) -> Activity {
        var result = Activity()
        guard let reaches = gates[road] else { return result }
        for reach in reaches {
            let weight = reach.strength(from:a,to:b)
            switch reach.use {
            case .elementary,.middle,.high: result.homes = max(result.homes,weight)
            case .university,.hospital: result.shops = max(result.shops,weight*(reach.lowRise ? 0.56:1))
            case .library,.hotel: result.shops = max(result.shops,weight*(reach.lowRise ? 0.22:0.56))
            default: break
            }
        }
        return result
    }
}
