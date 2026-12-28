import Foundation
import simd

enum StationStreets {
    /// The outside edges of two rectangular strips separate on a bend.
    /// Continue the asphalt through the gap on the tangent bisector.
    static func bend(_ a:Point,_ b:Point,_ c:Point,_ y:Double,_ slope:Double,kit:inout CivicBatch) {
        let u = simd_normalize(b-a), v = simd_normalize(c-b)
        let cosine = simd_dot(u,v)
        guard cosine<0.99999,cosine>0.9 else { return }
        let length = 7.3*sqrt((1-cosine)/(1+cosine))+0.16
        let rise = length*slope, axis = u+v
        kit.add("surface",b,y-0.012-rise/2,-atan2(axis.x,axis.y),7.32,1,length,0x505356,5,rise:rise)
    }

    /// Pave the two approaches to a station, one to the first collector
    /// in each direction. Leave the surrounding farm network alone.
    static func paving(_ roads:[RoadEdge],landings:[Point]) -> Set<Int> {
        guard !landings.isEmpty else { return [] }
        var local = [Point:[Int]](), collectors = Set<Point>()
        for (i,e) in roads.enumerated() {
            if e.form.tier == .collector {
                collectors.insert(e.a)
                collectors.insert(e.b)
            } else if e.form.tier == .local {
                local[e.a,default:[]].append(i)
                local[e.b,default:[]].append(i)
            }
        }
        var result = Set<Int>()
        func trace(_ start:Point,_ landing:Point,_ street:Int) {
            var best = [start:simd_distance(start,landing)]
            var queue = [(start,best[start]!,[street])]
            while let (p,d,path) = queue.popLast() {
                if d>750 || d>best[p]! { continue }
                if collectors.contains(p) { result.formUnion(path); return }
                for i in local[p] ?? [] where i != street {
                    let e = roads[i], q = e.a == p ? e.b:e.a
                    if simd_distance_squared(q,landing)<0.01 { continue }
                    let cost = d+simd_distance(p,q)
                    if cost >= (best[q] ?? 750) { continue }
                    best[q] = cost
                    queue.append((q,cost,path+[i]))
                }
                queue.sort { $0.1>$1.1 }
            }
        }
        for p in landings {
            for (i,e) in roads.enumerated() where e.form.tier == .local {
                let ab = e.b-e.a
                let t = min(1,max(0,simd_dot(p-e.a,ab)/simd_length_squared(ab)))
                guard simd_distance_squared(e.a+ab*t,p)<0.001 else { continue }
                result.insert(i)
                for end in [e.a,e.b] where simd_distance_squared(end,p)>0.01 {
                    trace(end,p,i)
                }
            }
        }
        return result
    }

    /// Fit the two quarter turns along a raised station forecourt so
    /// the ramp enters the town street at close to a right angle.
    static func ramp(from a:Point,to b:Point,along u:Point,out v:Point) -> [Point] {
        let run = simd_dot(b-a,u), depth = simd_dot(b-a,v)
        // Leave room for a vehicle to wait square to the town street
        // without blocking the bend or turning across the footway.
        let apron = min(9,depth*0.32)
        let r = min(18,run*0.48,(depth-apron)*0.46)
        let lead = (depth-apron)*0.5-r
        let first = a+u*r+v*lead
        let last = b-u*r-v*(apron+lead)
        var path = [a]
        for i in 0...8 {
            let theta = Double(i)*Double.pi/16
            path.append(first-u*(r*cos(theta))+v*(r*sin(theta)))
        }
        for i in 0...8 {
            let theta = Double(i)*Double.pi/16
            path.append(last+u*(r*sin(theta))-v*(r*cos(theta)))
        }
        return path+[b]
    }

    /// Fit a landing to the receiving street's crossfall. Work back
    /// from its edge under the same grade cap as the original profile.
    static func landing(_ route:Route) -> Route {
        var path = route.samples
        guard path.count>2,!route.usesStructure else { return route }
        let n = path.count-1, end = path[n], lip = path[n-1]
        guard end.distance-lip.distance>=7.5 else { return route }
        let level = lip.ground+(end.level-end.ground)
        guard abs(level-end.level)<=(end.distance-lip.distance)*0.03 else { return route }
        let grade = Alignment.road.grade-0.0001
        for i in 0..<n {
            let span = (lip.distance-path[i].distance)*grade
            let y = min(level+span,max(level-span,path[i].level))
            if (i==0 && abs(y-path[i].level)>1e-7) || y<path[i].ground || y>path[i].ground+6 { return route }
            path[i].level = y
        }
        return Route(samples:path,cost:route.cost)
    }
}

extension RegionalRail.Stop {
    /// A level truck circuit around the transfer sheds, on the surveyed
    /// apron. The middle cross aisle connects the gate with both fronts.
    /// Split the two long faces at the gate and tenant loading bays.
    func loadingCircuit() -> [[Point]] {
        let inner = at(18,54), outer = at(18,90)
        var roads = [[at(18,94),outer,inner]]
        for sign in [-1.0,1] {
            var path = [inner]
            let doors:[Double] = sign<0 ? [-39,-144]:[76,139]
            path += doors.map { at($0,54) }
            for i in 0...6 {
                let a = Double(i)*Double.pi/12
                path.append(at(sign*(193+13*sin(a)),67-13*cos(a)))
            }
            if wharf != nil && sign<0 { path.append(at(-206,72)) }
            for i in 0...6 {
                let a = Double(i)*Double.pi/12
                path.append(at(sign*(193+13*cos(a)),77+13*sin(a)))
            }
            path += doors.reversed().map { at($0,90) }
            roads.append(path+[outer])
        }
        return roads
    }

    func emitAccess(_ lane:RegionalRail.Approach,network:inout StreetNetworkMap,kit:inout CivicBatch) {
        let gate = lane.route.samples[0].point
        let paths:[[Point]], junctions:[Point]
        if lane.passenger {
            // The passenger bay is on the town side of the tracks. A
            // switchback can leave from either end of the bay.
            let x = simd_dot(gate-p,axis)
            let join = at(x,-27)
            paths = [[gate,join],[at(-87,-27),join,at(87,-27)]]
            junctions = [join]
        } else {
            guard freight,simd_distance(gate,wharf == nil ? at(18,94):at(-206,72))<0.01 else { return }
            paths = loadingCircuit()
            junctions = [at(18,54),at(18,90)]
        }
        for path in paths {
            for (a,b) in zip(path,path.dropFirst()) {
                let u = b-a, length = simd_length(u)
                guard length>0.02 else { continue }
                network.append(a,b,.stationDrive)
                kit.add("surface",(a+b)/2,level+0.026,-atan2(u.x,u.y),7.3,1,length+0.1,0x484e51,5)
            }
            for i in 1..<(path.count-1) {
                StationStreets.bend(path[i-1],path[i],path[i+1],level+0.026,0,kit:&kit)
            }
        }
        // The through markings stop at the cross aisle. Each junction
        // has one unmarked turning area shared by all incident strips.
        for q in junctions {
            kit.add("surface",q,level+0.065,-atan2(axis.x,axis.y),7.36,1,8.3,0x484e51,6)
        }
    }
}
