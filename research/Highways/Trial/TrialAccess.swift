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
                      simd_distance(start,end)>330, grid.degree(start)>1,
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
        var grid=GridLease(graph,survey,roads)
        let demands=requests.map{$0.point}+districtEnds
        let streets=Distributor.survey(graph,survey,grid,demands)
        let local=grid.protected
        for index in lines.indices where lines[index].kind=="main" {
            for first in [true,false] {
                let line=lines[index]
                let tip=first ? line.points.first!:line.points.last!
                guard districtEnds.contains(where:{simd_distance_squared($0,tip)<0.01}) else {continue}
                let dir=first ? -line.direction(0):line.direction(line.points.count-1)
                extend(index,first,tip,dir,streets,local,rail,map,&grid)
            }
        }
        var locations=proposals.filter{$0.name=="stack"}.map{$0.point-(map.cruise?.origin ?? .zero)}
        for request in requests {
            let line=lines[request.line]
            guard let i=line.points.indices.min(by:{
                simd_distance_squared(line.points[$0],request.point)<simd_distance_squared(line.points[$1],request.point)
            }) else {continue}
            let p=line.points[i], u=line.direction(i)
            var ranked=[(Double,Distributor,Double,Int)]()
            for s in streets {
                if grid.removed.contains(where:{grid.segments[$0].road==s.road}) {continue}
                let v=s.axis
                let dot=simd_dot(u,v), sine=abs(simd_dot(Point(-u.y,u.x),v))
                if sine<0.67 {continue}
                let d=simd_dot(p-s.a,Point(-u.y,u.x))/simd_dot(v,Point(-u.y,u.x))
                if min(d,s.length-d)<147 {continue}
                let q=s.at(d)
                let delta=simd_dot(q-p,u)
                if abs(delta)>650 || locations.contains(where:{simd_distance($0,q)<2150}) {continue}
                if let cut,simd_distance(cut.p,q)<1150 {continue}
                let k=line.advance(i,delta)
                if simd_distance(line.points[k],q)>30 || min(k,line.points.count-1-k)<65 {continue}
                let offset=simd_dot(line.points[k]-q,v)
                let score=abs(delta)*1.6+dot*dot*205+max(0,11-s.width)*21
                ranked.append((score,s,d+offset,k))
            }
            var best:(score:Double,s:Distributor,ramps:[TrialLine],p:Point,omit:Set<Int>)?
            for (cost,s,along,k) in ranked.sorted(by:{$0.0<$1.0}).prefix(16) {
                if let best,best.ramps.count==4 && cost>=best.score {break}
                let junction=s.at(along)
                if map.isWet(junction) || rail.near(junction) || port?.reserves(junction)==true {continue}
                var paths=[TrialLine](), penalty=0.0
                for side in [-1.0,1] {
                    let direction=simd_dot(s.axis,Point(-u.y,u.x))>0 ? side:-side
                    var winners=[TrialLine](),loss=Double.infinity
                    let ideal=38+32*(1-request.density)
                    let maxSpread=min(122,(direction>0 ? s.length-along:along)-106)
                    if maxSpread<34 {continue}
                    for reach in stride(from:34.0,through:maxSpread,by:7) {
                        let at=along+reach*direction
                        if s.nodes.contains(where:{abs($0-at)<18}) {continue}
                        let terminal=s.at(at)
                        let potential=abs(ideal-reach)
                        if winners.count==2 && potential>=loss {continue}
                        let ramps=[-1.0,1].compactMap { approach in
                            ramp(line,k,terminal,side,approach,s,local,rail,map)
                        }
                        if ramps.count>winners.count || (ramps.count==winners.count && potential<loss) {
                            winners=ramps;loss=potential
                        }
                    }
                    penalty += min(60,loss)
                    paths += winners
                }
                // A pair serving only one travel direction is not useful.
                // Accept a half diamond only if it has a way in AND a way out.
                let entries=paths.filter{simd_distance($0.points[0],junction)<150}.count
                guard paths.count>=2,entries>0,entries<paths.count else {continue}
                guard let omit=grid.changes(paths,map,promoted,s.road) else {continue}
                let score=cost+penalty+Double(4-paths.count)*225+Double(omit.count-grid.removed.count)*60
                if score < best?.score ?? .infinity {best=(score,s,paths,junction,omit)}
            }
            if let best {
                grid.removed=best.omit
                lines += best.ramps
                locations.append(best.p)
                promote(best.s,at:best.p,reach:340)
                joining.append(best.p)
            }
        }
        if !grid.removed.isEmpty {
            var kept=[CitySurvey.Graph.Segment]()
            for (id,s) in graph.segments.enumerated() {
                if grid.removed.contains(id) {
                    released.street(s.a,s.b,halfWidth:6)
                } else {kept.append(s)}
            }
            graph = .init(segments:kept,occupied:graph.occupied,components:graph.components)
        }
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

    private func ramp(_ line:TrialLine,_ k:Int,_ landing:Point,_ side:Double,_ approach:Double,
                      _ street:Distributor,_ local:PavementSetbacks,_ rail:MetroRail,_ map:Landscape) -> TrialLine? {
        let u=line.direction(k)
        let skew=simd_dot(landing-line.points[k],u)
        let spread=abs(simd_dot(landing-line.points[k],Point(-u.y,u.x)))
        let run=225+spread*1.25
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
                                 _ local:PavementSetbacks,_ rail:MetroRail,_ map:Landscape,_ grid:inout GridLease) {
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
        let main=lines[index]
        for (_,s,at) in options.sorted(by:{$0.cost<$1.cost}).prefix(96) {
            let goal=s.at(at)
            let normal=Point(-s.axis.y,s.axis.x)
            let arrival=normal*(simd_dot(u,normal)>0 ? 1.0:-1)
            let end=goal-arrival*6.25
            let length=simd_distance(p,end)
            let n=Int(ceil(length/8))
            let tailCurve=bezier(p,p+u*(length*0.37),end-arrival*(length*0.32),end,n)
            var path=first ? Array(main.points.reversed()):main.points
            var levels=first ? Array(main.heights.reversed()):main.heights
            var valid=true
            for j in 1...n {
                let q=tailCurve[j]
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
            // Only the approach has changed. Do not reconsider distant cuts
            // or the other terminal when authorising local diversions.
            let tail=TrialLine(points:Array(path.suffix(n+40)),heights:Array(levels.suffix(n+40)),
                kind:"main",lanes:main.lanes,seed:main.seed)
            guard let omit=grid.changes([tail],map,promoted,s.road) else {continue}
            grid.removed=omit
            if first {path.reverse();levels.reverse()}
            lines[index]=TrialLine(points:path,heights:levels,kind:"main",lanes:main.lanes,seed:main.seed)
            promote(s,at:goal,reach:420)
            terminalCount+=1
            return
        }
        // At a built-up destination the blocks may offer no room for an
        // additional elevated approach. Continue a landed mainline as an
        // urban boulevard to the next continuous transverse distributor.
        guard let h=first ? main.heights.first:main.heights.last,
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
            let q=goal-normal*6.5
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
            promote(s,at:goal,reach:350)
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
                        if receiver==e.road {continue}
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
