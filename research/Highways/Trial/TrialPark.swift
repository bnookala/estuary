import Foundation
import simd

/// Protect connected, undeveloped country beyond an existing road. Keep the
/// woodland intact except at the trailhead, narrow paths and individual pitches.
enum TrialPark {
    struct Access {
        let road,u,v: Point
        let score: Double
        var gate: Point { road+v*49 }
    }

    static func emit(_ tile:CruiseColumn,_ map:Landscape,plan:TrialPlan,mask:inout PlantingMask,
                     clear:inout Clearing,to bytes:inout Data,directory d:inout Directory)->[TrialPlan.View] {
        guard let network=d.streetNetwork else {return []}
        func available(_ p:Point)->Bool {
            if mask.contains(p) || clear.contains(p) || plan.blocked(p) || map.isWet(p) {return false}
            if tile.airport?.reserves(p,margin:240)==true || plan.port?.excludesHousing(p)==true {return false}
            if d.regionalRail?.near(p)==true || d.metroRail?.near(p)==true {return false}
            return map.ground(p)>2 && map.ground(p)<1520
        }
        var candidates=[Access]()
        for e in network.edges where e.kind == .regional {
            let road=e.a, span=simd_distance(road,e.b)
            if span<13 || max(abs(road.x),abs(road.y))>CruiseColumn.width/2-670 {continue}
            if map.isWet(road) || plan.blocked(road) {continue}
            for side in [-1.0,1] {
                let u=(e.b-road)*(side/span), v=Point(-u.y,u.x)
                let p=road+v*139
                guard available(p), available(road+v*49), !mask.contains(road+v*27) else {continue}
                let level=map.ground(p), f=tile.metro.sample(tile.origin+p,elevation:level)
                if f.density>0.23 || map.cultivation(p)>0.61 {continue}
                if abs(map.ground(road)-map.ground(road+v*49))>3.1 {continue}
                let view=abs(map.ground(p+v*255)-level)
                let scenic=min(1,view/55)+0.45*map.riparian(p)+0.16*map.noise(p.x/173,p.y/173)
                let score=scenic-0.43*map.cultivation(p)-f.density+min(0.42,level/920)
                candidates.append(Access(road:road,u:u,v:v,score:score))
            }
        }
        for a in candidates.sorted(by:{$0.score>$1.score}).prefix(42) {
            let p=a.gate, u=a.u, v=a.v
            var rng=CitySurvey.Random(state:planKey(p,tile.seed))
            let y=map.ground(p)
            guard stride(from:-16.0,through:16,by:4).allSatisfy({ x in
                stride(from:-9.0,through:10,by:4).allSatisfy { z in
                    let q=p+u*x+v*z
                    return available(q) && abs(map.ground(q)-y)<0.64
                }
            }) else {continue}
            func free(_ from:Point,_ to:Point,_ grade:Double=0.17)->Bool {
                let n=max(1,Int(ceil(simd_distance(from,to)/4)))
                let delta=(to-from)/Double(n)
                var level=map.ground(from)
                for i in 1...n {
                    let q=from+delta*Double(i), h=map.ground(q)
                    if !available(q) || abs(h-level)>0.12+simd_length(delta)*grade {return false}
                    level=h
                }
                return true
            }
            guard free(a.road+v*19,p,0.085) else {continue}
            // Push the trailhead inland until open country, a ridge or a
            // watercourse stops us. Trace the usable terrain in each bearing.
            var reach=0.0
            let goal=94+145*rng.draw()
            while reach<goal && free(p+v*reach,p+v*(reach+12)) {reach+=12}
            guard reach>=72 else {continue}
            let center=p+v*reach
            let count=16+Int(reach/12)
            var margin=[Double](), axes=[Point]()
            for i in 0..<count {
                let t=Double(i)*2*Double.pi/Double(count)
                let dir=u*sin(t)-v*cos(t)
                let goal=min(248,reach*(0.83+0.52*rng.draw()))
                var r=0.0
                while r<goal {
                    let q=center+dir*(r+12)
                    if simd_dot(q-p,v)<20 || !free(center+dir*r,q) {break}
                    r+=12
                }
                margin.append(r)
                axes.append(dir)
            }
            guard margin.min()!>=24 else {continue}
            var loop=[Point]()
            for i in 0..<count {
                let length=min(margin[i],margin[(i+1)%count]+24,margin[(i+count-1)%count]+24)
                loop.append(center+axes[i]*(length-5))
            }
            loop.append(loop[0])
            guard zip(loop,loop.dropFirst()).allSatisfy({free($0,$1)}),
                  free(p,loop[0]) else {continue}
            var sites=[Point](), entries=[Point]()
            let target=4+Int(0.034*reach+rng.draw()*5)
            let sequence=(0..<count).sorted {simd_distance_squared(loop[$0],p)<simd_distance_squared(loop[$1],p)}
            for i in sequence where sites.count<target {
                let q=loop[i]-axes[i]*(11+7*rng.draw())
                if simd_distance(q,p)<32 || sites.contains(where:{simd_distance(q,$0)<23}) {continue}
                let h=map.ground(q)
                guard free(loop[i],q), [-7.0,0,7].allSatisfy({x in
                    [-7.0,0,7].allSatisfy {z in
                        let t=q+u*x+v*z
                        return available(t) && abs(map.ground(t)-h)<0.45
                    }
                }) else { continue }
                if loop.indices.dropLast().contains(where:{ j in
                    let b=loop[j], span=loop[j+1]-b
                    let t=min(1,max(0,simd_dot(q-b,span)/simd_length_squared(span)))
                    return simd_distance(q,b+span*t)<9
                }) {continue}
                sites.append(q)
                entries.append(loop[i])
            }
            guard sites.count>=3 else {continue}
            // Grow into contiguous rough country beyond the camp loop.
            // The reserve stops at cultivation, development and water.
            // Record a walkable parent for every protected woodland cell.
            let start=loop.max{simd_distance_squared($0,p)<simd_distance_squared($1,p)}!
            let spacing=54.0
            let budget=120+Int(390*min(1,max(0,a.score+reach/660)))
            let startKey=SIMD2<Int>.zero
            var seen=Set([startKey]), forest=[start], keys=[startKey], parents=[0]
            var next=0, lookout=0, merit=0.0
            while next<forest.count && forest.count<budget {
                let base=forest[next]
                for x in -1...1 {
                    for z in -1...1 where abs(x)+abs(z)>0 {
                        let key=keys[next] &+ SIMD2<Int>(x,z)
                        if !seen.insert(key).inserted {continue}
                        let q=start+Point(Double(key.x),Double(key.y))*spacing
                        if max(abs(q.x),abs(q.y))>CruiseColumn.width/2-110 {continue}
                        let range=simd_distance(q,center)
                        guard range>simd_distance(start,center)+12,
                              available(q),map.cultivation(q)<0.54 else {continue}
                        let h=map.ground(q)
                        if tile.metro.sample(tile.origin+q,elevation:h).density>0.14 {continue}
                        guard free(base,q) else {continue}
                        let value=range+abs(h-y)*7+map.riparian(q)*440
                        if value>merit {merit=value;lookout=forest.count}
                        forest.append(q)
                        keys.append(key)
                        parents.append(next)
                    }
                }
                next+=1
            }
            let title=forest.count>270 && a.score>0.53 ? "national":"state"
            var kit=CivicBatch()
            let yaw=atan2(u.y,u.x)
            func path(_ start:Point,_ end:Point,_ width:Double,_ tint:Int) {
                let n=max(1,Int(ceil(simd_distance(start,end)/6)))
                let step=(end-start)/Double(n)
                for i in 0..<n {
                    let q=start+step*Double(i)
                    let level=map.ground(q), rise=map.ground(q+step)-level
                    kit.add("surface",q+step/2,level+0.2,-atan2(step.x,step.y),width,1,
                            simd_length(step)+0.56,tint,6,rise:rise)
                    clear.reserve(q,width/2+1)
                    mask.reserve(q-width,q+width)
                }
            }
            path(a.road,p,5.5,0x978c73)
            d.streetNetwork?.append(a.road,p,.connector)
            path(p,loop[0],3.6,0xd8bc87)
            for (a,b) in zip(loop,loop.dropFirst()) {path(a,b,3.2,0xc8ab78)}
            // A shared trail to the high point can fork to a stream,
            // a secondary ridge or a distant edge of the preserve. Leave
            // the camp loop intact and trace each shared segment only once.
            var walked=Set([0]), ends=[Int]()
            let trailLimit=min(5,1+forest.count/115)
            while lookout>0 && ends.count<trailLimit {
                var i=lookout
                ends.append(i)
                while walked.insert(i).inserted {
                    path(forest[i],forest[parents[i]],2.1,0xd5be91)
                    i=parents[i]
                }
                let rest=forest[lookout], h=map.ground(rest)
                kit.add("drum",rest,h-0.64,0,8,1,8,0xb89c73)
                kit.add("bench",rest,h+0.36,yaw,3.1,1.05,1,0x7e4e2b)
                clear.reserve(rest,6)
                lookout=0
                var best=0.0
                for j in forest.indices where !walked.contains(j) {
                    let q=forest[j]
                    let separation=ends.map{simd_distance(forest[$0],q)}.min()!
                    if separation<spacing*3.5 || simd_distance(q,start)<spacing*3 {continue}
                    var k=j, extra=0.0
                    while !walked.contains(k) {
                        extra+=simd_distance(forest[k],forest[parents[k]])
                        k=parents[k]
                    }
                    if extra<spacing*2.5 {continue}
                    let views=abs(map.ground(q)-y)*5+map.riparian(q)*275
                    let score=min(560,separation)+views+extra*0.42
                    if score>best {lookout=j;best=score}
                }
            }
            let gx=(map.ground(p+u*15)-map.ground(p-u*15))/30
            let gz=(map.ground(p+v*8)-map.ground(p-v*8))/16
            kit.add("surface",p,y+0.21-gz*7,yaw,30,1,14,0xaca085,52,rise:gz*14,bank:gx*30)
            for k in -4...4 where abs(k)>1 && rng.draw()>0.24 {
                let q=p+u*(Double(k)*3)+v*3.3
                kit.add(k%2==0 ? "van":"saloon",q,map.ground(q)+0.3,yaw,2.2,2.1,5.1,k%2==0 ? 0xe9dabb:0x485666)
            }
            let office=p-u*9+v*10, roof=map.ground(office)+3.3
            kit.add("block",office,roof-3.9,yaw,8,3.9,5,0x885b39)
            kit.add("gable",office,roof,yaw,9,2.4,6.7,0x3a574c,3)
            kit.add("block",office-v*2.53,roof-2,yaw,5,1,0.19,0x8cb4bc)
            mask.reserve(p-19,p+19)
            clear.reserve(p,19)
            for (q,entry) in zip(sites,entries) {
                path(entry,q,1.8,0xd9ba8a)
                let slope=simd_normalize(q-entry), w=Point(slope.y,-slope.x)
                let yaw=atan2(w.y,w.x)
                let height=map.ground(q)+0.27
                kit.add("drum",q,height-0.58,yaw,14,0.58,13,0xb99f71)
                let tint=[0xe87c38,0x37929c,0xdaad40,0xbd5444][Int(rng.draw()*4)]
                let tent=q-w*2.8+slope*1.3
                kit.add("gable",tent,height,yaw,5.6,3.7,5.1,tint,3)
                kit.add("gable",tent-slope*2.58,height,yaw,3.2,2.1,0.18,0x3c3a37,3)
                for z in [-1.0,0,1] {
                    let seat=q+w*3+slope*z
                    kit.add("block",seat,height,yaw,2.9,z==0 ? 0.88:0.5,z==0 ? 1:0.4,0x71462e)
                }
                let fire=q-slope*3.9
                kit.add("drum",fire,height,0,1.65,0.34,1.65,0x6f6958)
                kit.add("drum",fire,height+0.34,0,1.22,0.1,1.22,0x362e29)
                clear.reserve(q,8)
                mask.reserve(q-8,q+8)
            }
            // Keep the understory outside these individual claims. Extend
            // protection to contiguous woodland, following the surveyed rim.
            var trees=0
            for (i,dir) in axes.enumerated() {
                let run=margin[i]
                for r in stride(from:10.0,to:run+12,by:11) {
                    let tangent=Point(-dir.y,dir.x)
                    let k=max(1,Int(2*Double.pi*r/(Double(count)*11)))
                    for j in 0..<k {
                        let delta=(Double(j)+rng.draw())/Double(k)-0.5
                        let q=center+dir*(r+rng.draw()*7)+tangent*(delta*r*2*Double.pi/Double(count))
                        if !available(q) {continue}
                        let size=7+6*rng.draw()
                        let tint=rng.draw()<0.5 ? 0x4b713a:0x356040
                        let shape=rng.draw()<0.58 ? "conifer":"crown"
                        kit.add(shape,q,map.ground(q)-0.4,0,size,size*(shape=="conifer" ? 1.8:1.16),size,tint,9)
                        mask.reserve(q-5,q+5)
                        trees+=1
                    }
                }
            }
            // Block incompatible energy works without clearing the natural trees.
            for q in forest {mask.reserve(q-spacing/2,q+spacing/2)}
            kit.write(to:&bytes,directory:&d)
            if ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] != nil {
                print("PARK",map.seed,title,"campgrounds",sites.count,"trees",trees,"trail segments",count,
                      "reserve cells",forest.count,"out and back",ends.count)
            }
            let focus=sites.reduce(Point.zero,+)/Double(sites.count)
            return [.init(name:"campground",point:tile.origin+focus,datum:map.ground(focus),angle:yaw),
                    .init(name:"park",point:tile.origin+center,datum:map.ground(center),angle:yaw)]
        }
        return []
    }
}
