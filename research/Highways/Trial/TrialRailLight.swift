import Foundation
import simd

/// The trunk retains its original route and timetable. Bid a shorter,
/// slower branch out from a station towards underserved neighbourhoods.
/// A grant is all or nothing, including both tracks into a repair shop.
struct TrialRailLight {
    let line:MetroRail.Line
    let shopLength:Double
    var streetLevel:Bool { line.nodes[0].y-line.nodes[0].ground<6 }

    /// Keep moving road traffic across the embedded track, reserving
    /// only the workshop itself as a building before local lots are drawn.
    func cutsShop(_ a:Point,_ b:Point,_ width:Double)->Bool {
        guard streetLevel, let end=line.nodes.last else {return false}
        let u=line.axis(line.nodes.count-1), v=Point(-u.y,u.x)
        let p=end.p+u*(30+shopLength/2)
        let mid=(a+b)/2-p, r=(b-a)/2
        let front=shopLength/2+width/2+2, side=10+width/2
        if abs(simd_dot(mid,u))>front+abs(simd_dot(r,u)) ||
           abs(simd_dot(mid,v))>side+abs(simd_dot(r,v)) {return false}
        let n=Point(-r.y,r.x)
        return abs(simd_dot(n,mid))<=front*abs(simd_dot(u,n))+side*abs(simd_dot(v,n))
    }

    static func choose(_ tile:CruiseColumn,_ map:Landscape,metro:MetroRail,
                       blocked:(Point)->Bool)->TrialRailLight? {
        typealias Node=MetroRail.Node
        guard !metro.lines.isEmpty else {return nil}
        let step=MetroRail.step
        let nearby=metro.lines.flatMap { line in line.stops.map{line.nodes[$0].p} }
        var best:TrialRailLight?, score=0.0
        func load(_ p:Point)->Double { TrialStation.load(tile,p,map.ground(p)) }
        func free(_ p:Point)->Bool {
            guard max(abs(p.x),abs(p.y))<CruiseColumn.width/2-22, !metro.near(p),
                  !blocked(p), !map.isWet(p), map.ground(p)>1.3 else {return false}
            if let field=map.airport {
                if field.reserves(p,margin:120) {return false}
                let ceiling=UrbanFabric.approachLimit(field,center:p,dx:Point(15,0),dz:Point(0,15))
                if ceiling<map.ground(p)+35 {return false}
            }
            return true
        }
        func sample(_ p:Point,_ u:Point,_ width:Double)->Node? {
            let v=Point(-u.y,u.x)*width
            guard free(p), free(p-v), free(p+v) else {return nil}
            let g=map.ground(p)
            return Node(p:p,ground:g,y:max(g,map.ground(p-v),map.ground(p+v))+8.1)
        }
        // Hold each two-car-length approach level, including the tail
        // tracks. Raise adjacent spans only within a 2.85% grade budget.
        func fit(_ draft:[Node],_ spacing:Int,_ axis:Point,_ shop:Double)->[Node]? {
            var nodes=draft
            let last=nodes.count-1
            for i in 1...last {
                let p=nodes[i-1].p, u=(nodes[i].p-p)/step
                for along in [10.0,20] {
                    guard let q=sample(p+u*along,u,5.5) else {return nil}
                    nodes[i-1].y=max(nodes[i-1].y,q.y)
                    nodes[i].y=max(nodes[i].y,q.y)
                }
            }
            for k in stride(from:5.0,through:shop+30,by:5) {
                guard let q=sample(nodes[last].p+axis*k,axis,11.0) else {return nil}
                nodes[last].y=max(nodes[last].y,q.y)
            }
            func change(_ i:Int)->Double {
                let r=i%spacing
                return r<=1 || r==spacing-1 ? 0:step*0.0285
            }
            for i in 1...last {nodes[i].y=max(nodes[i].y,nodes[i-1].y-change(i))}
            for i in (1...last).reversed() {nodes[i-1].y=max(nodes[i-1].y,nodes[i].y-change(i))}
            if nodes.contains(where:{$0.y-$0.ground>21}) {return nil}
            return nodes
        }
        for trunk in metro.lines {
            for stop in trunk.stops {
                let root=trunk.nodes[stop].p, axis=trunk.axis(stop)
                let normal=Point(-axis.y,axis.x)
                for side in [-1.0,1] {
                    let out=side*normal
                    let start=root+out*102
                    guard let first=sample(start,out,14),
                          let back=sample(start-out*30,out,14) else {continue}
                    let pressure=load(start)
                    let spacing=Int(23-8*pressure)
                    let maxLegs=Int(3+pressure*4)
                    var path=[first], total=0.35*pressure
                    path[0].y=max(first.y,back.y)
                    let heading=atan2(out.y,out.x)
                    var course=heading
                    for leg in 1...maxLegs {
                        var next=[Node](), direction=course, reward = -Double.infinity
                        bids: for turn in [0.0,-0.29,0.29,-0.58,0.58] {
                            let angle=course+turn
                            if abs(angle-heading)>1.06 {continue}
                            var p=path.last!.p, prev=path.last!.ground, grade=0.0
                            var points=[Node]()
                            for j in 1...spacing {
                                let theta=course+turn*fade(2,Double(spacing-2),Double(j))
                                let u=Point(cos(theta),sin(theta))
                                p+=u*step
                                guard let q=sample(p,u,j>=spacing-1 ? 14:5.5) else {continue bids}
                                let dh=abs(prev-q.ground)
                                if dh>2.7 {continue bids}
                                grade+=dh
                                points.append(q)
                                prev=q.ground
                            }
                            let demand=load(p)
                            guard demand>0.2 else {continue}
                            let nearest=nearby.map{simd_distance_squared($0,p)}.min() ?? 0
                            let gap=fade(220,870,sqrt(nearest))
                            let merit=demand*(0.38+0.62*gap)-0.17*abs(turn)-0.012*grade
                            if merit>reward {next=points; reward=merit; direction=angle}
                        }
                        if next.isEmpty || reward<0.075 {break}
                        path+=next
                        course=direction
                        total+=reward
                        if leg<2 || total<=score {continue}
                        let shop=80+Double(leg)*5
                        let end=Point(cos(course),sin(course))
                        guard let profile=fit(path,spacing,end,shop) else {continue}
                        let line=MetroRail.Line(nodes:profile,spacing:spacing,interchange:0,color:0x16995f)
                        best=TrialRailLight(line:line,shopLength:shop)
                        score=total
                    }
                }
            }
        }
        guard let winning=best else {return nil}
        // The root is a catchment reference. Pull its platform back
        // toward the metro without moving a distant stop or the depot.
        // Redistribute the extra run over the first leg, following the
        // original curve and rechecking every requested strip.
        let old=winning.line, u=old.axis(0)
        var profile=old.nodes
        extensions: for pull in [37.0,30,22,14,7] {
            let p=old.nodes[0].p-u*pull
            guard let rear=sample(p-u*30,u,14) else {continue}
            var trial=old.nodes
            for i in 0..<old.spacing {
                let x=Double(i)-pull*(1-Double(i)/Double(old.spacing))/step
                let j=max(0,Int(floor(x)))
                let q=old.nodes[j].p+old.axis(j)*(step*(x-Double(j)))
                guard let node=sample(q,old.axis(j),i<2 || i==old.spacing-1 ? 14:5.5) else {continue extensions}
                trial[i]=node
            }
            trial[0].y=max(trial[0].y,rear.y)
            guard let fit=fit(trial,old.spacing,old.axis(old.nodes.count-1),winning.shopLength) else {continue}
            profile=fit
            break
        }
        // Follow the surface through the passenger stops. Only the
        // workshop floor and its approach must be level. Propagate cuts
        // upwards within a tram gradient budget, retaining a viaduct
        // where following the street would demand a substantial berm.
        let limit=Alignment.railway.grade-0.0005
        var low=profile
        let last=low.count-1
        for i in low.indices {low[i].y=low[i].ground+0.19}
        let axis=old.axis(last)
        var floor=low[last].y
        for x in stride(from:-30.0,through:winning.shopLength+30,by:5) {
            floor=max(floor,map.ground(low[last].p+axis*x)+0.19)
        }
        low[last].y=floor;low[last-1].y=floor
        for i in 1...last {
            let run=simd_distance(low[i].p,low[i-1].p)
            let rise=i==last ? 0:run*limit
            for t in [0.25,0.5,0.75] {
                let q=low[i-1].p+(low[i].p-low[i-1].p)*t
                let lift=map.ground(q)+0.14-blend(low[i-1].y,low[i].y,t)
                if lift>0 {low[i-1].y+=lift;low[i].y+=lift}
            }
            low[i].y=max(low[i].y,low[i-1].y-rise)
        }
        for i in (1...last).reversed() {
            let run=simd_distance(low[i].p,low[i-1].p)
            low[i-1].y=max(low[i-1].y,low[i].y-(i==last ? 0:run*limit))
        }
        // Tie the overrun behind the first stop to the train's linear
        // extrapolation. An unseen hill here would otherwise bury it.
        let tail=map.ground(low[0].p-u*30)+0.09
        if 2*low[0].y-low[1].y<tail {low[0].y=(tail+low[1].y)/2}
        let feasible=low.indices.allSatisfy { i in
            let allowed=i>=last-1 ? 1.6:1.2
            return low[i].y-low[i].ground<allowed &&
                (i==0 || abs(low[i].y-low[i-1].y)<(limit+0.00001)*simd_distance(low[i].p,low[i-1].p))
        }
        let line=MetroRail.Line(nodes:feasible ? low:profile,spacing:old.spacing,
                                interchange:0,color:old.color)
        return TrialRailLight(line:line,shopLength:winning.shopLength)
    }

    func reserve(_ corridor:inout Clearing,_ stops:inout Clearing) {
        for (i,node) in line.nodes.enumerated() {
            let atStop=i%line.spacing<=1 || i%line.spacing==line.spacing-1
            corridor.reserve(node.p,atStop ? 18:12)
            if i>0 {corridor.reserve((node.p+line.nodes[i-1].p)/2,atStop ? 18:12)}
            if atStop {stops.reserve(node.p,19)}
        }
        corridor.reserve(line.nodes[0].p-line.axis(0)*30,18)
        let end=line.nodes.count-1
        for run in stride(from:5.0,through:shopLength+30,by:5) {
            let p=line.nodes[end].p+line.axis(end)*run
            corridor.reserve(p,16)
            stops.reserve(p,16)
        }
    }

    func emit(_ roads:Clearing,_ paving:PavementSetbacks,_ ground:(Point)->Double,_ kit:inout CivicBatch) {
        let nodes=line.nodes, last=nodes.count-1
        let steel=0x4c5859, concrete=0xb4b8ae, amber=0xffc941, glass=0x6aabb3
        func support(_ p:Point,_ u:Point,_ y:Double,_ width:Double) {
            guard let foot=[0.0,-5,5,-10,10].map({p+u*$0}).first(where:{!roads.contains($0)}) else {return}
            let bottom=ground(foot)-0.5, yaw = -atan2(u.x,u.y)
            kit.add("block",foot,bottom,yaw,1.62,max(1,y-bottom-1.9),1.58,concrete)
            kit.add("block",foot,y-2.18,yaw,width,1.08,1.74,concrete)
        }
        for i in -1...last {
            let j=min(last-1,max(0,i)), a=nodes[j], b=nodes[j+1]
            let u=simd_normalize(b.p-a.p), v=Point(u.y,-u.x), yaw = -atan2(u.x,u.y)
            let run=simd_distance(a.p,b.p)
            let p=a.p+u*Double(i-j)*run, mid=p+u*(run/2), dy=b.y-a.y
            let base=a.y+Double(i-j)*dy
            let stop=abs(Double(i)+0.5-round((Double(i)+0.5)/Double(line.spacing))*Double(line.spacing))<1
            if !streetLevel {
                kit.add("block",mid,base-1.2,yaw,9.2,1.2,run+0.44,concrete,rise:dy)
                support(p,u,base,stop ? 15:8.8)
            }
            for sign in [-1.0,1] {
                let track=mid+v*(sign*2.38)
                if streetLevel {
                    // Embed rails through a paved crossing, with grass
                    // between roads. Do not build a wall across traffic.
                    for k in 0..<6 {
                        let t=Double(k)/6
                        let q=track+u*((t+1.0/12-0.5)*run)
                        let y=base+0.16+t*dy
                        if paving.contains(q) {
                            for side in [-0.74,0.74] {
                                kit.add("surface",q+v*side,y,yaw,0.15,1,run/6+0.05,steel,6,rise:dy/6)
                            }
                        } else {
                            kit.add("surface",q,y,yaw,4.3,1,run/6+0.08,0x859761,7,rise:dy/6)
                        }
                    }
                } else {
                    kit.add("surface",track,base+0.16,yaw,4.3,1,run+0.24,0x737b64,7,rise:dy)
                }
                kit.add("block",track,base+4.95,yaw,0.08,0.08,run+0.1,steel,rise:dy)
                if !stop && !streetLevel {kit.add("block",mid+v*(sign*4.5),base,yaw,0.21,0.74,run+0.2,concrete,rise:dy)}
            }
            if streetLevel && paving.contains(p) {continue}
            kit.add("block",p,base,yaw,0.17,5.4,0.2,steel)
            kit.add("block",p,base+5,yaw,6.12,0.17,0.2,steel)
        }
        for i in line.stops {
            let p=nodes[i].p, level=nodes[i].y
            let u=line.axis(i), v=Point(-u.y,u.x), yaw=atan2(u.y,u.x)
            let pressure=Double(24-line.spacing)/10
            let len=16+pressure*21
            for sign in [-1.0,1] {
                let q=p+v*(sign*6)
                if streetLevel {
                    func trackHeight(_ x:Double)->Double {
                        let j=max(0,min(last-1,x<0 ? i-1:i))
                        let a=nodes[j], b=nodes[j+1]
                        return level+(b.y-a.y)*x/simd_distance(a.p,b.p)
                    }
                    // Split a platform at cross streets. Put the waiting
                    // shelter in the longest contiguous piece on this side.
                    var best=0, offset=0, count=0
                    for j in 0..<20 {
                        let center=q+u*(Double(j)*3-28.5)
                        guard let span=paving.fit(.init(center:center,width:3,depth:3.93),along:u),
                              span.width==3,span.depth==3.93 else {count=0;continue}
                        count+=1
                        if count>best { best=count; offset=j }
                        let x=Double(j)*3-28.5
                        let h=trackHeight(x), bank=trackHeight(x+1.5)-trackHeight(x-1.5)
                        kit.add("block",center,h-1.22,yaw,3.02,1.95,3.93,concrete,bank:bank)
                        kit.add("surface",center-v*(sign*1.58),h+0.75,yaw,3,1,0.36,amber,bank:bank)
                    }
                    if best>=3 {
                        let width=min(len,Double(best)*3-0.5)
                        let c=q+u*((Double(offset)+1-Double(best)/2)*3-30)
                        let level=trackHeight(simd_dot(c-p,u))
                        kit.add("block",c,level+4.03,yaw,width,0.24,3.83,glass)
                        kit.add("block",c+v*sign*1.84,level+3.82,yaw,width,0.44,0.18,line.color)
                        for x in [-width/2+0.5,width/2-0.5] {
                            kit.add("block",c+u*x+v*sign*1.55,level+0.73,yaw,0.2,3.5,0.2,steel)
                        }
                        kit.add("bench",c+v*sign*0.9,level+0.75,yaw,3.2,1.35,0.8,0x795a41)
                        kit.add("walker",c-u*2,level+0.75,yaw,0.65,1.74,0.65,0x8f4a3e)
                    }
                    if i==0 && !paving.contains(p-u*27) {
                        kit.add("block",p-u*27+v*sign*2.38,trackHeight(-27)+0.16,yaw,1.48,1.13,2.8,0xc3533a)
                    }
                    continue
                }
                kit.add("block",q,level-1.22,yaw,60,1.95,3.93,concrete)
                kit.add("surface",q-v*(sign*1.58),level+0.75,yaw,60,1,0.36,amber)
                kit.add("block",q,level+4.38,yaw,len,0.24,3.89,glass,rise:sign*0.43)
                kit.add("block",q+v*(sign*1.91),level+4.35+(sign<0 ? -0.43:0.43),yaw,len,0.41,0.19,line.color)
                for k in [-1.0,0,1] {
                    kit.add("block",q+v*(sign*1.5)+u*k*(len/2-0.7),level+0.73,yaw,0.24,4.15,0.24,steel)
                }
                kit.add("bench",q+v*sign*0.83,level+0.75,yaw,3.22,1.37,0.83,0x684c3b)
                kit.add("walker",q+u*4,level+0.75,yaw,0.65,1.74,0.65,0x8f4a3e)
                if i==0 {kit.add("block",p-u*27+v*sign*2.38,level+0.16,yaw,1.48,1.13,2.8,0xc3533a)}
                for dx in [-23.0,23,-14,14,0,-7,7] {
                    let entrance=q+v*sign*4.36+u*dx
                    guard let pad=paving.fit(.init(center:entrance,width:5.7,depth:4.92),along:u),
                          pad.width==5.7, pad.depth==4.92 else {continue}
                    let bottom=ground(entrance)
                    kit.add("block",entrance,bottom-0.58,yaw,5.7,level-bottom+4.97,4.85,glass,40)
                    kit.add("block",entrance,level+4.39,yaw,5.98,0.43,5.12,line.color)
                    kit.add("block",entrance+v*sign*2.51,bottom+3.3,yaw,5.7,0.25,1.66,concrete)
                    break
                }
            }
        }
        let axis=line.axis(last), end=nodes[last]
        let center=end.p+axis*(30+shopLength/2)
        let yaw = -atan2(axis.x,axis.y), side=Point(axis.y,-axis.x), level=end.y
        let length=shopLength
        kit.add("block",center,level-1.2,yaw,17.4,1.2,length,concrete)
        if !streetLevel {for k in 0...4 {support(center+axis*(length*(Double(k)/4-0.5)),axis,level,17)}}
        // Service apron at the mouth, a glazed inspection shed at the
        // rear and separate lifts for the workshop crew.
        let shed=length*0.57, head=center+axis*((length-shed)/2)
        for sign in [-1.0,1] {
            let track=center+side*sign*2.38
            kit.add("surface",track,level+0.16,yaw,4.35,1,length,0x777975,7)
            kit.add("block",track+axis*(length/2-1),level+0.16,yaw,2.91,1.46,1.15,0xcb4233)
            for k in 0..<(sign>0 ? 2:3) {
                let q=track+axis*(Double(k)*13.1+9-length/2)
                kit.add("railcar",q,level+0.21,yaw,2.65,3.24,12.85,line.color)
            }
            let wall=head+side*sign*5.34
            kit.add("block",wall,level,yaw,0.45,4.1,shed,concrete)
            kit.add("block",wall,level+4.1,yaw,0.41,1.57,shed,glass,40)
            kit.add("block",wall,level+5.67,yaw,0.51,0.63,shed,line.color)
            kit.add("block",head+side*sign*4.4,level,yaw,0.8,0.69,shed,concrete)
            kit.add("block",head+side*sign*4.1,level+0.69,yaw,0.21,0.06,shed,amber)
            kit.add("block",head+side*sign*7.06,level,yaw,2.97,4.39,shed*0.7,0x749291,19)
            kit.add("block",head+side*sign*7.06,level+4.39,yaw,3.14,0.41,shed*0.74,concrete)
        }
        kit.add("block",head,level+6.3,yaw,11.5,0.47,shed+1,0xd8ddd8)
        for i in 0...Int(shed/10) {
            let p=head+axis*((Double(i)/Double(Int(shed/10))-0.5)*(shed-3))
            kit.add("block",p,level+6.77,yaw,8.8,0.34,2.45,glass)
            kit.add("block",p,level+5.82,yaw,10.8,0.52,0.47,steel)
        }
    }
}

extension TrialRailLight {
    /// Track intervals exceed the half-length of a three-car tram, so the
    /// trailing unit can only spill into one adjacent chord at a time.
    static func car(_ line:MetroRail.Line,at reference:Double,offset:Double)->Double {
        let last=line.nodes.count-2
        let i=min(last,max(0,Int(floor(reference))))
        func run(_ j:Int)->Double {simd_distance(line.nodes[j].p,line.nodes[j+1].p)}
        let distance=(reference-Double(i))*run(i)+offset
        if distance<0 && i>0 {return Double(i)+distance/run(i-1)}
        if distance>run(i) && i<last {return Double(i+1)+(distance-run(i))/run(i+1)}
        return Double(i)+distance/run(i)
    }
}
