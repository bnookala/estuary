import Foundation
import simd

/// Circular fillet between two surveyed tangents. Limit each cutback
/// to a fraction of its shortest leg so adjacent bends cannot meet.
enum StreetArc {
    static func points(_ a:Point,_ p:Point,_ b:Point,radius:Double) -> [Point]? {
        let short = min(simd_distance(a,p),simd_distance(b,p))
        guard short>65 else { return nil }
        let u = simd_normalize(a-p), v = simd_normalize(b-p), dot = simd_dot(u,v)
        guard abs(dot)<0.42 else { return nil }
        let turn = acos(-dot)
        let r = min(radius,short*0.32/tan(turn/2))
        let tangent = r*tan(turn/2)
        let start = p+u*tangent, end = p+v*tangent
        let normal = simd_normalize(v-u*dot)
        let count = Int(ceil(turn/(Double.pi/16)))
        var points = [start]
        for step in 1..<count {
            let t = turn*Double(step)/Double(count)
            points.append(start-u*(r*sin(t))+normal*(r*(1-cos(t))))
        }
        points.append(end)
        return points
    }
}

extension CitySurvey.Graph {
    /// At the edge of a survey, keep the usable frontage of a narrow grant
    /// without paving an entire loop around its back garden. Only release a
    /// private chain of corners with a surviving route around the same block.
    private func trimmingReturns(_ survey: CitySurvey, _ index: ApproachIndex, fixed:Set<Point>) -> Self {
        var retired = Set<Int>(), released = Set<Int>(), protected = Set<Int>()
        for id in occupied {
            let block = survey.blocks[id], v = block.outline, n = v.count
            guard (4...5).contains(n), !block.park, !block.industry,
                  max(abs(block.center.x),abs(block.center.y))<CruiseColumn.width/2-500 else { continue }
            func p(_ i:Int) -> Point { ApproachIndex.node(v[i % n].p) }
            for i in v.indices {
                let a = p(i), b = p(i+1), c = p(i+2), d = p(i+3)
                guard index.streets[b]?.count == 2 else { continue }
                let u = a-b, run = c-b, w = d-c
                let length = simd_length(run)
                guard length>1 else { continue }
                let depth = max(simd_length(u),simd_length(w))
                let edges:Int
                var start = i
                if index.streets[c]?.count == 2, depth<56, length>depth*3.2,
                   abs(simd_dot(run/length,simd_normalize(d-a)))>0.95 {
                    // A shallow strip with one street along either long side.
                    if n==4, survey.roads[v[(i+2)%n].incoming].width>=9.5,
                       survey.roads[v[i].incoming].width<9 {
                        // Preserve the older, wider alignment. Keep a cross
                        // street at the end that serves the next grant.
                        if index.streets[a]?.count==2 { start = i+3 }
                        else if index.streets[d]?.count==2 { start = i+2 }
                        else { continue }
                        edges = 2
                    } else {
                        edges = 3
                    }
                } else if n==4, index.streets[d]?.count==3,
                          index.streets[c]?.count==2,
                          simd_length(w)>100, length<95,
                          simd_dot(simd_normalize(c-d),simd_normalize(a-d))>0.85,
                          survey.roads[v[(i+3)%n].incoming].width<9,
                          survey.roads[v[(i+2)%n].incoming].width>=9.5 {
                    // An acute fork splits two long approaches. The side
                    // backed by a collector can use a direct tee instead.
                    start = i+2
                    edges = 1
                } else if n==4, max(length,simd_length(u))<160,
                          min(length,simd_length(u))>40,
                          simd_dot(simd_normalize(u),run/length)>0.5,
                          survey.roads[v[(i+1)%n].incoming].width<9,
                          survey.roads[v[(i+2)%n].incoming].width<9,
                          survey.roads[v[(i+3)%n].incoming].width>=9.5,
                          survey.roads[v[i].incoming].width>=9.5 {
                    // Two unshared local legs returning to a collector pair.
                    edges = 2
                } else { continue }
                // An intermediate tee must stay on a retained side. Trace
                // the full return route before removing anything, including
                // short spans introduced by a grant on the opposite side.
                var loop = [Int]()
                for j in start..<(start+n) {
                    let end = p(j+1), road = v[(j+1)%n].incoming
                    var at = p(j)
                    while at != end {
                        guard let arm = index.streets[at]?.first(where:{
                            segments[$0.index].road==road && !retired.contains($0.index)
                                && ($0.point==end || (j>=start+edges && simd_distance_squared($0.point,end)<simd_distance_squared(at,end)))
                        }) else { break }
                        loop.append(arm.index)
                        at = arm.point
                    }
                    if at != end { loop.removeAll(); break }
                }
                guard loop.count>=n, protected.isDisjoint(with:loop.prefix(edges)),
                      (1..<edges).allSatisfy({ !fixed.contains(p(start+$0)) }) else { continue }
                retired.formUnion(loop.prefix(edges))
                protected.formUnion(loop.dropFirst(edges))
                // A retired diagonal need not remove homes along the two
                // surviving parallel streets. Match UrbanFabric's frontage
                // rule and replat when any row would face a vanished curb.
                let removedRoads = Set(loop.prefix(edges).map { segments[$0].road })
                let fronts = v.filter { abs(simd_dot(survey.roads[$0.incoming].axis,block.direction))>0.999999 }
                if edges>1 || fronts.isEmpty || fronts.contains(where:{ removedRoads.contains($0.incoming) }) {
                    released.insert(id)
                }
                break
            }
        }
        guard !retired.isEmpty else { return self }
        // DistrictEdge replats the released land solely against surviving curbs.
        let keep = occupied.indices.filter { !released.contains(occupied[$0]) }
        return Self(segments:segments.indices.compactMap { retired.contains($0) ? nil:segments[$0] },
                    occupied:keep.map { occupied[$0] },components:keep.map { components[$0] })
    }

    /// Finish a missing piece of the original street between two subdivisions,
    /// and remove the few metres of stagger at an otherwise ordinary tee.
    func refiningBlocks(_ survey:CitySurvey, clear:(Point,Point)->Bool, reserve:inout Clearing,
                        landing:(Point)->Bool = { _ in false },
                        changedFrontage:(Int)->Void = { _ in }) -> Self {
        let original = ApproachIndex(survey,self)
        let walkEnds = Set(segments.filter(\.footpath).flatMap {
            [ApproachIndex.node($0.a),ApproachIndex.node($0.b)]
        })
        let graph = trimmingReturns(survey,original,fixed:walkEnds)
        let index = graph.segments.count==segments.count ? original:ApproachIndex(survey,graph)
        var lines = graph.segments, removed = Set<Int>(), moved = Set<Point>()
        typealias Cell = SIMD2<Int>
        var bins = [Cell:[Int]]()
        func cells(_ a:Point,_ b:Point, margin:Double = 0, _ visit:(Cell)->Void) {
            let lo = ((simd_min(a,b)-margin)/160).rounded(.down)
            let hi = ((simd_max(a,b)+margin)/160).rounded(.down)
            for x in Int(lo.x)...Int(hi.x) {
                for y in Int(lo.y)...Int(hi.y) { visit(Cell(x,y)) }
            }
        }
        func interior(_ p:Point) -> Bool { max(abs(p.x),abs(p.y))<CruiseColumn.width/2-240 }
        func fits(_ a:Point,_ b:Point, skipping:Int = -1,_ second:Int = -1,_ third:Int = -1,
                  replacing:Set<Int> = []) -> Bool {
            guard interior(a),interior(b),clear(a,b) else { return false }
            var ok = true
            cells(a,b,margin:14) { cell in
                guard ok, let nearby = bins[cell] else { return }
                for i in nearby where i != skipping && i != second && i != third && !removed.contains(i) {
                    if !replacing.isEmpty && replacing.contains(i) { continue }
                    let e = lines[i]
                    if e.footpath && (simd_distance_squared(a,e.a)<0.0004 || simd_distance_squared(a,e.b)<0.0004 ||
                        simd_distance_squared(b,e.a)<0.0004 || simd_distance_squared(b,e.b)<0.0004) { continue }
                    if StreetNetworkMap.conflicts(a,b,with:.init(e.a,e.b,.metro),clearance:14) {
                        ok = false
                        return
                    }
                }
            }
            return ok
        }
        func record(_ i:Int) {
            let e = lines[i]
            cells(e.a,e.b) { bins[$0,default:[]].append(i) }
            // Existing grants already include the original street and a
            // two-metre verge. Reserve only the portion that has left it.
            let n = max(1,Int(ceil(simd_distance(e.a,e.b)/5)))
            for j in 0...n {
                let p = e.a+(e.b-e.a)*(Double(j)/Double(n))
                if i<graph.segments.count {
                    let old = graph.segments[i], axis = old.b-old.a
                    let t = max(0,min(1,simd_dot(p-old.a,axis)/simd_length_squared(axis)))
                    if simd_distance_squared(p,old.a+axis*t)<4 { continue }
                }
                reserve.reserve(p,survey.roads[e.road].width/2+2.5)
            }
        }
        for (i,e) in lines.enumerated() { cells(e.a,e.b) { bins[$0,default:[]].append(i) } }
        // Graph emits each survey line in increasing chainage. Two surviving
        // spans of one collector may be separated by a rejected building plot.
        var previous = [Int:Segment]()
        for e in graph.segments where !e.footpath && survey.roads[e.road].width>=9.5 {
            guard let before = previous.updateValue(e,forKey:e.road) else { continue }
            let a = before.b, b = e.a, gap = simd_distance(a,b)
            guard gap>18, gap<125,
                  simd_dot(survey.roads[e.road].axis,(b-a)/gap)>0.99999,
                  (index.streets[ApproachIndex.node(a)]?.count ?? 4)<4,
                  (index.streets[ApproachIndex.node(b)]?.count ?? 4)<4,
                  fits(a,b) else { continue }
            lines.append(Segment(a:a,b:b,road:e.road,component:e.component,footpath:false))
            moved.insert(ApproachIndex.node(a))
            moved.insert(ApproachIndex.node(b))
            record(lines.count-1)
        }
        // A released return may leave one end of a collector short of a
        // facing junction. Aim that last unshared leg straight at the tee
        // when the opposite side also continues in the same direction.
        // Preserve the endpoint of a local frontage when only a short
        // missing link separates it from a facing collector. Later routing
        // considers disconnected components, not detours around one block.
        var linked = Set<Point>()
        for (i,e) in graph.segments.enumerated() where !e.footpath {
            for (end,start) in [(e.a,e.b),(e.b,e.a)] {
                let p = ApproachIndex.node(end), a = ApproachIndex.node(start)
                guard index.streets[p]?.count==1, original.streets[p]?.count==2, !walkEnds.contains(p),
                      !moved.contains(p), !moved.contains(a) else { continue }
                let local = survey.roads[e.road].width<9.5
                var best = local ? 52.0:145.0, target:Point?
                cells(p,p,margin:best) { cell in
                    for j in bins[cell] ?? [] where j != i {
                        for point in [lines[j].a,lines[j].b] {
                            let q = ApproachIndex.node(point), gap = simd_distance(p,q)
                            guard gap>18, gap<best, !linked.contains(q), !moved.contains(q) || local,
                                  let arms = index.streets[q],
                                  // An avenue with one collector arm and a tee just
                                  // behind its curb still accepts a facing collector.
                                  arms.count==2 || (!local && arms.count==1 &&
                                      simd_distance(arms[0].point,q)<42 &&
                                      index.streets[arms[0].point]?.count==3 && reserve.contains(q)),
                                  simd_dot(simd_normalize(p-a),simd_normalize(q-p))>0.66,
                                  arms.contains(where:{ (!local || $0.width>=9.5) &&
                                      simd_dot(simd_normalize($0.point-q),simd_normalize(q-(local ? p:a)))>0.84 }),
                                  local ? fits(p,q):fits(a,q,skipping:i) else { continue }
                            best = gap
                            target = q
                        }
                    }
                }
                guard let q = target else { continue }
                if local {
                    lines.append(Segment(a:end,b:q,road:e.road,component:e.component,footpath:false))
                    linked.formUnion([p,q])
                    record(lines.count-1)
                    continue
                }
                lines[i] = Segment(a:end==e.a ? q:e.a,b:end==e.b ? q:e.b,
                                   road:e.road,component:e.component,footpath:false)
                moved.formUnion([a,p,q])
                record(i)
            }
        }
        moved.formUnion(linked)
        // Revisit the entire cluster as a unit. Check the new geometry
        // against every unaffected street and retain the old node on failure.
        for (i,e) in graph.segments.enumerated() where !e.footpath && simd_distance_squared(e.a,e.b)<12*12 {
            for point in [e.a,e.b] {
                let p = ApproachIndex.node(point)
                guard let c = index.cluster(p,first:i) else { continue }
                let affected = [p]+c.stubs.map(\.point)+c.outer.map(\.point)
                guard moved.isDisjoint(with:affected),
                      walkEnds.isDisjoint(with:c.stubs.map(\.point)) else { continue }
                var replacements = [Segment]()
                for a in c.outer {
                    let line = lines[a.index]
                    let q = (a.index==c.receiver || a.index==c.branch) ? c.tee:p
                    let start = ApproachIndex.node(line.a)==a.point
                    replacements.append(Segment(a:start ? line.a:q,b:start ? q:line.b,
                                                road:line.road,component:line.component,footpath:false))
                }
                let side = lines[c.receiver]
                replacements.append(Segment(a:p,b:c.tee,road:side.road,component:side.component,footpath:false))
                let slots = c.outer.map(\.index)+[i]
                let obsolete = c.stubs[1].index
                let replacing = Set(slots+[obsolete])
                func feasible(_ edits:[Segment]) -> Bool {
                    edits.enumerated().allSatisfy { k,line in
                        fits(line.a,line.b,replacing:replacing) && !edits.prefix(k).contains {
                            StreetNetworkMap.conflicts(line.a,line.b,with:.init($0.a,$0.b,.metro),clearance:14)
                        }
                    }
                }
                // Test the preserved frontage and the bend together.
                // Keep the straight layout as a fallback on tight sites.
                if let k = slots.firstIndex(of:c.branch),
                   let points = c.approach(from:c.outer[k].point,center:p) {
                    let lane = replacements[k]
                    var eased = replacements
                    for (j,pair) in zip(points,points.dropFirst()).enumerated() {
                        let piece = Segment(a:pair.0,b:pair.1,road:lane.road,component:lane.component,footpath:false)
                        if j==0 { eased[k] = piece }
                        else { eased.append(piece) }
                    }
                    if feasible(eased) { replacements = eased }
                }
                guard feasible(replacements) else { continue }
                removed.insert(obsolete)
                for (k,new) in zip(slots,replacements) {
                    lines[k] = new
                    record(k)
                }
                for piece in replacements.dropFirst(slots.count) {
                    lines.append(piece)
                    record(lines.count-1)
                }
                moved.formUnion(affected)
            }
        }
        // A subdivision meeting a diagonal street can put its first tee
        // inside the through lanes. Take the minor street out along the
        // cross street before letting it turn back to the original bearing.
        // Every old destination survives, including both ends of the spine.
        func turnOut(_ p:Point,_ q:Point,_ i:Int) -> Bool {
            guard !walkEnds.contains(q), let trunk = index.streets[p],
                  let sides = index.streets[q], trunk.count==3, sides.count==3 else { return false }
            let spine = trunk.filter { $0.index != i }
            let branch = sides.filter { $0.index != i }
            guard spine.count==2,branch.count==2,branch.allSatisfy({ arm in
                arm.width<9.5 && !moved.contains(arm.point) && simd_distance(arm.point,q)>63
            }) else { return false }
            let axis = simd_normalize(spine[0].point-p)
            let peel = simd_normalize(q-p)
            guard simd_dot(axis,simd_normalize(spine[1].point-p)) < -0.97,
                  abs(simd_dot(peel,axis))>0.82 else { return false }
            for j in 0...1 {
                let local = branch[j], street = branch[1-j]
                let outward = simd_normalize(street.point-p)
                guard simd_dot(simd_normalize(local.point-q),peel)>0.95,
                      abs(simd_dot(axis,outward))<0.57 else { continue }
                let offset = min(32,0.34*simd_distance(street.point,p))
                let t = p+outward*offset
                let heading = simd_normalize(local.point-t)
                guard abs(simd_dot(outward,heading))<0.58,
                      simd_dot(heading,simd_normalize(local.point-q))>0.90,
                      fits(p,t,skipping:i,street.index,local.index),
                      fits(t,street.point,skipping:i,street.index,local.index),
                      fits(t,local.point,skipping:i,street.index,local.index) else { continue }
                for k in [i,street.index,local.index] {
                    let old = lines[k]
                    lines[k] = Segment(a:ApproachIndex.node(old.a)==q ? t:old.a,
                                       b:ApproachIndex.node(old.b)==q ? t:old.b,
                                       road:k==i ? lines[street.index].road:old.road,
                                       component:old.component,footpath:false)
                    record(k)
                }
                moved.formUnion([p,q,local.point,street.point])
                return true
            }
            return false
        }
        for (i,e) in graph.segments.enumerated() where !e.footpath && simd_distance_squared(e.a,e.b)<18*18 {
            let a = ApproachIndex.node(e.a), b = ApproachIndex.node(e.b)
            if a==b || moved.contains(a) || moved.contains(b) { continue }
            if !turnOut(a,b,i) { _ = turnOut(b,a,i) }
        }
        for (i,e) in graph.segments.enumerated() where !e.footpath && simd_distance_squared(e.a,e.b)<18*18 {
            let a = ApproachIndex.node(e.a), b = ApproachIndex.node(e.b)
            guard !moved.contains(a), !moved.contains(b) else { continue }
            let p = index.streets[a]?.count==2 ? a:b, q = p==a ? b:a
            guard let arms = index.streets[p], arms.count==2, index.streets[q]?.count==3,
                  let arm = arms.first(where:{ $0.index != i }),
                  !removed.contains(arm.index), !walkEnds.contains(p) else { continue }
            // The far junction may already have moved. Follow its actual
            // bearing, keeping that endpoint exactly where it was placed.
            let old = lines[arm.index]
            guard ApproachIndex.node(old.a)==p || ApproachIndex.node(old.b)==p else { continue }
            let far = ApproachIndex.node(old.a)==p ? old.b:old.a
            guard simd_distance(far,q)>(walkEnds.contains(arm.point) ? 22:40),
                  fits(far,q,skipping:i,arm.index) else { continue }
            lines[arm.index] = Segment(a:ApproachIndex.node(old.a)==p ? q:old.a,
                                       b:ApproachIndex.node(old.b)==p ? q:old.b,
                                       road:old.road,component:old.component,footpath:false)
            moved.formUnion([a,b,arm.point])
            removed.insert(i)
            record(arm.index)
        }
        // Two adjacent tees closer than the width of a crossing can be
        // one four-way junction. Move the pair of shorter approaches as
        // a unit, keeping the longer through street and every destination.
        for (i,e) in graph.segments.enumerated() where !e.footpath && simd_distance_squared(e.a,e.b)<14*14 {
            let a = ApproachIndex.node(e.a), b = ApproachIndex.node(e.b)
            guard let first = index.streets[a], let last = index.streets[b],
                  first.count==3, last.count==3, !walkEnds.contains(a), !walkEnds.contains(b),
                  !moved.contains(a), !moved.contains(b) else { continue }
            let left = first.filter { $0.index != i }, right = last.filter { $0.index != i }
            let arms = left+right
            guard arms.count==4, arms.allSatisfy({ !moved.contains($0.point) &&
                min(simd_distance(a,$0.point),simd_distance(b,$0.point))>24 }) else { continue }
            let toMove = left.reduce(0.0){ $0+simd_distance($1.point,a) } <
                        right.reduce(0.0){ $0+simd_distance($1.point,b) } ? left:right
            let from = toMove[0].index==left[0].index ? a:b
            let q = from==a ? b:a
            let axes = arms.map { simd_normalize($0.point-q) }
            guard axes.indices.allSatisfy({ j in
                axes.prefix(j).allSatisfy { simd_dot(axes[j],$0)<0.74 }
            }), toMove.allSatisfy({ fits(q,$0.point,skipping:i,toMove[0].index,toMove[1].index) }) else { continue }
            for arm in toMove {
                let old = lines[arm.index]
                lines[arm.index] = Segment(a:ApproachIndex.node(old.a)==from ? q:old.a,
                                           b:ApproachIndex.node(old.b)==from ? q:old.b,
                                           road:old.road,component:old.component,footpath:false)
                record(arm.index)
            }
            removed.insert(i)
            moved.formUnion([a,b])
            moved.formUnion(arms.map(\.point))
        }
        // Earlier edits can expose a second tiny jog at the opposite
        // end of a street. Read the current segments from the spatial
        // index, including replacements, before making a second cut.
        func incident(_ at:Point) -> [ApproachIndex.Arm] {
            var arms = [ApproachIndex.Arm]()
            cells(at,at,margin:0.01) { c in
                for i in bins[c] ?? [] where !removed.contains(i) {
                    let e = lines[i]
                    guard !e.footpath else { continue }
                    let a = ApproachIndex.node(e.a), b = ApproachIndex.node(e.b)
                    guard a != b, a==at || b==at, !arms.contains(where:{ $0.index==i }) else { continue }
                    arms.append(.init(point:a==at ? b:a,index:i,width:survey.roads[e.road].width))
                }
            }
            return arms
        }
        var revised = Set<Point>()
        for i in graph.segments.indices where !removed.contains(i) {
            let e = lines[i]
            guard !e.footpath, simd_distance_squared(e.a,e.b)<10*10 else { continue }
            let a = ApproachIndex.node(e.a), b = ApproachIndex.node(e.b)
            let left = incident(a), right = incident(b)
            let p = left.count==2 ? a:b, q = p==a ? b:a
            let bend = p==a ? left:right, tee = p==a ? right:left
            guard bend.count==2, tee.count==3, !walkEnds.contains(p), !reserve.contains(p),
                  let far = bend.first(where:{ $0.index != i }), far.width<9.5,
                  simd_distance(far.point,q)>45,
                  tee.contains(where:{ $0.index != i && simd_dot(simd_normalize($0.point-q),
                                  simd_normalize(far.point-q)) < -0.84 }),
                  fits(far.point,q,skipping:i,far.index) else { continue }
            let old = lines[far.index]
            lines[far.index] = Segment(a:ApproachIndex.node(old.a)==p ? q:old.a,
                                       b:ApproachIndex.node(old.b)==p ? q:old.b,
                                       road:old.road,component:old.component,footpath:false)
            moved.formUnion([a,b,far.point])
            removed.insert(i)
            record(far.index)
        }
        // Replace three converging returns with an ordinary tee. All
        // outside junctions stay fixed. Where the outer street continues
        // across a short gap, restore that block along its original line.
        for i in graph.segments.indices where !removed.contains(i) {
            let e = lines[i]
            guard !e.footpath, survey.roads[e.road].width>=9.5,
                  (0.01...400).contains(simd_distance_squared(e.a,e.b)) else { continue }
            let a = ApproachIndex.node(e.a), b = ApproachIndex.node(e.b)
            guard let f = ApproachIndex.fan(a,b,via:i,arms:incident) ?? ApproachIndex.fan(b,a,via:i,arms:incident),
                  interior(f.tip), interior(f.fork),
                  !walkEnds.contains(f.tip), !walkEnds.contains(f.fork),
                  !reserve.contains(f.tip), !reserve.contains(f.fork) else { continue }
            let left = f.trunk.point, right = f.outside.point
            let slots = [i,f.trunk.index,f.middle.index,f.outside.index]
            let replacing = Set(slots)
            guard fits(left,f.tee,replacing:replacing), fits(f.tee,right,replacing:replacing),
                  fits(f.tee,f.middle.point,replacing:replacing) else { continue }
            let outer = lines[f.outside.index], middle = lines[f.middle.index]
            let cross = lines[f.crossStreet]
            var extensionEnd:Point?
            let axis = simd_normalize(f.tip-right)
            cells(f.tip,f.tip,margin:90) { c in
                for j in bins[c] ?? [] where !removed.contains(j) && !replacing.contains(j) &&
                    lines[j].road==outer.road && !lines[j].footpath {
                    for q in [ApproachIndex.node(lines[j].a),ApproachIndex.node(lines[j].b)] {
                        let gap = simd_distance(q,f.tip)
                        guard gap>1, gap<(extensionEnd.map { simd_distance(f.tip,$0) } ?? 90),
                              simd_dot((q-f.tip)/gap,axis)>0.999,
                              incident(q).count<4, fits(right,q,replacing:replacing) else { continue }
                        extensionEnd = q
                    }
                }
            }
            for k in slots { changedFrontage(lines[k].road) }
            lines[i] = Segment(a:left,b:f.tee,road:cross.road,component:cross.component,footpath:false)
            lines[f.trunk.index] = Segment(a:f.tee,b:right,road:cross.road,component:cross.component,footpath:false)
            lines[f.middle.index] = Segment(a:f.tee,b:f.middle.point,road:middle.road,component:middle.component,footpath:false)
            if let end = extensionEnd {
                lines[f.outside.index] = Segment(a:end,b:right,road:outer.road,component:outer.component,footpath:false)
                moved.insert(end)
            } else { removed.insert(f.outside.index) }
            moved.formUnion([left,right,f.tip,f.fork,f.middle.point])
            for k in slots where !removed.contains(k) { record(k) }
        }
        // Only a cross street without parcel frontage can be retired.
        // Compare intervals, since a survey ID may run for kilometres.
        var triangles = [(Int,ApproachIndex.Triangle)]()
        for i in graph.segments.indices where !removed.contains(i) {
            let e = lines[i]
            guard !e.footpath, survey.roads[e.road].width>=10,
                  simd_distance_squared(e.a,e.b)<18*18 else { continue }
            let a = ApproachIndex.node(e.a), b = ApproachIndex.node(e.b)
            if let t = ApproachIndex.triangle(a,b,via:i,arms:incident) ?? ApproachIndex.triangle(b,a,via:i,arms:incident) { triangles.append((i,t)) }
        }
        if !triangles.isEmpty {
            let ids = Set(triangles.map { lines[$0.1.redundant].road })
            var protected = [Int:[(Double,Double)]]()
            for k in graph.occupied {
                let block = survey.blocks[k], v = block.outline
                guard !block.park, v.contains(where:{ ids.contains($0.incoming) }) else { continue }
                // A clipped wedge may have no edge on its original bearing.
                // Like the lot survey, use its longest edge in that case.
                func tangent(_ j:Int) -> Point { v[j].p-v[(j+v.count-1)%v.count].p }
                var fronts = v.indices.filter { abs(simd_dot(simd_normalize(tangent($0)),block.direction))>0.999999 }
                if fronts.isEmpty, let longest = v.indices.max(by:{
                    simd_length_squared(tangent($0))<simd_length_squared(tangent($1))
                }) { fronts = [longest] }
                for j in fronts where ids.contains(v[j].incoming) {
                    let id = v[j].incoming, axis = survey.roads[id].axis
                    let x = simd_dot(v[(j+v.count-1)%v.count].p,axis), y = simd_dot(v[j].p,axis)
                    protected[id,default:[]].append((min(x,y),max(x,y)))
                }
            }
            for (i,t) in triangles {
                let p = t.corner, q = t.tee
                let id = lines[t.redundant].road, axis = survey.roads[id].axis
                let x = simd_dot(q,axis), y = simd_dot(t.outer,axis)
                guard let local = incident(q).first(where:{ $0.index==t.local }) else { continue }
                let nodes = [p,q,t.outer,t.feeder,local.point]
                guard nodes.allSatisfy(interior), revised.isDisjoint(with:nodes),
                      !walkEnds.contains(p), !reserve.contains(p),
                      !(protected[id] ?? []).contains(where:{ min(max(x,y),$0.1)>max(min(x,y),$0.0)+1 }),
                      fits(q,t.feeder,skipping:i,t.incoming,t.redundant) else { continue }
                let old = lines[t.incoming]
                lines[t.incoming] = Segment(a:ApproachIndex.node(old.a)==p ? q:old.a,
                                            b:ApproachIndex.node(old.b)==p ? q:old.b,
                                            road:old.road,component:old.component,footpath:false)
                removed.formUnion([i,t.redundant])
                moved.formUnion(nodes)
                revised.formUnion(nodes)
                record(t.incoming)
            }
        }
        // Re-check the assembled junctions. A pair of short, opposing
        // forked accesses must move together or stay on its original land.
        for i in graph.segments.indices where !removed.contains(i) {
            let e = lines[i], span = simd_distance_squared(e.a,e.b)
            guard !e.footpath, survey.roads[e.road].width>=9.5, span>12*12, span<39*39,
                  let crossing = ApproachIndex.crossing(ApproachIndex.node(e.a),ApproachIndex.node(e.b),
                                                        via:i,arms:incident),
                  walkEnds.isDisjoint(with:crossing.moves.keys), !reserve.contains(e.a), !reserve.contains(e.b)
            else { continue }
            let replacing = Set(crossing.slots+[i])
            var edits = [Segment](), slots = [Int]()
            var valid = true
            edit: for j in crossing.slots {
                let old = lines[j]
                let path = crossing.approach(old.a,old.b)
                for (k,(a,b)) in zip(path,path.dropFirst()).enumerated() {
                    guard fits(a,b,replacing:replacing), !edits.contains(where:{
                        StreetNetworkMap.conflicts(a,b,with:.init($0.a,$0.b,.metro),clearance:14)
                    }) else { valid = false; break edit }
                    slots.append(k==0 ? j:-1)
                    edits.append(.init(a:a,b:b,road:old.road,component:old.component,footpath:false))
                }
            }
            guard valid else { continue }
            removed.insert(i)
            for (slot,edit) in zip(slots,edits) {
                if slot<0 {
                    lines.append(edit)
                    record(lines.count-1)
                } else {
                    lines[slot] = edit
                    record(slot)
                }
            }
            moved.formUnion(crossing.fixed)
            moved.formUnion(crossing.moves.keys)
        }
        // Fold a short collector return back to its last tee only when
        // every piece fits the final streets, terrain and rail clearances.
        for i in graph.segments.indices where !removed.contains(i) {
            let e = lines[i]
            guard !e.footpath, survey.roads[e.road].width>=9.5,
                  (144...1024).contains(simd_distance_squared(e.a,e.b)) else { continue }
            let a = ApproachIndex.node(e.a), b = ApproachIndex.node(e.b)
            for (tee,end) in [(a,b),(b,a)] {
                guard let fold = ApproachIndex.fold(tee,end,via:i,arms:incident) else { continue }
                let corner = fold.cross.point, lane = lines[fold.local.index]
                let affected = [tee,end,corner,fold.local.point]
                guard moved.isDisjoint(with:affected), walkEnds.isDisjoint(with:[end,corner]),
                      !reserve.contains(end), !reserve.contains(corner),
                      zip(fold.path,fold.path.dropFirst()).allSatisfy({
                          fits($0,$1,skipping:i,fold.cross.index,fold.local.index)
                      }) else { continue }
                // Release the original lot fronts, including the one
                // that now curves away from its surveyed alignment.
                for id in [e.road,lines[fold.cross.index].road,lane.road] { changedFrontage(id) }
                removed.formUnion([i,fold.cross.index])
                for (k,pair) in zip(fold.path,fold.path.dropFirst()).enumerated() {
                    let part = Segment(a:pair.0,b:pair.1,road:lane.road,component:lane.component,footpath:false)
                    if k==0 { lines[fold.local.index] = part; record(fold.local.index) }
                    else { lines.append(part); record(lines.count-1) }
                }
                moved.formUnion(affected)
                break
            }
        }
        // A free two-arm local corner can be a low-speed bend. Preserve
        // true junctions, drive access, footways and the arterial survey.
        // The arc goes into the routable graph before any bridge planning.
        for (i,e) in graph.segments.enumerated() where !e.footpath && survey.roads[e.road].width<8 {
            for end in [e.a,e.b] {
                let p = ApproachIndex.node(end)
                guard let pair = index.streets[p], pair.count==2, pair[0].index==i,
                      !walkEnds.contains(p), !moved.contains(p), !reserve.contains(p),
                      pair[1].width<8, abs(pair[0].width-pair[1].width)<0.8 else { continue }
                let j = pair[1].index, f = lines[j]
                let a = ApproachIndex.node(lines[i].a)==p ? lines[i].b:lines[i].a
                let b = ApproachIndex.node(f.a)==p ? f.b:f.a
                guard let arc = StreetArc.points(a,end,b,radius:13),
                      let first = arc.first, let last = arc.last, !landing(p),
                      clear(a,first), clear(last,b),
                      zip(arc,arc.dropFirst()).allSatisfy({ fits($0,$1,skipping:i,j) && !reserve.contains($0) })
                      else { continue }
                func shorten(_ k:Int,_ point:Point) {
                    let old = lines[k]
                    lines[k] = Segment(a:ApproachIndex.node(old.a)==p ? point:old.a,
                                       b:ApproachIndex.node(old.b)==p ? point:old.b,
                                       road:old.road,component:old.component,footpath:false)
                }
                shorten(i,first)
                shorten(j,last)
                for (u,v) in zip(arc,arc.dropFirst()) {
                    lines.append(Segment(a:u,b:v,road:e.road,component:e.component,footpath:false))
                    record(lines.count-1)
                }
            }
        }
        return Self(segments:lines.indices.compactMap { removed.contains($0) ? nil:lines[$0] },
                    occupied:graph.occupied,components:graph.components)
    }
}
