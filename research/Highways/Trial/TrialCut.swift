import Foundation
import simd
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

/// Only a straight, dry length with room for BOTH changes of level can be
/// recessed. The preview clips the terrain in the draw pass. It leaves the
/// hydrology, ground queries and pre-existing street elevations alone.
struct TrialCut: Codable {
    let p, u:Point
    let width:Double
    let run:Double
    func transition(_ q:Point) -> Bool {
        let x=abs(simd_dot(q-p,u))
        return x>run-210 && x<run+152 && abs(simd_dot(q-p,Point(-u.y,u.x))) < width+3
    }
}

extension TrialPlan {
    mutating func excavate(_ tile:CruiseColumn,_ map:Landscape) {
        var best=0.0, choice:(Int,Int)?
        // Leave clear sight distance between level changes and ramp noses.
        let junctions=proposals.filter{["stack","diamond","tight"].contains($0.name)}
        for (id,line) in lines.enumerated() where line.kind=="main" {
            guard line.points.count>270 else {continue}
            for i in stride(from:130,to:line.points.count-130,by:9) {
                let p=line.points[i], u=line.direction(i), v=Point(-u.y,u.x)
                if junctions.contains(where:{ simd_distance(p,$0.point-tile.origin) < ($0.name=="stack" ? 2110 : 1300) }) {continue}
                let m=tile.metro.sample(p+tile.origin,elevation:map.ground(p))
                let grade=abs(map.ground(p+u*640)-map.ground(p-u*640))/1280
                let score=m.density + m.jobs*0.23 - grade*14
                if score<0.29 || score<=best {continue}
                var ok=true
                for j in stride(from:i-87,through:i+87,by:3) {
                    let q=line.points[j]
                    if abs(simd_dot(q-p,v))>0.17 || map.ground(q)<17 ||
                        abs(map.ground(q+u*30)-map.ground(q))>0.65 ||
                        abs(map.ground(q+v*20)-map.ground(q-v*20))>1.3 { ok=false;break }
                    for r in [q,q+v*75,q-v*75] where map.isWet(r) || hasRail(r) || hasRoad(r) {ok=false}
                    if !ok {break}
                }
                if ok {best=score;choice=(id,i)}
            }
        }
        guard let (id,i)=choice else {return}
        let line=lines[id], p=line.points[i], u=line.direction(i)
        let width=Double(line.lanes)*3.6+4.4
        var heights=line.heights
        for j in line.points.indices {
            let q=line.points[j], d=simd_distance(q,p)
            if d>835 {continue}
            let grade=map.ground(q)-8.45
            heights[j]=blend(grade,heights[j],fade(190,835,d))
        }
        lines[id]=TrialLine(points:line.points,heights:heights,kind:line.kind,lanes:line.lanes,seed:line.seed)
        cut=TrialCut(p:p,u:u,width:width,run:505)
        proposals.append(View(name:"cut",point:tile.origin+p,datum:map.ground(p),angle:atan2(u.y,u.x)))
    }
    private func hasRail(_ q:Point)->Bool {railDeck[Self.cell(q)] != nil}
    private func hasRoad(_ q:Point)->Bool {streetDeck[Self.cell(q)] != nil}

    #if !TRIAL_MODULE
    func retain(_ cut:TrialCut,_ map:Landscape,_ bytes:inout Data,_ d:inout Directory) {
        // Sidewalls extend below the running surface. No earth cap is
        // added over the local streets, which retain their original decks.
        let u=cut.u, v=Point(-u.y,u.x), yaw=atan2(u.y,u.x)
        var kit=CivicBatch()
        for s in [-1.0,1] {
            // Sample each parapet independently at the crossing skew. Carry
            // the wall below the street deck and break the cap at the curb.
            let foot=cut.p+v*(s*(cut.width+0.67))
            let steps=Int(ceil(cut.run/2))
            for j in -steps...steps {
                let t=Double(j*2),p=foot+u*t
                let street=walls.contains(p) || walls.contains(p+u*1.5) || walls.contains(p-u*1.5)
                let ground=map.ground(p),rise=map.ground(p+u)-map.ground(p-u)
                let base=ground-12, top=ground+(street ? -0.38:0.12)
                kit.add("block",p,base,yaw,2.03,top-base,1.49,0x898881,6,bank:rise)
                if !street {
                    kit.add("block",p,top,yaw,2.03,0.36,1.66,0xc6c4b8,6,bank:rise)
                }
            }
        }
        kit.write(to:&bytes,directory:&d)
    }
    #endif
}

#if !TRIAL_MODULE

extension TrialCut {
    /// Streets may bridge a trench. Junctions and corners cannot live above
    /// the open carriageway. Move every incident edge with its surveyed node
    /// and keep through movements short across the opening.
    func realign(_ graph:inout CitySurvey.Graph,_ city:CitySurvey,_ map:Landscape,_ rail:MetroRail) {
        typealias Segment=CitySurvey.Graph.Segment
        let v=Point(-u.y,u.x)
        func side(_ q:Point)->Double {simd_dot(q-p,v)}
        func allowed(_ a:Point,_ b:Point)->Bool {
            let l=simd_distance(a,b)
            guard l>0.15 else {return false}
            let n=max(1,Int(ceil(l/12)))
            var h=map.ground(a)
            for j in 1...n {
                let q=a+(b-a)*(Double(j)/Double(n))
                let y=map.ground(q)
                if map.isWet(q) || y<1 || rail.near(q) || abs(y-h)>0.066*l/Double(n) {return false}
                h=y
            }
            return true
        }
        var incident=[Point:[Int]]()
        for (i,e) in graph.segments.enumerated() {
            for q in [e.a,e.b] where abs(simd_dot(q-p,u))<run-30 && abs(side(q))<width+16 {
                incident[ApproachIndex.node(q),default:[]].append(i)
            }
        }
        var moved=[Point:Point]()
        func at(_ q:Point) -> Point {moved[ApproachIndex.node(q)] ?? q}
        for k in incident.keys.sorted(by:{$0.x==$1.x ? $0.y<$1.y:$0.x<$1.x}) {
            let ids=incident[k]!
            let clearance=width+6+(ids.map{city.roads[graph.segments[$0].road].width}.max() ?? 0)/2
            let offset=side(k)
            guard abs(offset)<clearance else {continue}
            let q=k+v*((offset<0 ? -clearance:clearance)-offset)
            if ids.allSatisfy({ i in
                let e=graph.segments[i]
                return allowed(q,at(ApproachIndex.node(e.a)==k ? e.b:e.a))
            }) {moved[k]=q}
        }
        // A skew local link often crosses the cut right next to an existing
        // bridge. Reuse the bridge by turning the link into a frontage street.
        // Both endpoints still reach one another via the new three-way node.
        var nearby=[Int](), arms=[Point:[Int]]()
        for (i,e) in graph.segments.enumerated() where !e.footpath {
            if min(simd_distance_squared(e.a,p),simd_distance_squared(e.b,p))>800*800 { continue }
            nearby.append(i)
            for q in [e.a,e.b] {arms[ApproachIndex.node(q),default:[]].append(i)}
        }
        var movedLinks=[Int:Segment](), split=[Int:Point]()
        for i in nearby {
            let e=graph.segments[i]
            if split[i] != nil || city.roads[e.road].width>=9 { continue }
            let a=at(e.a), b=at(e.b)
            guard max(abs(simd_dot(a-p,u)),abs(simd_dot(b-p,u)))<run-60,
                  side(a)*side(b)<0, abs(simd_dot(a-b,u))>2*abs(side(a)-side(b)),
                  min(abs(side(a)),abs(side(b)))>width+7 else {continue}
            outer: for (tip,start) in [(e.a,b),(e.b,a)] {
                let end=at(tip)
                for j in arms[ApproachIndex.node(tip)] ?? [] where j != i && split[j]==nil && movedLinks[j]==nil {
                    let bridge=graph.segments[j]
                    let far=at(ApproachIndex.node(bridge.a)==ApproachIndex.node(tip) ? bridge.b:bridge.a)
                    let d=far-end
                    guard side(far)*side(start)>0, abs(simd_dot(d,u))<0.48*abs(simd_dot(d,v)) else {continue}
                    let reach=min(abs(side(start)),width+17)
                    let t=((side(start)<0 ? -reach:reach)-side(end))/simd_dot(d,v)
                    let q=end+d*t
                    guard t>0 && t<1,simd_distance(far,q)>24, allowed(start,q) else {continue}
                    // Reject a frontage alignment that would cut through
                    // another block face or crowd an adjacent junction.
                    let along=q-start, length=simd_length(along)
                    func clear(_ other:Segment) -> Bool {
                        let x=at(other.a), y=at(other.b), axis=y-x
                        guard simd_length_squared(axis)>0.0001 else {return true}
                        // Several survey nodes can share one curb throat.
                        // A sub-curb fragment is part of the junction. Test
                        // the direction of the first full adjoining segment.
                        let throat=city.roads[e.road].width*0.75
                        if min(simd_distance(x,start),simd_distance(y,start))<throat {
                            let otherEnd=simd_distance_squared(x,start)>simd_distance_squared(y,start) ? x:y
                            if simd_distance(otherEnd,start)<throat {return true}
                            return simd_dot(simd_normalize(otherEnd-start),along)<0.76*length
                        }
                        let margin=(city.roads[e.road].width+city.roads[other.road].width)*0.5+4
                        let count=max(1,Int(ceil(length/5)))
                        for k in 0...count {
                            let test=start+along*(Double(k)/Double(count))
                            let s=max(0,min(1,simd_dot(test-x,axis)/simd_length_squared(axis)))
                            if simd_distance_squared(test,x+axis*s)<margin*margin {return false}
                        }
                        return true
                    }
                    guard nearby.allSatisfy({$0==i || $0==j || clear(movedLinks[$0] ?? graph.segments[$0])}) else {continue}
                    movedLinks[i]=Segment(a:start,b:q,road:e.road,component:e.component,footpath:false)
                    split[j]=q
                    break outer
                }
            }
        }
        var revised=[Segment]()
        revised.reserveCapacity(graph.segments.count)
        for (i,e) in graph.segments.enumerated() {
            if let link=movedLinks[i] {revised.append(link);continue}
            let a=at(e.a), b=at(e.b)
            func add(_ x:Point,_ y:Point) {
                revised.append(Segment(a:x,b:y,road:e.road,component:e.component,footpath:e.footpath))
            }
            if let q=split[i] {add(a,q);add(q,b);continue}
            // A shallow diagonal spends multiple blocks on top of the cut.
            // Bend the two approaches back to a shorter, steeper crossing.
            let x=simd_dot(a-p,u), y=simd_dot(b-p,u)
            if max(abs(x),abs(y))<run-30 && side(a)*side(b)<0 &&
               abs(y-x)>1.6*abs(side(b)-side(a)) && min(abs(side(a)),abs(side(b)))>=width+8 {
                let center=(x+y)/2
                let crossing=min(abs(y-x)*0.23,width+5)
                let axis=u*(y>x ? crossing:-crossing)
                let lateral=v*(side(b)>0 ? width+7:-(width+7))
                let c=p+u*center-axis-lateral, d=p+u*center+axis+lateral
                if allowed(a,c) && allowed(c,d) && allowed(d,b) {
                    add(a,c);add(c,d);add(d,b)
                    continue
                }
            }
            add(a,b)
        }
        graph = .init(segments:revised,occupied:graph.occupied,components:graph.components)
    }
}
#endif
