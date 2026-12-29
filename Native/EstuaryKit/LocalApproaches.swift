import simd

/// Retain segment indices so widening one approach does not affect every
/// block along a historical line that happens to have the same survey ID.
struct ApproachIndex {
    struct Arm {
        let point:Point
        let index:Int
        let width:Double
    }
    var streets = [Point:[Arm]]()
    static func node(_ p:Point) -> Point { (p*100).rounded(.toNearestOrAwayFromZero)/100 }

    init(_ survey:CitySurvey,_ graph:CitySurvey.Graph) {
        streets.reserveCapacity(graph.segments.count)
        for (i,e) in graph.segments.enumerated() where !e.footpath {
            let a = Self.node(e.a), b = Self.node(e.b)
            guard a != b else { continue }
            let w = survey.roads[e.road].width
            streets[a,default:[]].append(Arm(point:b,index:i,width:w))
            streets[b,default:[]].append(Arm(point:a,index:i,width:w))
        }
    }

    /// A junction one or two blocks from the main street can serve a ramp.
    /// Follow the shortest usable approach, favouring straight continuations.
    func approach(_ p:Point, from origin:Point) -> [Int]? {
        var best = 390.0, answer:[Int]?
        func walk(_ a:Point,_ direction:Point,_ score:Double,_ path:[Int]) {
            guard score<best,let exits = streets[a] else { return }
            if exits.contains(where:{ $0.width>=9.5 }) {
                best = score
                answer = path
                return
            }
            guard path.count<5 else { return }
            for exit in exits where !path.contains(exit.index) {
                let delta = exit.point-a
                let alignment = simd_dot(simd_normalize(delta),direction)
                guard alignment > -0.48 else { continue }
                walk(exit.point,simd_normalize(delta),score+simd_length(delta)+50*(1-alignment),path+[exit.index])
            }
        }
        walk(Self.node(p),simd_normalize(p-origin),0,[])
        return answer
    }
}

extension CitySurvey.Graph {
    /// At a change of survey bearing a small triangular lot can carry
    /// overlapping carriageways. Retain its narrow edge as pedestrian
    /// frontage only if a short, independent route covers the same block.
    func retiringWedges(_ survey:CitySurvey, goods:(Point)->Bool = { _ in false },
                        greenway:(Segment,Segment)->Void = { _,_ in }) -> Self {
        let index = ApproachIndex(survey,self)
        var paths = Set<Int>()
        for (i,e) in segments.enumerated() where !e.footpath && survey.roads[e.road].width<9.5 {
            let a = ApproachIndex.node(e.a), b = ApproachIndex.node(e.b)
            let length = simd_distance(a,b)
            guard length>=24, length<175,
                  max(abs(a.x),abs(a.y),abs(b.x),abs(b.y))<CruiseColumn.width/2-240 else { continue }
            func duplicate(_ start:Point,_ end:Point) -> Bool {
                guard let exits = index.streets[start], exits.count>=3,
                      let others = index.streets[end], others.count>=3 else { return false }
                let axis = simd_normalize(end-start)
                for trunk in exits where trunk.width>=9.5 {
                    guard simd_dot(axis,simd_normalize(trunk.point-start))>0.95 else { continue }
                    let gap = simd_distance(trunk.point,end)
                    guard gap<55, gap<length*0.47 else { continue }
                    // The wider road can have an intervening side street.
                    for last in others where last.index != i && !paths.contains(last.index) {
                        if last.point==trunk.point { return true }
                        if simd_distance(last.point,end)<55 &&
                           (index.streets[trunk.point] ?? []).contains(where:{
                               $0.point==last.point && !paths.contains($0.index)
                           }) { return true }
                    }
                }
                return false
            }
            if duplicate(a,b) || duplicate(b,a) { paths.insert(i) }
        }
        // Offset junctions have no shared tip. Test them after the
        // triangular paths so no detour can rely on a retired street.
        var keep = Set<Int>(), walks = [Int:[Int]](), links = [(Int,Int)]()
        for (i,e) in segments.enumerated() where !e.footpath && survey.roads[e.road].era>0 &&
            survey.roads[e.road].width<9 && !paths.contains(i) && !keep.contains(i) {
            let run = simd_distance_squared(e.a,e.b)
            guard run>=54*54, run<=110*110,
                  max(abs(e.a.x),abs(e.a.y),abs(e.b.x),abs(e.b.y))<CruiseColumn.width/2-400 else { continue }
            let a = ApproachIndex.node(e.a), b = ApproachIndex.node(e.b)
            func crowded(_ p:Point) -> Bool {
                guard let arms = index.streets[p], arms.count==3 else { return false }
                return arms.contains { simd_distance_squared(p,$0.point)<30*30 }
            }
            guard crowded(a) || crowded(b) else { continue }
            func route(_ p:Point,_ q:Point) -> [Int]? {
                ApproachIndex.greenway(from:p,to:q,via:i) { node in
                    (index.streets[node] ?? []).filter { !paths.contains($0.index) }
                }
            }
            if let detour = route(a,b) ?? route(b,a) {
                keep.formUnion(detour)
                // Keep both exits at each end available to vehicles.
                for p in [a,b] {
                    for arm in index.streets[p] ?? [] { keep.insert(arm.index) }
                }
                paths.insert(i)
                walks[e.road,default:[]].append(i)
                links.append((i,detour[1]))
            }
        }
        // Residential doors can front the path when both ends retain
        // street access. Protect loading access on either side, including
        // industrial blocks generated by a regional freight corridor.
        if !walks.isEmpty {
            for id in occupied {
                let block = survey.blocks[id]
                for (j,v) in block.outline.enumerated() {
                    guard let candidates = walks[v.incoming] else { continue }
                    for i in candidates {
                        let e = segments[i]
                        if ApproachIndex.servesLoading(block,side:j,from:e.a,to:e.b,goods:goods) {
                            paths.remove(i)
                        }
                    }
                }
            }
        }
        if paths.isEmpty { return self }
        for (i,j) in links where paths.contains(i) {
            greenway(segments[i],segments[j])
        }
        var copy = segments
        for i in paths {
            let s = segments[i]
            copy[i] = Segment(a:s.a,b:s.b,road:s.road,component:s.component,footpath:true)
        }
        return Self(segments:copy,occupied:occupied,components:components)
    }
}

extension ApproachIndex {
    /// Three overlapping tees on a collector. Bring the two opposing arms
    /// into one crossing, then feed the fifth arm into a side street.
    struct Cluster {
        let tee:Point
        let stubs:[Arm]
        let branch, receiver:Int
        let outer:[Arm]

        /// Keep the existing building line. Only the final approach
        /// swings over to the new tee, easing the turn on a quadratic.
        func approach(from end:Point,center:Point) -> [Point]? {
            let span = simd_distance(end,center)
            let shift = tee-center, reach = simd_length(shift)
            let turn = max(44,reach*1.3)
            guard span>turn+65 else { return nil }
            let axis = (end-center)/span
            let bend = center+axis*turn
            let out = simd_normalize(tee-bend)
            // Approach the receiving road nearly square and avoid
            // doubling back along the same frontage.
            guard abs(simd_dot(out,shift))<reach*0.55, simd_dot(-axis,out)>0.54 else { return nil }
            let a = bend+axis*13, b = bend+out*13
            return [end,a,(a+2*bend+b)*0.25,b,tee]
        }
    }

    func cluster(_ center:Point,first:Int) -> Cluster? {
        guard let arms = streets[center], arms.count==3 else { return nil }
        let short = arms.filter { simd_distance($0.point,center)<12 }
        guard short.count==2, short[0].index==first,
              let branch = arms.first(where:{ simd_distance($0.point,center)>65 && $0.width<9.5 }) else { return nil }
        let axis = simd_normalize(short[0].point-center)
        let direction = simd_normalize(branch.point-center)
        guard simd_dot(axis,simd_normalize(short[1].point-center)) < -0.995,
              abs(simd_dot(direction,axis))>0.72 else { return nil }
        var through = [Arm](), sides = [Arm]()
        for stub in short {
            guard let ends = streets[stub.point], ends.count==3 else { return nil }
            let along = simd_normalize(stub.point-center)
            for e in ends where e.index != stub.index {
                let v = e.point-center
                guard simd_length_squared(v)>55*55 else { return nil }
                let dot = simd_dot(along,simd_normalize(v))
                if dot>0.98 { through.append(e) }
                else if abs(dot)<0.65 { sides.append(e) }
                else { return nil }
            }
        }
        guard through.count==2,sides.count==2,
              simd_dot(simd_normalize(sides[0].point-center),simd_normalize(sides[1].point-center)) < -0.78 else { return nil }
        let side = Point(-axis.y,axis.x)
        guard let receiver = sides.first(where:{ simd_dot($0.point-center,side)*simd_dot(direction,side)>0 }) else { return nil }
        let u = simd_normalize(receiver.point-center)
        let tee = center+u*min(38,simd_distance(receiver.point,center)*0.4)
        guard abs(simd_dot(simd_normalize(branch.point-tee),u))<0.58 else { return nil }
        return Cluster(tee:tee,stubs:short,
                       branch:branch.index,receiver:receiver.index,outer:through+sides+[branch])
    }
}
