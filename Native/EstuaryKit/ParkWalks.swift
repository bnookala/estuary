import simd

extension StreetNetworkMap {
    /// When two surveys meet at a park edge the last lane can run almost
    /// on top of an avenue. The park still needs the path to its side gate,
    /// but a second carriageway adds two junctions inside one another.
    func parkWalks(_ survey:CitySurvey,graph:CitySurvey.Graph,parks:Set<Int>) -> [(segment:Int,slot:Int)] {
        guard !parks.isEmpty else { return [] }
        let node = ApproachIndex.node
        var sides = [Int:[(Point,Point)]]()
        for id in parks.sorted() {
            let v = survey.blocks[id].outline
            for j in v.indices {
                let road = v[j].incoming
                guard survey.roads[road].width<8 else { continue }
                let a = node(v[(j+v.count-1)%v.count].p), b = node(v[j].p)
                guard (65...310).contains(simd_distance(a,b)),
                      max(abs(a.x),abs(a.y),abs(b.x),abs(b.y))<CruiseColumn.width/2-240 else { continue }
                sides[road,default:[]].append((a,b))
            }
        }
        var lanes = [Int](), ends = Set<Point>()
        for (i,s) in graph.segments.enumerated() where !s.footpath {
            guard let spans = sides[s.road], !reservedApproach(i) else { continue }
            let a = node(s.a), b = node(s.b)
            guard spans.contains(where:{ ($0==a && $1==b) || ($1==a && $0==b) }) else { continue }
            lanes.append(i)
            ends.formUnion([a,b])
        }
        guard !lanes.isEmpty else { return [] }

        // First look for a collector junction within one road width of
        // either gate. Most parks never need a detailed route check.
        var close = Set<Point>()
        for e in edges where e.kind == .metro && simd_distance_squared(e.a,e.b)<14*14 {
            if ends.contains(e.a) { close.insert(e.a) }
            if ends.contains(e.b) { close.insert(e.b) }
        }
        guard !close.isEmpty else { return [] }
        let index = ApproachIndex(survey,graph)
        var slots = [Int:Int](), fixed = Set<Point>()
        for (slot,e) in edges.enumerated() {
            guard e.kind == .metro else { fixed.insert(e.a); fixed.insert(e.b); continue }
            if let arm = index.streets[e.a]?.first(where:{ $0.point==e.b }) {
                slots[arm.index] = slot
            }
        }
        var locked = Set<Int>(), removed = Set<Int>(), edits = [(Int,Int)]()
        for i in lanes where !locked.contains(i) {
            let s = graph.segments[i], u = node(s.a), v = node(s.b)
            guard let slot = slots[i], !fixed.contains(u), !fixed.contains(v),
                  close.contains(u) || close.contains(v),
                  let first = index.streets[u], let last = index.streets[v],
                  [first,last].allSatisfy({ arms in
                      arms.filter { slots[$0.index] != nil && !removed.contains($0.index) }.count>=3
                  }) else { continue }
            // A different occupied block may rely on this curb. Check
            // the actual interval, as the road ID can span many blocks.
            let length = simd_distance(u,v), axis = (v-u)/length
            guard !graph.occupied.contains(where:{ id in
                let poly = survey.blocks[id].outline
                for j in poly.indices where poly[j].incoming==s.road && !parks.contains(id) {
                    let a = simd_dot(poly[j].p-u,axis)
                    let b = simd_dot(poly[(j+poly.count-1)%poly.count].p-u,axis)
                    if min(length,max(a,b))-max(0,min(a,b))>1 { return true }
                }
                return false
            }) else { continue }
            // The other three sides of the wedge must still be public
            // roads. A side street can subdivide the collector. Keep
            // every witness segment intact for subsequent park edits.
            func bypass(_ start:Point,_ end:Point) -> [Int]? {
                guard close.contains(start) else { return nil }
                let direction = (end-start)/length
                func live(_ a:ApproachIndex.Arm) -> Bool {
                    a.index != i && slots[a.index] != nil && !removed.contains(a.index)
                }
                func follow(_ p:Point,_ distance:Double,_ path:[Int]) -> [Int]? {
                    guard path.count<=5, distance<length*1.38 else { return nil }
                    if p==end { return path }
                    for arm in index.streets[p] ?? [] where live(arm) && !path.contains(arm.index) {
                        let d = simd_distance(p,arm.point)
                        if path.isEmpty {
                            guard d<14, arm.width>=9.5 else { continue }
                        } else if arm.point==end {
                            guard path.count>=2, d<55 else { continue }
                        } else {
                            guard arm.width>=9.5, simd_dot(arm.point-p,direction)>0.95*d else { continue }
                        }
                        if let route = follow(arm.point,distance+d,path+[arm.index]) { return route }
                    }
                    return nil
                }
                return follow(start,0,[])
            }
            guard let route = bypass(u,v) ?? bypass(v,u) else { continue }
            locked.formUnion(route)
            removed.insert(i)
            edits.append((i,slot))
        }
        return edits
    }
}

extension PublicSpace {
    /// The original exits meet the sidewalk of the surveyed street. When
    /// a narrower park path survives in its place, take the last few
    /// metres to that actual path, after trimming it at both junctions.
    mutating func connectWalks(_ walks:[Edge]) {
        for (i,dir) in [axis,-axis,normal,-normal].enumerated() where i<exits.count {
            let a = center+dir*exits[i]
            var reach = 15.0
            for walk in walks {
                guard let (t,_) = StreetNetworkMap.intersection(a,a+dir*15,walk.a,walk.b) else { continue }
                reach = min(reach,t*15)
            }
            if reach<15 { exits[i] += max(0,reach-0.6) }
        }
    }
}
