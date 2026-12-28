import Foundation
import simd

/// An access street terminates here. Its mouth remains part of the public
/// graph. The turning area itself belongs to the last vertex, not a loop
/// of fictitious through edges.
struct TurningCourt {
    let center, axis: Point
    let radius, streetWidth: Double
    let industrial: Bool
    let grade: Point
    var depth: Double { industrial ? 17 : radius*2 }

    private typealias Segment = CitySurvey.Graph.Segment

    /// Test the perimeter and the centre against the same ground used for
    /// road profiles. Reject a bulb which would need a wall or bridge.
    static func fit(center p:Point, axis:Point, width:Double, industrial:Bool, compact:Bool = false,
                    ground:(Point)->Double, blocked:(Point)->Bool) -> TurningCourt? {
        let r = industrial ? 20.5 : compact ? 10.5 : 10.5+width*0.43
        let x = Point(r,0), z = Point(0,r)
        let grade = Point(ground(p+x)-ground(p-x),ground(p+z)-ground(p-z))/(2*r)
        guard simd_length(grade)<0.052, !blocked(p) else { return nil }
        let h = ground(p)
        for i in 0..<16 {
            let t = Double(i)*Double.pi/8
            let d:Point
            if industrial {
                let side = Point(axis.y,-axis.x)
                let run = min(1,max(-1,cos(t)*1.42)), cross = min(1,max(-1,sin(t)*1.42))
                d = axis*(9.75*run)+side*((r+1.25)*cross)
            } else { d = Point(cos(t),sin(t))*(r+1.25) }
            for q in [p+d,p+d*0.5] {
                if blocked(q) || abs(ground(q)-h-simd_dot(q-p,grade))>0.19 { return nil }
            }
        }
        return TurningCourt(center:p,axis:axis,radius:r,streetWidth:width,industrial:industrial,grade:grade)
    }

    /// Intervals along an old frontage that still touch an actual road.
    /// Reuse existing parcel boundaries. A row on the other side of the
    /// block is independent of a retired rear access.
    struct Frontages {
        struct Street {
            let head:TurningCourt
            let length:Double

            func serves(_ p:Point) -> Bool {
                let d = p-head.center
                let t = -simd_dot(d,head.axis)
                return t>0 && t<length && abs(d.x*head.axis.y-d.y*head.axis.x)<0.15
            }
            /// From the face of a house or loading door to the nearest
            /// outside walk, including a round or hammerhead end.
            func driveway(from door:Point,inward:Point) -> Double? {
                let d = door-head.center
                let t = -simd_dot(d,head.axis)
                guard t>0, t<length-8, abs(simd_dot(inward,head.axis))<0.002 else { return nil }
                var edge = head.streetWidth/2+1.65
                if head.industrial {
                    if t<head.depth/2 { edge = head.radius }
                } else if t<head.radius {
                    edge = max(edge,sqrt(head.radius*head.radius-t*t))
                }
                let gap = simd_dot(d,inward)-edge
                return gap>0.9 && gap<24 ? gap:nil
            }
        }
        private var serving = [Int:[Street]]()
        private var spans = [Int:[(Point,Point)]]()
        init() {}
        init(_ roads:Set<Int>,_ graph:CitySurvey.Graph,heads:[TurningCourt] = []) {
            let ends = Dictionary(uniqueKeysWithValues:heads.map { (ApproachIndex.node($0.center),$0) })
            for e in graph.segments where roads.contains(e.road) && !e.footpath {
                spans[e.road,default:[]].append((e.a,e.b))
                if let head = ends[ApproachIndex.node(e.a)] ?? ends[ApproachIndex.node(e.b)] {
                    serving[e.road,default:[]].append(Street(head:head,length:simd_distance(e.a,e.b)))
                }
            }
            for road in roads where spans[road]==nil { spans[road] = [] }
        }
        // Converting a park lane to a path changes the available curb
        // after the original court survey. Keep every other span and head.
        mutating func refresh(_ roads:Set<Int>,graph:CitySurvey.Graph) {
            for id in roads { spans[id] = [] }
            for e in graph.segments where roads.contains(e.road) && !e.footpath {
                spans[e.road,default:[]].append((e.a,e.b))
            }
        }
        func access(_ road:Int,at p:Point) -> Street? {
            serving[road]?.first { $0.serves(p) }
        }
        func range(_ road:Int,from start:Point,along axis:Point,lo:Double,hi:Double) -> (Double,Double) {
            guard let segments = spans[road] else { return (lo,hi) }
            let intervals = segments.compactMap { a,b -> (Double,Double)? in
                let x = simd_dot(a-start,axis), z = simd_dot(b-start,axis)
                let l = max(lo,min(x,z)), r = min(hi,max(x,z))
                return r>l ? (l,r):nil
            }.sorted { $0.0<$1.0 }
            var best = (0.0,0.0), current = best
            for s in intervals {
                if s.0>current.1+0.02 { current = s }
                else { current.1 = max(current.1,s.1) }
                if current.1-current.0>best.1-best.0 { best = current }
            }
            return best
        }
    }

    struct Plan {
        var heads = [TurningCourt]()
        var removed = Set<Int>()
        var replacements = [Int:CitySurvey.Graph.Segment]()
        var slots = [Int]()
    }

    private struct Face {
        let a,b:Point
        let dense, freight, front:Bool
    }

    /// Survey only after the bridges, public entrances and station drives
    /// have chosen their landings. Preserve these exact connection points.
    static func plan(_ survey:CitySurvey,_ graph:CitySurvey.Graph,_ network:StreetNetworkMap,
                     ground:(Point)->Double, blocked:(Point)->Bool, clear:(Point,Point)->Bool) -> Plan {
        let lines = graph.segments
        let index = ApproachIndex(survey,graph)
        var plan = Plan(slots:[Int](repeating:-1,count:lines.count))
        var fixed = Set<Point>()
        for (i,e) in network.edges.enumerated() {
            if e.kind == .metro {
                // A split is evidence of a real intersection inside the
                // survey segment. Leave the complete street in place.
                if let arm = index.streets[e.a]?.first(where:{ $0.point==e.b }) {
                    plan.slots[arm.index] = i
                }
            } else { fixed.insert(e.a); fixed.insert(e.b) }
        }
        for e in lines where e.footpath {
            fixed.insert(ApproachIndex.node(e.a)); fixed.insert(ApproachIndex.node(e.b))
        }
        var faces = [Int:[Face]]()
        for id in graph.occupied {
            let block = survey.blocks[id], v = block.outline
            for j in v.indices {
                let road = v[j].incoming, spec = survey.roads[road]
                guard spec.width<12 else { continue }
                let front = !block.park && abs(simd_dot(spec.axis,block.direction))>0.999999
                let dense = block.park || (!block.industry && (block.field.density>0.61 || block.field.jobs>0.47))
                faces[road,default:[]].append(Face(a:v[(j+v.count-1)%v.count].p,b:v[j].p,
                                                  dense:dense,freight:block.industry,front:front))
            }
        }
        // Classify only the portion of each surveyed line that fronts
        // this block. The same survey ID can continue for kilometres.
        func frontage(_ i:Int) -> (demand:Bool,industrial:Bool,protected:Bool,occupied:Double) {
            let e = lines[i], length = simd_distance(e.a,e.b), axis = (e.b-e.a)/length
            var occupied = 0.0, freight = false, dense = false
            for f in faces[e.road] ?? [] {
                let x = simd_dot(f.a-e.a,axis), y = simd_dot(f.b-e.a,axis)
                let run = min(length,max(x,y))-max(0,min(x,y))
                if run<1 { continue }
                dense = dense || f.dense
                if f.front {
                    occupied = max(occupied,run)
                    freight = freight || f.freight
                }
            }
            return (occupied>length*0.48,freight,dense,occupied)
        }
        // A bounded alternate route is required before opening a loop.
        // Lock every witness street against later edits in the same pass.
        var locked = Set<Int>(), visited = Set<Int>()
        func bypass(_ a:Point,_ b:Point,omitting chain:Set<Int>,limit:Double) -> [Int]? {
            var stack = [(a,0.0)], cursor = 0
            var via = [Point:(Point,Int)]()
            while cursor<stack.count && cursor<64 {
                let (p,cost) = stack[cursor]
                cursor += 1
                for arm in index.streets[p] ?? [] {
                    let k = arm.index, q = arm.point
                    if q==a || via[q] != nil || chain.contains(k) || plan.removed.contains(k) ||
                       plan.replacements[k] != nil || plan.slots[k]<0 { continue }
                    let d = cost+simd_distance(p,q)
                    if d>limit { continue }
                    via[q] = (p,k)
                    if q==b {
                        var path = [Int](), at = q
                        while let (prev,id) = via[at] { path.append(id); at = prev }
                        return path
                    }
                    stack.append((q,d))
                }
            }
            return nil
        }
        // Coarse bins reject a turning apron which touches another street.
        typealias Cell = SIMD2<Int>
        func cell(_ p:Point) -> Cell { Cell(Int(floor(p.x/128)),Int(floor(p.y/128))) }
        var bins = [Cell:[Int]](), ends = [Cell:[Point]]()
        for (i,e) in lines.enumerated() {
            let a = cell(simd_min(e.a,e.b)), b = cell(simd_max(e.a,e.b))
            for x in a.x...b.x { for y in a.y...b.y { bins[Cell(x,y),default:[]].append(i) } }
        }
        func room(_ p:Point,_ r:Double,ignoring i:Int,drop:Set<Int>) -> Bool {
            let a = cell(p-r-25), b = cell(p+r+25)
            for x in a.x...b.x { for y in a.y...b.y {
                let c = Cell(x,y)
                if (ends[c] ?? []).contains(where:{ simd_distance($0,p)<r+24 }) { return false }
                for k in bins[c] ?? [] where k != i && !drop.contains(k) {
                    let e = lines[k], v = e.b-e.a
                    let q = e.a+v*max(0,min(1,simd_dot(p-e.a,v)/max(0.001,simd_length_squared(v))))
                    if simd_distance(p,q)<r+survey.roads[e.road].width/2+3 { return false }
                }
            } }
            return true
        }
        var remnants:StreetTerminus?
        func hub(_ p:Point) -> Bool { fixed.contains(p) || index.streets[p]?.count != 2 }
        for (i,e) in lines.enumerated() where !e.footpath && !visited.contains(i) {
            let u = ApproachIndex.node(e.a), v = ApproachIndex.node(e.b)
            guard hub(u) || hub(v) else { continue }
            let a = hub(u) && (index.streets[u]?.count ?? 0)>1 ? u:v
            guard hub(a), (index.streets[a]?.count ?? 0)>=2 else { continue }
            var points = [a], chain = [Int](), length = 0.0, k = i
            while true {
                guard let p = points.last, let arm = index.streets[p]?.first(where:{ $0.index==k }) else { break }
                chain.append(k)
                visited.insert(k)
                points.append(arm.point)
                length += simd_distance(p,arm.point)
                if hub(arm.point) || chain.count>32 || length>670 { break }
                guard let other = index.streets[arm.point]?.first(where:{ $0.index != k }) else { break }
                k = other.index
            }
            guard let b = points.last, b != a, hub(b), length>=70, length<=670,
                  chain.allSatisfy({ plan.slots[$0]>=0 && !locked.contains($0) &&
                    !network.reservedApproach($0) && survey.roads[lines[$0].road].width<12 }),
                  points.allSatisfy({ max(abs($0.x),abs($0.y))<CruiseColumn.width/2-240 }) else { continue }
            let terminal = index.streets[b]?.count==1 && !fixed.contains(b)
            let chord = simd_distance(a,b)
            if !terminal && (chain.count<2 || length<chord*1.2) { continue }
            var uses = chain.map(frontage)
            guard !uses.contains(where:{ $0.protected }) else { continue }
            // Never cut a through route on the strength of speculative
            // infill. Only finish an existing single-ended local street.
            if terminal && chain.count==1 && length<330 && !uses[0].demand &&
                survey.roads[e.road].width<8 {
                if remnants==nil { remnants = StreetTerminus(survey,graph) }
                if let row = remnants?.serves(e.road,from:a,to:b) {
                    uses[0] = (true,row.industrial,false,row.metres)
                }
            }
            // Do not strand a third leg on a formerly busy junction by
            // removing the returns of two adjoining blocks in succession.
            func canLoseArm(_ q:Point) -> Bool {
                (index.streets[q] ?? []).filter { !plan.removed.contains($0.index) }.count>=3
            }
            // A short, unoccupied service elbow next to a promoted bridge
            // approach adds a junction without serving a lot. Retire both
            // legs together only if both mouths remain usable and the
            // frontage street itself provides a short alternative route.
            if !terminal && chain.count==2 && length<=225 && uses.allSatisfy({ $0.occupied==0 }) {
                func opensOnFeeder(_ q:Point) -> Bool {
                    (index.streets[q] ?? []).contains { arm in
                        (network.collectorApproaches.contains(arm.index) ||
                         network.arterialApproaches.contains(arm.index)) && simd_distance(q,arm.point)<55
                    }
                }
                if (opensOnFeeder(a) || opensOnFeeder(b)) && canLoseArm(a) && canLoseArm(b),
                   let path = bypass(a,b,omitting:Set(chain),limit:min(length*1.85,350)) {
                    locked.formUnion(path)
                    plan.removed.formUnion(chain)
                }
                continue
            }
            if !terminal && length<chord*1.28 { continue }
            let demand = chain.indices.filter { uses[$0].demand && simd_distance(points[$0],points[$0+1])>32 }
            guard !demand.isEmpty else { continue }
            // Serve the frontages from either end. A long unfronted rear
            // stretch can go, but never cut between doors on a through road.
            let gap:Range<Int>
            var tips = [(Int,Bool)]()
            if terminal {
                guard length<330, let last = demand.last else { continue }
                gap = (last+1)..<chain.count
                tips = [(last,true)]
            } else {
                var best = 0.0, span = 0..<0
                for (left,right) in zip([-1]+demand,demand+[chain.count]) where right>left+1 {
                    let run = simd_distance(points[left+1],points[right])
                    if run>best { best = run; span = (left+1)..<right }
                }
                guard best>=38 else { continue }
                gap = span
                if gap.lowerBound>0 { tips.append((gap.lowerBound-1,true)) }
                if gap.upperBound<chain.count { tips.append((gap.upperBound,false)) }
            }
            if !terminal && ((gap.lowerBound==0 && !canLoseArm(a)) ||
                             (gap.upperBound==chain.count && !canLoseArm(b))) { continue }
            let drop = Set(gap.map { chain[$0] })
            var changes = [(Int,Segment,TurningCourt)]()
            for (j,forward) in tips {
                let id = chain[j], s = lines[id], width = survey.roads[s.road].width
                let start = points[forward ? j:j+1], end = points[forward ? j+1:j]
                let industrial = uses[j].industrial
                let stem = simd_distance(start,end), axis = (end-start)/stem
                let access = forward ? 0...j:j...(chain.count-1)
                let metres = access.reduce(0.0) { $0+simd_distance(points[$1],points[$1+1]) }
                // A distributor's last short block can become a local spur
                // when only its side lots remain. Never narrow a feeder.
                let local = width<8 || (tips.count==2 && metres<120 && access.count==1 &&
                                       tips.contains { survey.roads[lines[chain[$0.0]].road].width<8 })
                guard local && stem > (industrial ? 92:62) && metres < 335 else { break }
                let pavement = min(width,industrial ? 8:7.5)
                func head(_ center:Point,compact:Bool = false) -> TurningCourt? {
                    guard let c = fit(center:center,axis:axis,width:pavement,industrial:industrial,
                                      compact:compact,ground:ground,blocked:blocked),
                          room(center,c.radius,ignoring:id,drop:drop),
                          (center==end || clear(start,center)),
                          !changes.contains(where:{ simd_distance($0.2.center,center)<$0.2.radius+c.radius+12 })
                    else { return nil }
                    return c
                }
                // Preserve an existing terminus. For two facing rows, keep
                // the deeper row to its last address and stagger the heads.
                var choice:TurningCourt?
                let deepRow = tips.count==2 && tips.allSatisfy {
                    $0.0==j || stem>simd_distance(points[$0.0],points[$0.0+1])+18
                }
                if gap.isEmpty || deepRow {
                    choice = head(end)
                    if choice==nil && !industrial { choice = head(end,compact:true) }
                }
                if choice==nil {
                    // Let shallow lots finish closer to the old block edge.
                    let setback = min(stem*0.28,industrial ? 31:15+min(stem,260)*0.043)
                    choice = head(end-axis*setback)
                }
                guard let court = choice else { break }
                let p = court.center
                let swap = ApproachIndex.node(s.a)==end
                let edge = Segment(a:swap ? p:s.a,b:swap ? s.b:p,road:s.road,component:s.component,footpath:false)
                changes.append((id,edge,court))
            }
            guard changes.count==tips.count, !changes.isEmpty else { continue }
            if !terminal {
                // At a pointed return, compare the route along the other
                // sides of the block. The old linear allowance can miss a
                // nearby path around a triangular block by one short street.
                let pointed = chain.count==2 && tips.count==1 && length>chord*2 &&
                    simd_dot(simd_normalize(a-points[1]),simd_normalize(b-points[1]))>0.72
                let allowance = pointed ? max(95,0.65*length):95
                guard let path = bypass(a,b,omitting:Set(chain),limit:min(length+allowance,510)) else { continue }
                locked.formUnion(path)
            }
            for (id,edge,court) in changes {
                plan.replacements[id] = edge
                plan.heads.append(court)
                ends[cell(court.center),default:[]].append(court.center)
            }
            plan.removed.formUnion(drop)
        }
        // Opening a pointed loop can leave the old distributor wrapped
        // around the back of the next housing row. Revisit only the now
        // redundant tip. The two removed sides must have no frontage,
        // no other exits, and a surviving street across the open end.
        func live(_ p:Point) -> [ApproachIndex.Arm] {
            (index.streets[p] ?? []).filter { !plan.removed.contains($0.index) }
        }
        func editable(_ i:Int) -> Bool {
            plan.slots[i]>=0 && plan.replacements[i]==nil && !network.reservedApproach(i) &&
                !plan.removed.contains(i) && !frontage(i).protected
        }
        for i in plan.removed.sorted() {
            let e = lines[i]
            guard survey.roads[e.road].width>=9.5 else { continue }
            for p in [ApproachIndex.node(e.a),ApproachIndex.node(e.b)] where !fixed.contains(p) {
                let tip = live(p)
                guard tip.count==2, let trunk = tip.first(where:{ lines[$0.index].road==e.road }),
                      let side = tip.first(where:{ $0.index != trunk.index }),
                      side.width<8, !fixed.contains(side.point), live(side.point).count==2,
                      let row = live(side.point).first(where:{ $0.index != side.index }),
                      row.width<8, !locked.contains(row.index), !locked.contains(side.index),
                      [trunk,side,row].allSatisfy({ editable($0.index) &&
                          max(abs($0.point.x),abs($0.point.y))<CruiseColumn.width/2-240 }),
                      frontage(trunk.index).occupied==0, frontage(side.index).occupied==0,
                      frontage(row.index).demand, !frontage(row.index).industrial,
                      simd_distance(trunk.point,row.point)<25,
                      let cross = live(trunk.point).first(where:{ $0.point==row.point }),
                      plan.slots[cross.index]>=0, plan.replacements[cross.index]==nil,
                      live(trunk.point).count>=3, live(row.point).count>=3 else { continue }
                let end = side.point, span = end-row.point, length = simd_length(span)
                let drop = Set([trunk.index,side.index])
                guard (70...190).contains(length) else { continue }
                // Try up to one lot inland when a bank or slope clips
                // the turning area. The most distant safe site wins.
                let axis = span/length
                var choice:TurningCourt?
                for back in stride(from:0.0,through:min(24,length-60),by:4) {
                    let q = end-axis*back
                    if let head = fit(center:q,axis:axis,width:row.width,industrial:false,
                                      compact:true,ground:ground,blocked:blocked),
                       room(q,head.radius,ignoring:row.index,drop:drop),
                       (back==0 || clear(row.point,q)) { choice = head; break }
                }
                guard let court = choice else { continue }
                let old = lines[row.index], swap = ApproachIndex.node(old.a)==end
                plan.heads.append(court)
                plan.replacements[row.index] = Segment(a:swap ? court.center:old.a,b:swap ? old.b:court.center,
                                                        road:old.road,component:old.component,footpath:false)
                ends[cell(court.center),default:[]].append(court.center)
                plan.removed.formUnion(drop)
                locked.insert(cross.index)
            }
        }

        // Two surveys may stop just short of one another on the same
        // street. When a connector already serves the far side of a
        // small triangular detour, continue the street to its landing.
        // This restores one four-way crossing and a simple bend instead
        // of two adjacent right turns. Never move a connector endpoint.
        var links = [Point:[Point]]()
        var protectedEnds = Set<Point>()
        for (i,e) in network.edges.enumerated() where e.kind != .metro {
            guard e.kind == .connector, (network.connectorWidths[i] ?? 10)<8 else {
                protectedEnds.insert(e.a)
                protectedEnds.insert(e.b)
                continue
            }
            links[e.a,default:[]].append(e.b)
            links[e.b,default:[]].append(e.a)
        }
        func reaches(_ a:Point,_ b:Point) -> Bool {
            var p = a, last = a, run = 0.0
            for _ in 0..<10 {
                guard let next = links[p]?.first(where:{ $0 != last }) else { return false }
                run += simd_distance(p,next)
                if run>125 { return false }
                if next==b { return true }
                guard links[next]?.count==2 else { return false }
                last = p
                p = next
            }
            return false
        }
        // A short return can be the only approach to a small housing
        // row. Every affected face must retain a usable length of curb
        // along the same survey line before the corner can be removed.
        func keepsFrontage(_ id:Int,_ next:Int) -> Bool {
            let e = lines[id], other = lines[next]
            let axis = simd_normalize(e.b-e.a)
            func overlap(_ face:Face,_ line:Segment) -> Double {
                let x = simd_dot(face.a-e.a,axis), y = simd_dot(face.b-e.a,axis)
                let u = simd_dot(line.a-e.a,axis), v = simd_dot(line.b-e.a,axis)
                return min(max(x,y),max(u,v))-max(min(x,y),min(u,v))
            }
            return (faces[e.road] ?? []).allSatisfy {
                !$0.front || overlap($0,e)<1 || overlap($0,other)>=60
            }
        }
        var altered = Set<Point>()
        for landing in links.keys.sorted(by:{ $0.x==$1.x ? $0.y<$1.y : $0.x<$1.x }) {
            guard let link = links[landing], link.count==1, !protectedEnds.contains(landing),
                  live(landing).count==2,
                  index.streets[landing]?.count==2,
                  max(abs(landing.x),abs(landing.y))<CruiseColumn.width/2-280 else { continue }
            for lead in live(landing) where lead.width<8 && editable(lead.index) {
                let road = lines[lead.index].road
                let axis = simd_normalize(landing-lead.point)
                // The missing strip can straddle a bin edge.
                let lo = cell(landing-18), hi = cell(landing+18)
                var nearby = Set<Int>()
                for x in lo.x...hi.x { for y in lo.y...hi.y {
                    for i in bins[Cell(x,y)] ?? [] where i != lead.index && lines[i].road==road { nearby.insert(i) }
                } }
                for i in nearby.sorted() where editable(i) {
                    let e = lines[i], a = ApproachIndex.node(e.a), b = ApproachIndex.node(e.b)
                    let corner = simd_distance_squared(a,landing)<simd_distance_squared(b,landing) ? a:b
                    let far = corner==a ? b:a
                    let gap = simd_distance(corner,landing)
                    guard (5...18).contains(gap), !fixed.contains(corner),
                          !altered.contains(landing), !altered.contains(corner), !altered.contains(far),
                          simd_dot(simd_normalize(link[0]-landing),axis)<0.7,
                          simd_dot((corner-landing)/gap,axis)>0.998,
                          simd_dot(simd_normalize(far-corner),axis)>0.998,
                          live(corner).count==2,
                          let tail = live(corner).first(where:{ $0.index != i }),
                          !locked.contains(tail.index), !locked.contains(i),
                          tail.width<8, editable(tail.index), !frontage(tail.index).industrial,
                          simd_distance(corner,tail.point)<62, live(tail.point).count==3,
                          let retained = live(tail.point).first(where:{ $0.index != tail.index &&
                              lines[$0.index].road==lines[tail.index].road && simd_distance(tail.point,$0.point)>80 }),
                          plan.slots[retained.index]>=0, plan.replacements[retained.index]==nil,
                          keepsFrontage(tail.index,retained.index),
                          let bypass = live(tail.point).first(where:{ reaches(landing,$0.point) }),
                          plan.slots[bypass.index]>=0, plan.replacements[bypass.index]==nil,
                          live(landing).allSatisfy({ simd_dot(axis,simd_normalize($0.point-landing))<0.75 }),
                          !altered.contains(tail.point), !altered.contains(bypass.point),
                          clear(corner,landing), clear(far,landing) else { continue }
                    var obstructed = false
                    for x in lo.x...hi.x { for y in lo.y...hi.y {
                        for j in bins[Cell(x,y)] ?? [] where j != i && j != tail.index && !plan.removed.contains(j) {
                            let nearby = plan.replacements[j] ?? lines[j]
                            if StreetNetworkMap.conflicts(landing,corner,with:.init(nearby.a,nearby.b,.metro),
                                                          clearance:10) { obstructed = true }
                        }
                    } }
                    guard !obstructed, !network.edges.contains(where: {
                        $0.kind != .metro && StreetNetworkMap.conflicts(landing,corner,with:$0,clearance:10)
                    }) else { continue }
                    altered.formUnion([landing,corner,far,tail.point,bypass.point])
                    plan.removed.insert(tail.index)
                    plan.replacements[i] = Segment(a:a==corner ? landing:e.a,b:b==corner ? landing:e.b,
                                                  road:road,component:e.component,footpath:false)
                    locked.formUnion([lead.index,bypass.index,retained.index])
                }
            }
        }
        return plan
    }
}
