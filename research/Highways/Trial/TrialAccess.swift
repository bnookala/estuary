import Foundation
import simd

/// A potential distributor must continue through the junction in both
/// directions. A road ID alone says nothing about gaps in its built length.
private struct Distributor {
    let road:Int
    let a,b:Point
    let width:Double
    let nodes:[Double]
    var axis:Point { simd_normalize(b-a) }
    var length:Double { simd_distance(a,b) }
    func at(_ s:Double) -> Point { a+axis*s }

    /// Survey each distributor at the actual mainline crossing. An industrial
    /// district can move to either bank of a river as the route changes.
    /// Intersect the curved path itself, not a ray through the demand peak.
    func crossing(_ line:TrialLine, _ start:Int, _ end:Int) -> (Int,Double)? {
        let u=axis, v=Point(-u.y,u.x)
        var signed=simd_dot(line.points[start]-a,v)
        for i in (start+1)...end {
            let next=simd_dot(line.points[i]-a,v)
            if next*signed<=0 && abs(next-signed)>0.01 {
                let x=signed/(signed-next)
                let point=line.points[i-1]+(line.points[i]-line.points[i-1])*x
                let distance=simd_dot(point-a,u)
                let k=x<0.5 ? i-1:i
                if min(distance,length-distance)>98 && abs(simd_dot(line.direction(k),v))>=0.57 {
                    return (k,distance)
                }
            }
            signed=next
        }
        return nil
    }

    static func survey(_ graph:CitySurvey.Graph,_ survey:CitySurvey,_ grid:GridLease,
                       _ demands:[Point]) -> [Self] {

        var ids=Set<Int>()
        for e in graph.segments where !e.footpath {
            let near=(e.a+e.b)*0.5
            if demands.contains(where:{simd_distance_squared(near,$0)<1450*1450}) {ids.insert(e.road)}
        }
        var groups=[Int:[CitySurvey.Graph.Segment]]()
        for e in graph.segments where !e.footpath && ids.contains(e.road) {
            groups[e.road,default:[]].append(e)
        }
        var streets=[Distributor]()
        for id in groups.keys.sorted() {
            let source=survey.roads[id], axis=source.axis
            let pairs=groups[id]!.map { e in simd_dot(e.b-e.a,axis)>0 ? (e.a,e.b):(e.b,e.a) }
                .sorted{simd_dot($0.0,axis)<simd_dot($1.0,axis)}
            var row=[Point]()
            func save() {
                guard row.count>=3,let start=row.first,let end=row.last,
                      simd_distance(start,end)>265, grid.degree(start)>1,
                      grid.degree(end)>1 else {return}
                let u=simd_normalize(end-start),v=Point(-u.y,u.x)
                guard row.allSatisfy({abs(simd_dot($0-start,v))<1.5}) else {return}
                streets.append(Distributor(road:id,a:start,b:end,width:source.width,
                    nodes:row.map{simd_dot($0-start,u)}))
            }
            for (a,b) in pairs {
                if let last=row.last, simd_distance(last,a)>0.18 {save();row=[]}
                if row.isEmpty {row.append(a)}
                row.append(b)
            }
            save()
        }
        return streets
    }
}

extension TrialPlan {
    /// Fit the existing boulevard to the actual crossing angle. Each ramp
    /// needs a dry landing clear of other intersections and a climbing lane
    /// tall enough before it can pass over a public street.
    mutating func join(_ map:Landscape,_ roads:[RoadEdge],_ survey:CitySurvey,
                       _ graph:inout CitySurvey.Graph,_ rail:MetroRail) {
        guard !lines.isEmpty else {return}
        cut?.realign(&graph,survey,map,rail)
        var grid=GridLease(graph,survey,roads)
        let demands=requests.map{$0.point}+districtEnds
        let candidates=Distributor.survey(graph,survey,grid,demands)
        let streets=candidates.filter{$0.length>330}
        let local=grid.protected
        for index in lines.indices where lines[index].kind=="main" {
            for first in [true,false] {
                let line=lines[index]
                let tip=first ? line.points.first!:line.points.last!
                guard districtEnds.contains(where:{simd_distance_squared($0,tip)<0.01}) else {continue}
                let dir=first ? -line.direction(0):line.direction(line.points.count-1)
                let prior=terminalCount
                extend(index,first,tip,dir,streets,local,rail,map,&grid)
                guard prior==terminalCount else {continue}
                // If a tangent extension misses all usable block faces, return
                // to the viaduct before its descent and try the flanking
                // avenues on either side of the district demand centre.
                let end=first ? 0:line.points.count-1
                let lift=max(0,line.heights[end]-map.ground(tip))
                // First try recasting the original descent. If the wedge is
                // too narrow for the turn, include one more deck span of
                // approach on each side of the change in level.
                let descent=max(Self.approachTaper,lift/0.052)
                var clearance=PavementSetbacks()
                for i in lines.indices where i != index {
                    let other=lines[i]
                    for (a,b) in zip(other.points,other.points.dropFirst()) {
                        clearance.street(a,b,halfWidth:other.kind=="main" ? 39:26)
                    }
                }
                for run in [descent,descent+Self.approachTaper] where run<1200 {
                    let anchor=line.advance(end,first ? run:-run)
                    let root=line.points[anchor]
                    // No existing merge or prior connection may lose its host
                    // carriageway when the terminal end swings away.
                    let affected=min(end,anchor)...max(end,anchor)
                    if line.points[affected].contains(where:{clearance.contains($0)}) {continue}
                    if let cut,simd_distance(root,cut.p)<1240 {continue}
                    let intercept=first ? -line.direction(anchor):line.direction(anchor)
                    let keep=first ? anchor..<line.points.count:0..<(anchor+1)
                    let shorter=TrialLine(points:Array(line.points[keep]),heights:Array(line.heights[keep]),
                        kind:line.kind,lanes:line.lanes,seed:line.seed)
                    guard shorter.length>2400, shorter.points.count>120 else {continue}
                    extend(index,first,root,intercept,candidates,grid.protected,rail,map,&grid,
                        revision:shorter,clearance:clearance)
                    if prior != terminalCount {
                        let built=lines[index]
                        let end=first ? 0:built.points.count-1
                        let at=built.points[end],heading=built.direction(end)*(first ? -1.0:1)
                        proposals.append(View(name:"approach",point:at+(map.cruise?.origin ?? .zero),
                            datum:map.ground(at),angle:atan2(heading.y,heading.x)))
                        break
                    }
                }
            }
        }
        var locations=proposals.filter{$0.name=="stack"}.map{$0.point-(map.cruise?.origin ?? .zero)}
        for request in requests {
            let line=lines[request.line]
            guard let i=line.points.indices.min(by:{
                simd_distance_squared(line.points[$0],request.point)<simd_distance_squared(line.points[$1],request.point)
            }) else {continue}
            let p=line.points[i]
            let lo=max(65,line.advance(i,-1250)), hi=min(line.points.count-66,line.advance(i,1250))
            guard lo<hi else {continue}
            let river=stride(from:lo,through:hi,by:4).contains{map.isWet(line.points[$0])}
            var ranked=[(Double,Distributor,Double,Int)]()
            for s in (river ? candidates:streets) {
                if grid.removed.contains(where:{grid.segments[$0].road==s.road}) {continue}
                guard let (k,d)=s.crossing(line,lo,hi) else {continue}
                let q=s.at(d)
                if locations.contains(where:{simd_distance($0,q)<2150}) {continue}
                if let cut,simd_distance(cut.p,q)<1150 {continue}
                let skew=simd_dot(line.direction(k),s.axis)
                let score=simd_distance(p,q)*0.73+skew*skew*205+max(0,11-s.width)*21
                ranked.append((score,s,d,k))
            }
            struct Landing {
                let score:Double, street:Distributor, junction:Point
                let paths:[TrialLine], omit:Set<Int>
                let k:Int, direction:Double
            }
            var best:Landing?
            var halves=[Landing]()
            for (cost,s,along,k) in ranked.sorted(by:{$0.0<$1.0}).prefix(24) {
                if let best,best.paths.count==4 && cost>=best.score {break}
                let junction=s.at(along), u=line.direction(k)
                if map.isWet(junction) || rail.near(junction) || port?.reserves(junction)==true {continue}
                // Record each approach independently. A street may only have
                // space for a ramp to the east on one side of a river and a
                // return from the east on the other carriageway.
                struct Slip {
                    let cost:Double, ramp:TrialLine, approach:Double
                }
                var arms=[[Slip](),[Slip]()]
                var complete=[Slip]()
                for (index,side) in [-1.0,1].enumerated() {
                    let direction=simd_dot(s.axis,Point(-u.y,u.x))>0 ? side:-side
                    let ideal=38+32*(1-request.density)
                    // On a riverbank a short cross street may be the only
                    // road connecting to a parallel through boulevard. Keep
                    // enough distance for a queue before its final turn.
                    let storage=river ? 65.0:106.0
                    let maxSpread=min(122,(direction>0 ? s.length-along:along)-storage)
                    if maxSpread<34 {continue}
                    let taps=stride(from:34.0,through:maxSpread,by:7).sorted{abs(ideal-$0)<abs(ideal-$1)}
                    for reach in taps {
                        let at=along+reach*direction
                        if s.nodes.contains(where:{abs($0-at)<18}) {continue}
                        let terminal=s.at(at)
                        var pair=[Slip]()
                        for approach in [-1.0,1] {
                            let usual=ramp(line,k,terminal,side,approach,s,local,rail,map)
                            let longer=usual==nil && river && !arms[index].contains(where:{$0.approach==approach})
                            if let path=usual ?? (longer ? ramp(line,k,terminal,side,approach,s,local,rail,map,extra:88):nil) {
                                let slip=Slip(cost:abs(ideal-reach),ramp:path,approach:approach)
                                pair.append(slip)
                                if !arms[index].contains(where:{$0.approach==approach}) {arms[index].append(slip)}
                            }
                        }
                        if pair.count==2 {complete += pair;break}
                    }
                }
                var choices=[(Double,[Slip])]()
                if complete.count==4 {choices.append((0,complete))}
                for approach in [-1.0,1] {
                    let both=arms.compactMap{$0.first(where:{$0.approach==approach})}
                    if both.count==2 {choices.append((approach,both))}
                }
                for (direction,slips) in choices {
                    let paths=slips.map{$0.ramp}
                    guard let omit=grid.changes(paths,map,promoted,s.road) else {continue}
                    let penalty=slips.reduce(0.0){$0+$1.cost}*2/Double(paths.count)
                    let score=cost+penalty+Double(4-paths.count)*360+Double(omit.count-grid.removed.count)*55
                    let option=Landing(score:score,street:s,junction:junction,paths:paths,omit:omit,k:k,direction:direction)
                    if direction != 0 {halves.append(option)}
                    if score < best?.score ?? .infinity {best=option}
                }
            }
            if let best {
                var approaches=[best]
                var omitted=best.omit
                if best.direction != 0 {
                    // A pair of outward-facing half diamonds can straddle a
                    // river. Neither ramp touches the water or merges in the
                    // space needed for the opposite ramp to diverge.
                    for other in halves.sorted(by:{$0.score<$1.score}) where other.direction == -best.direction {
                        let span=simd_distance(best.junction,other.junction)
                        let between=min(best.k,other.k)...max(best.k,other.k)
                        guard Double(other.k-best.k)*other.direction>0,
                              span>260 && span<1400, best.street.road != other.street.road,
                              between.contains(where:{map.isWet(line.points[$0])}) else {continue}
                        let omittedTogether=best.omit.union(other.omit)
                        guard !omittedTogether.contains(where:{grid.segments[$0].road==best.street.road ||
                                                               grid.segments[$0].road==other.street.road}),
                              omittedTogether.allSatisfy({grid.alternate(grid.segments[$0],omittedTogether)}) else {continue}
                        approaches.append(other)
                        omitted=omittedTogether
                        break
                    }
                }
                grid.removed=omitted
                for a in approaches {
                    lines+=a.paths
                    locations.append(a.junction)
                    promote(a.street,at:a.junction,reach:340)
                    joining.append(a.junction)
                }
            }
        }
        if !grid.removed.isEmpty || !grid.continuations.isEmpty {
            var kept=[CitySurvey.Graph.Segment]()
            for (id,s) in graph.segments.enumerated() {
                if grid.removed.contains(id) || grid.realigned.contains(id) {
                    released.street(s.a,s.b,halfWidth:6)
                } else if let (node,end,road)=grid.continuations[id] {
                    kept.append(.init(a:s.a,b:node,road:s.road,component:s.component,footpath:false))
                    kept.append(.init(a:node,b:s.b,road:s.road,component:s.component,footpath:false))
                    kept.append(.init(a:node,b:end,road:road,component:s.component,footpath:false))
                } else {kept.append(s)}
            }
            graph = .init(segments:kept,occupied:graph.occupied,components:graph.components)
        }
        // Rebuild from the accepted approaches, releasing any superseded
        // terminal alignment to the frontage and infill passes.
        reserve=Clearing()
        for line in lines {
            let radius=line.kind=="main" ? 15+Double(line.lanes)*3.6:11.0
            for (i,p) in line.points.enumerated() {
                reserve.reserve(p,radius)
                if line.heights[i]-map.ground(p)<7.5 { lowApproaches.reserve(p,radius) }
                if i%3==0 {rampLand.reserve(p,line.kind=="main" ? 57:62)}
            }
        }
    }

    private mutating func promote(_ s:Distributor,at p:Point,reach:Double) {
        promoted.insert(s.road)
        let along=simd_dot(p-s.a,s.axis)
        for d in stride(from:max(0,along-reach),through:min(s.length,along+reach),by:25) {
            approachLand.reserve(s.at(d),86)
        }
    }

    /// Carry the trunk straight through the distributor when an actual
    /// street continues on the far side. Weld the missing block into both
    /// street graphs. A new link is ineligible if it would cross an
    /// intervening street, require a bridge or skirt a protected site.
    private mutating func through(_ s:Distributor,_ goal:Point,_ u:Point,_ width:Double,
                                 _ grid:inout GridLease,_ rail:MetroRail,_ map:Landscape) {
        let v=Point(-u.y,u.x)
        var nearby=[Int](), landing:Int?
        var options=[(cost:Double,node:Point,road:Int)]()
        for (id,e) in grid.segments.enumerated() where !grid.removed.contains(id) {
            if min(simd_distance_squared(e.a,goal),simd_distance_squared(e.b,goal))>650*650 {continue}
            nearby.append(id)
            if e.road==s.road && !e.footpath {
                let span=e.b-e.a
                let t=simd_dot(goal-e.a,span)/max(0.001,simd_length_squared(span))
                if t>0 && t<1 && simd_distance(goal,e.a+span*t)<1.5 {landing=id}
            }
            if e.footpath || e.road==s.road {continue}
            // If an existing avenue reaches this street just off axis,
            // slide only its first junction. Keep the remainder on its
            // original alignment and retain every transverse connection.
            for (a,b) in [(e.a,e.b),(e.b,e.a)] {
                let arms=(grid.turns[ApproachIndex.node(a)] ?? []).filter{!grid.removed.contains($0)}
                guard simd_distance(a,goal)<width*1.52 && arms.count==3 &&
                    arms.filter({grid.segments[$0].road==s.road}).count==2 &&
                    grid.degree(b)>=2 && simd_dot(simd_normalize(b-goal),u)>0.91 &&
                    simd_distance(b,goal)>2*width else {continue}
                options.append((-1,b,e.road))
            }
            for (p,q) in [(e.a,e.b),(e.b,e.a)] {
                let d=p-goal
                let along=simd_dot(d,u), lateral=abs(simd_dot(d,v))
                if along<36 || along>305 || lateral>along*0.35 || grid.degree(p)<2 {continue}
                let alignment=simd_dot(simd_normalize(q-p),u)
                guard alignment>0.81 && grid.degree(q)>1 else {continue}
                options.append((along+2.7*lateral+150*(1-alignment),p,e.road))
            }
        }
        guard let landing,grid.continuations[landing]==nil else {return}
        for candidate in options.sorted(by:{$0.cost<$1.cost}).prefix(12) {
            let q=candidate.node
            let span=q-goal
            let run=simd_length(span)
            let n=max(5,Int(ceil(run/7)))
            var free=true
            var shift:Int?
            for id in nearby where id != landing {
                let e=grid.segments[id]
                if e.road==s.road {continue}
                let axis=e.b-e.a
                if min(simd_distance_squared(e.a,q),simd_distance_squared(e.b,q))<0.01 {
                    let other=simd_distance_squared(e.a,q)<0.01 ? e.b:e.a
                    if simd_dot(simd_normalize(q-other),span)>run*0.72 {
                        if candidate.cost<0 && e.road==candidate.road && simd_distance(other,goal)<width*1.52 && shift==nil {
                            shift=id
                            continue
                        }
                        free=false;break
                    }
                    continue
                }
                let limit=width/2+grid.widths[id]/2+3
                for j in 0...n {
                    let p=goal+span*(Double(j)/Double(n))
                    let t=max(0,min(1,simd_dot(p-e.a,axis)/max(0.01,simd_length_squared(axis))))
                    if simd_distance_squared(e.a+axis*t,p)<limit*limit {free=false;break}
                }
                if !free {break}
            }
            if !free {continue}
            var h=map.ground(goal)
            for j in 1...n {
                let p=goal+span*(Double(j)/Double(n))
                let z=map.ground(p)
                if z<1 || map.isWet(p) || abs(z-h)>run*0.061/Double(n) ||
                   map.airport?.reserves(p,margin:50)==true || port?.reserves(p)==true ||
                   rail.near(p) || railDeck[Self.cell(p)] != nil || streetDeck[Self.cell(p)] != nil ||
                   map.activeSites.contains(where:{
                       let d=simd_abs(p-$0.center)
                       return d.x<$0.w+18 && d.y<$0.d+18
                   }) {free=false;break}
                h=z
            }
            guard free, candidate.cost>=0 || shift != nil else {continue}
            if let shift {grid.realigned.insert(shift)}
            let room=width/2+3
            grid.continuations[landing]=(goal,q,candidate.road)
            grid.protected.street(goal,q,halfWidth:room)
            promoted.insert(candidate.road)
            boulevardWidths[candidate.road]=max(width,boulevardWidths[candidate.road] ?? 0)
            return
        }
    }

    /// Follow the actual receiving street beyond the last block, including
    /// changes of street ID. At a fork, prefer a continuous through movement
    /// to a wider arm that goes nowhere. Give the street the capacity of its
    /// incoming highway. Only the last intersections can step down a class.
    private mutating func boulevard(_ s:Distributor,_ at:Double,_ trunk:TrialLine,_ first:Bool,
                                    _ grid:inout GridLease,_ rail:MetroRail,_ map:Landscape) {
        let goal=s.at(at)
        let width=trunk.lanes>=3 ? 22.4:17.2
        boulevardWidths[s.road]=max(width,boulevardWidths[s.road] ?? 0)
        promote(s,at:goal,reach:s.length)
        for side in [-1.0,1] {
            var length=side<0 ? at:s.length-at
            var p=side<0 ? s.a:s.b, u=s.axis*side
            var seen:Set<Point>=[]
            while length<1550 && seen.insert(ApproachIndex.node(p)).inserted {
                var best:(score:Double,id:Int,end:Point)?
                for i in grid.turns[ApproachIndex.node(p)] ?? [] where !grid.removed.contains(i) {
                    let e=grid.segments[i]
                    let q=simd_distance_squared(e.a,p)<0.1 ? e.b:e.a
                    let delta=q-p
                    guard simd_length_squared(delta)>4, grid.degree(q)>1,
                        !seen.contains(ApproachIndex.node(q)) else { continue }
                    let t=simd_normalize(delta)
                    let forward=simd_dot(t,u), across=simd_dot(t,s.axis)*side
                    if forward<0.44 || across<0.23 {continue}
                    let score=forward*42+across*15+min(14,grid.widths[i])
                    if score > best?.score ?? -.infinity {best=(score,i,q)}
                }
                guard let next=best else {break}
                let e=grid.segments[next.id],q=next.end
                promoted.insert(e.road)
                let w=length<770 ? width:15.2
                boulevardWidths[e.road]=max(w,boulevardWidths[e.road] ?? 0)
                let run=simd_distance(p,q)
                u=(q-p)/run
                for d in stride(from:0.0,to:run,by:30) { approachLand.reserve(p+u*d,62) }
                length+=run
                p=q
            }
        }
        // Use the outside lane for a direct channelised turn on each side.
        // A channel must reach the through lanes before the next intersection.
        // The remaining lanes stay on the main approach for the opposite turn.
        let end=first ? 0:trunk.points.count-1
        let u=trunk.direction(end)*(first ? -1.0:1)
        through(s,goal,u,width,&grid,rail,map)
        let v=Point(-u.y,u.x)
        let tangent=s.axis*(simd_dot(v,s.axis)>0 ? 1.0:-1)
        guard abs(simd_dot(u,tangent))<0.4 else {return}
        for side in [-1.0,1] {
            let sign=simd_dot(tangent,s.axis)*side
            // Straight survey vertices, including the former corner of a
            // retired face, do not consume a whole junction setback.
            var free=sign>0 ? s.length-at:at
            for distance in s.nodes {
                let reach=(distance-at)*sign
                if reach<=0 || reach>=free {continue}
                let streets=grid.turns[ApproachIndex.node(s.at(distance))] ?? []
                if streets.contains(where:{!grid.removed.contains($0) && !grid.realigned.contains($0) && grid.segments[$0].road != s.road}) {
                    free=reach
                }
            }
            let gap=Double(trunk.lanes)*3.6+1.7
            let available=min(93,free-16)
            guard available>gap+18 else {continue}
            let branch=tangent*side
            for reach in stride(from:available,through:gap+18,by:-8) {
                let i=trunk.advance(end,(first ? 1.0:-1)*(reach*1.34+13))
                if i==end {continue}
                let heading=trunk.direction(i)*(first ? -1.0:1)
                if simd_dot(heading,u)<0.93 {continue}
                let a=trunk.points[i]+Point(-heading.y,heading.x)*((gap-1.8)*side)
                let b=goal+branch*reach-u*(width/2-0.8)
                let exit=simd_normalize(branch+u*0.82)
                let span=simd_distance(a,b)
                let count=max(13,Int(ceil(span/4)))
                var path=bezier(a,a+heading*(span*0.44),b-exit*(span*0.36),b,count)
                let h=trunk.heights[i]+0.045, y=map.ground(b)+0.32
                var levels=[h], length=[0.0]
                for j in 1...count { length.append(length[j-1]+simd_distance(path[j],path[j-1])) }
                for j in 1...count {
                    let p=path[j]
                    let z=blend(h,y,length[j]/length[count])
                    if map.isWet(p) || rail.near(p) || port?.reserves(p)==true ||
                        map.airport?.reserves(p,margin:40)==true || railDeck[Self.cell(p)] != nil ||
                        z<map.ground(p)+0.18 || abs(z-levels[j-1])>(length[j]-length[j-1])*0.068 {break}
                    if length[count]-length[j]>9 && z-map.ground(p)<6.9 && grid.protected.contains(p) {break}
                    levels.append(z)
                }
                guard levels.count==path.count else {continue}
                // Left-hand travel. The arm on the right of the outbound
                // approach is used by vehicles accelerating toward the highway.
                if side>0 {path.reverse();levels.reverse()}
                let arc=TrialLine(points:path,heights:levels,kind:"ramp",lanes:1,seed:planKey(a,map.seed))
                guard let omit=grid.changes([arc],map,promoted,s.road) else {continue}
                grid.removed=omit
                lines.append(arc)
                break
            }
        }
    }

    private func ramp(_ line:TrialLine,_ k:Int,_ landing:Point,_ side:Double,_ approach:Double,
                      _ street:Distributor,_ local:PavementSetbacks,_ rail:MetroRail,_ map:Landscape, extra:Double=0) -> TrialLine? {
        let u=line.direction(k)
        let skew=simd_dot(landing-line.points[k],u)
        let spread=abs(simd_dot(landing-line.points[k],Point(-u.y,u.x)))
        let run=225+spread*1.25+extra
        let end=line.advance(k,approach*run+skew)
        let t=line.direction(end)
        let x=line.points[end]+Point(-t.y,t.x)*(side*(Double(line.lanes)*3.6-0.1))
        let v=Point(-street.axis.y,street.axis.x)
        let normal=v*(simd_dot(u,v)>0 ? approach:-approach)
        let q=landing+normal*6.7
        let startHeight=line.heights[end]+0.04
        let stopHeight=map.ground(q)+0.36
        let initialGround=map.ground(x)
        if startHeight-stopHeight>run*0.060 || startHeight<stopHeight+2 {return nil}
        var path=bezier(x,x-t*(approach*run*0.42),q+normal*min(run*0.34,86),q,64)
        var levels=[Double](repeating:startHeight,count:path.count)
        var distance=0.0
        for n in path.indices.reversed() {
            let point=path[n]
            if n<path.count-1 {distance+=simd_distance(point,path[n+1])}
            if map.isWet(point) || map.airport?.reserves(point,margin:32)==true ||
               rail.near(point) || port?.reserves(point)==true || railDeck[Self.cell(point)] != nil {return nil}
            let ground=map.ground(point)
            // The two profiles meet with rounded shoulders rather than a crest.
            let a=stopHeight+0.064*distance
            let b=startHeight+(ground-initialGround)*fade(0,95,simd_distance(point,x))
            let correction=max(0,1-abs(b-a)/2)
            let h=min(a,b)-0.5*correction*correction
            if h<ground+0.21 {return nil}
            if distance>10 && h-ground<6.65 {
                let cross=Point(-u.y,u.x)*3.9
                if local.contains(point) || local.contains(point+cross) || local.contains(point-cross) {return nil}
            }
            levels[n]=h
        }
        for n in 1..<path.count {
            if abs(levels[n]-levels[n-1])>0.071*simd_distance(path[n],path[n-1]) {return nil}
        }
        if approach == -side {path.reverse();levels.reverse()}
        return TrialLine(points:path,heights:levels,kind:"ramp",lanes:1,seed:planKey(x,map.seed))
    }

    /// A district is a trip destination, not a point at which to end a deck.
    /// Follow the approach beyond the riverbank and look for a connected
    /// transverse street that can take both streams at a signalised tee.
    private mutating func extend(_ index:Int,_ first:Bool,_ p:Point,_ u:Point,_ streets:[Distributor],
                                 _ local:PavementSetbacks,_ rail:MetroRail,_ map:Landscape,_ grid:inout GridLease,
                                 revision:TrialLine?=nil,clearance:PavementSetbacks?=nil) {
        let v=Point(-u.y,u.x)
        var options=[(cost:Double, s:Distributor, at:Double)]()
        // Explore the frontage between neighbouring junctions. In a dense
        // grid the cheapest point may be a street or two off the tangent.
        for s in streets {
            if grid.removed.contains(where:{grid.segments[$0].road==s.road}) {continue}
            let sine=simd_dot(v,s.axis)
            if abs(sine)<0.53 {continue}
            for pair in zip(s.nodes,s.nodes.dropFirst()) {
                let lo=max(116,pair.0+19), hi=min(s.length-116,pair.1-19)
                if hi<lo {continue}
                let onAxis=simd_dot(p-s.a,v)/sine
                let taps=[min(hi,max(lo,onAxis)),(lo+hi)/2,lo,hi]
                for at in taps {
                    let delta=s.at(at)-p
                    let x=simd_dot(delta,u),z=abs(simd_dot(delta,v))
                    if x<185 || x>1380 || z>0.44*x {continue}
                    let cost=abs(x-540)+1.1*z+max(0,12-s.width)*54+190*(1-abs(sine))
                    options.append((cost,s,at))
                }
            }
        }
        let main=revision ?? lines[index]
        for (_,s,at) in options.sorted(by:{$0.cost<$1.cost}).prefix(revision==nil ? 96:180) {
            let goal=s.at(at)
            let normal=Point(-s.axis.y,s.axis.x)
            let arrival=normal*(simd_dot(u,normal)>0 ? 1.0:-1)
            let end=goal-arrival*(main.lanes>=3 ? 10.7:8.1)
            let length=simd_distance(p,end)
            let n=Int(ceil(length/8))
            let tailCurve=bezier(p,p+u*(length*0.37),end-arrival*(length*0.32),end,n)
            var path=first ? Array(main.points.reversed()):main.points
            var levels=first ? Array(main.heights.reversed()):main.heights
            var valid=true
            for j in 1...n {
                let q=tailCurve[j]
                if let clearance {
                    let tangent=simd_normalize(q-path.last!)
                    let shoulder=Point(-tangent.y,tangent.x)*(Double(main.lanes)*3.6+5)
                    if clearance.contains(q) || map.isWet(q+shoulder) || map.isWet(q-shoulder) ||
                       rail.near(q+shoulder) || rail.near(q-shoulder) ||
                       (cut.map{simd_distance($0.p,q)<945} ?? false) {valid=false;break}
                }
                if max(abs(q.x),abs(q.y))>15700 || map.isWet(q) || map.ground(q)<1 ||
                   map.airport?.reserves(q,margin:90)==true || rail.near(q) || railDeck[Self.cell(q)] != nil ||
                   port?.reserves(q)==true || map.activeSites.contains(where:{
                       let d=simd_abs(q-$0.center)
                       return d.x<$0.w+30 && d.y<$0.d+30
                   }) {valid=false;break}
                path.append(q);levels.append(0)
            }
            if !valid {continue}
            let stop=map.ground(path.last!)+0.39
            var distance=0.0
            for i in path.indices.reversed() {
                let q=path[i]
                if i<path.count-1 {distance+=simd_distance(q,path[i+1])}
                if distance>length+402 {break}
                let tangent=simd_normalize(q-path[max(i-1,0)])
                let lateral=Point(-tangent.y,tangent.x)
                let height=max(map.ground(q),map.ground(q+lateral*14),map.ground(q-lateral*14))
                let lower=max(height+9.8,levels[i])
                let approach=stop+distance*0.052
                let level=min(approach,lower)
                if revision != nil {
                    if let deck=streetDeck[Self.cell(q)],level<deck+7.8 {valid=false;break}
                    // The original upstream deck includes rail and navigation
                    // clearances. Do not lower it to force a new landing.
                    if i<main.points.count && level<levels[i]-0.01 {valid=false;break}
                }
                if distance>21 && (level<height+0.24 || (level-height<7.4 &&
                    (local.contains(q) || local.contains(q+lateral*11) || local.contains(q-lateral*11)))) {
                    valid=false;break
                }
                levels[i]=level
            }
            if !valid {continue}
            for i in (0..<(levels.count-1)).reversed() {
                if i<main.points.count-60 { break }
                levels[i]=max(levels[i],levels[i+1]-0.05*simd_distance(path[i],path[i+1]))
            }
            for i in max(1,main.points.count-60)..<levels.count {
                levels[i]=max(levels[i],levels[i-1]-0.054*simd_distance(path[i],path[i-1]))
            }
            if levels.last!>stop+0.18 {continue}
            if revision != nil {
                for i in (main.points.count-60)..<levels.count {
                    let distance=simd_distance(path[i],path[i-1])
                    if abs(levels[i]-levels[i-1])>distance*0.055 {valid=false;break}
                }
                if !valid {continue}
            }
            // Only the approach has changed. Do not reconsider distant cuts
            // or the other terminal when authorising local diversions.
            let tail=TrialLine(points:Array(path.suffix(n+40)),heights:Array(levels.suffix(n+40)),
                kind:"main",lanes:main.lanes,seed:main.seed)
            guard let omit=grid.changes([tail],map,promoted,s.road) else {continue}
            grid.removed=omit
            if first {path.reverse();levels.reverse()}
            lines[index]=TrialLine(points:path,heights:levels,kind:"main",lanes:main.lanes,seed:main.seed)
            boulevard(s,at,lines[index],first,&grid,rail,map)
            terminalCount+=1
            return
        }
        // At a built-up destination the blocks may offer no room for an
        // additional elevated approach. Continue a landed mainline as an
        // urban boulevard to the next continuous transverse distributor.
        guard revision==nil,let h=first ? main.heights.first:main.heights.last,
              abs(h-map.ground(p))<0.75 else {return}
        var alternatives=[(Double,Distributor,Point,Point)]()
        for s in streets {
            let normal=Point(-s.axis.y,s.axis.x)
            let dot=simd_dot(normal,u)
            if abs(dot)<0.56 || grid.removed.contains(where:{grid.segments[$0].road==s.road}) {continue}
            let at=simd_dot(p-s.a,v)/simd_dot(s.axis,v)
            if min(at,s.length-at)<100 {continue}
            for (a,b) in zip(s.nodes,s.nodes.dropFirst()) where b-a>35 {
                let reach=min(b-17,max(a+17,at))
                let goal=s.at(reach), d=goal-p, run=simd_dot(d,u)
                if run<26 || run>520 || abs(simd_dot(d,v))>run*0.6 {continue}
                let price=run+abs(reach-at)*1.8+max(0,11-s.width)*22
                alternatives.append((price,s,goal,normal*(dot>0 ? 1.0:-1.0)))
            }
        }
        for (_,s,goal,normal) in alternatives.sorted(by:{$0.0<$1.0}) {
            let q=goal-normal*8.1
            let run=simd_distance(q,p)
            let path=bezier(p,p+u*(run*0.38),q-normal*(run*0.32),q,max(5,Int(ceil(run/6))))
            var levels=[Double]()
            for t in path {
                if map.isWet(t) || abs(map.ground(t))<1 || rail.near(t) || railDeck[Self.cell(t)] != nil ||
                   port?.reserves(t)==true || map.airport?.reserves(t,margin:60)==true {break}
                let y=map.ground(t)+0.38
                if let prev=levels.last,abs(y-prev)>simd_distance(t,path[levels.count-1])*0.066 {break}
                levels.append(y)
            }
            guard levels.count==path.count else {continue}
            lines.append(TrialLine(points:path,heights:levels,kind:"feeder",lanes:2,seed:planKey(p,map.seed)))
            boulevard(s,simd_dot(goal-s.a,s.axis),lines.last!,false,&grid,rail,map)
            terminalCount+=1
            return
        }
    }
}

/// Work on built block faces, before the city publishes lanes or assigns
/// buildings. Only a local link with a short alternate path can yield. The
/// path must still exist after every other yielding link has been taken out.
private struct GridLease {
    typealias Segment=CitySurvey.Graph.Segment
    let segments:[Segment]
    var protected=PavementSetbacks()
    var removed=Set<Int>()
    var continuations=[Int:(Point,Point,Int)]()
    var realigned=Set<Int>()
    var cells=[RegionIndex:[Int]]()
    var turns=[Point:[Int]]()
    var widths=[Double]()
    static func cell(_ p:Point) -> RegionIndex {RegionIndex(Int(floor(p.x/48)),Int(floor(p.y/48)))}
    init(_ graph:CitySurvey.Graph,_ survey:CitySurvey,_ regional:[RoadEdge]) {
        segments=graph.segments
        for (i,e) in segments.enumerated() where !e.footpath {
            turns[ApproachIndex.node(e.a),default:[]].append(i)
            turns[ApproachIndex.node(e.b),default:[]].append(i)
        }
        for (i,e) in segments.enumerated() {
            let width=survey.roads[e.road].width
            widths.append(width)
            if width>=10 || (!e.footpath && (degree(e.a)<3 || degree(e.b)<3)) {
                protected.street(e.a,e.b,halfWidth:width/2+1.75)
                continue
            }
            let n=max(1,Int(ceil(simd_distance(e.a,e.b)/24)))
            for j in 0...n {
                let k=Self.cell(e.a+(e.b-e.a)*(Double(j)/Double(n)))
                if cells[k]?.last != i {cells[k,default:[]].append(i)}
            }
        }
        for r in regional {protected.street(r.a,r.b,halfWidth:r.form.width/2+2)}
    }
    func degree(_ p:Point) -> Int {turns[ApproachIndex.node(p)]?.count ?? 0}
    func alternate(_ edge:Segment,_ omit:Set<Int>)->Bool {
        if edge.footpath {return true}
        let goal=ApproachIndex.node(edge.b)
        let root=ApproachIndex.node(edge.a)
        for p in [root,goal] where (turns[p] ?? []).filter({!omit.contains($0)}).count<2 {return false}
        var level=[root], seen:Set<Point>=[root]
        for _ in 0..<12 {
            var next=[Point]()
            for p in level {
                for id in turns[p] ?? [] where !omit.contains(id) {
                    let e=segments[id],a=ApproachIndex.node(e.a)
                    let q=p==a ? ApproachIndex.node(e.b):a
                    if q==goal {return true}
                    if seen.insert(q).inserted {next.append(q)}
                }
            }
            if next.isEmpty {break}
            level=next
        }
        return false
    }
    func changes(_ ramps:[TrialLine],_ map:Landscape,_ keep:Set<Int>,_ receiver:Int)->Set<Int>? {
        var omit=removed
        for r in ramps {
            let main=r.kind=="main"
            let radius=main ? Double(r.lanes)*3.6+4.4:3.65
            for i in r.points.indices {
                let p=r.points[i]
                if r.heights[i]-map.ground(p)>(main ? 7.8:6.9) {continue}
                let key=Self.cell(p)
                for x in -1...1 { for y in -1...1 {
                    for j in cells[key &+ RegionIndex(x,y)] ?? [] where !omit.contains(j) {
                        let e=segments[j]
                        if receiver==e.road || realigned.contains(j) {continue}
                        let span=e.b-e.a
                        let t=max(0,min(1,simd_dot(p-e.a,span)/max(0.01,simd_length_squared(span))))
                        let separation=radius+widths[j]/2+2.75
                        if simd_distance_squared(p,e.a+t*span)<separation*separation {
                            if keep.contains(e.road) {return nil}
                            omit.insert(j)
                        }
                    }
                }}
            }
        }
        return omit.allSatisfy{alternate(segments[$0],omit)} ? omit:nil
    }
}
