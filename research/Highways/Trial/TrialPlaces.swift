import Foundation
import simd

/// Whole-block uses bid on the same street survey as housing. The available
/// parcel, its actual public frontage and the flight envelope all have vetoes.
struct TrialPlaces {
    enum Use:String, CaseIterable {
        case drum, hall, deck, post, transfer, midway, zoo
    }
    let use:Use
    let center,u:Point
    let level,gx,gz,w,d,h,gap,curb:Double
    let seed:UInt32
    static func plan(_ tile:CruiseColumn,_ map:Landscape,_ survey:CitySurvey,_ graph:CitySurvey.Graph,
                     frontage:HomeFrontage,protected:Set<Int>,setback:(Int)->Double,
                     demand:(Point)->Double,goods:(Point)->Bool,blocked:(Point)->Bool)->[Int:Self] {
        var bids=[Use:[(Int,Double)]](), result=[Int:Self]()
        // Find incompatible neighbours from the actual built blocks. A
        // low value in the density field alone can still mean suburbia.
        var nearby=[RegionIndex:[(Point,Double)]]()
        func cell(_ p:Point)->RegionIndex { RegionIndex(Int(floor(p.x/350)),Int(floor(p.y/350))) }
        for id in graph.occupied {
            let b=survey.blocks[id]
            if b.park || b.industry || b.field.jobs>0.40 || goods(b.center) {continue}
            let extent=b.outline.map{simd_distance(b.center,$0.p)}.max() ?? 0
            nearby[cell(b.center),default:[]].append((b.center,min(extent,150)))
        }
        func buffer(_ p:Point,_ radius:Double)->Double {
            var distance=480.0
            let base=cell(p)
            for x in -2...2 {for z in -2...2 {
                for (q,r) in nearby[base &+ RegionIndex(x,z)] ?? [] where p != q {
                    distance=min(distance,simd_distance(p,q)-0.69*(radius+r))
                }
            }}
            return distance
        }
        func shore(_ p:Point,_ radius:Double)->Double {
            let range=min(340,radius+215)
            for r in [radius+40,range*0.79,range] {
                for i in 0..<12 {
                    let a=Double(i)*Double.pi/6
                    if map.isWet(p+Point(cos(a),sin(a))*r) {return 1-r/(range+1)}
                }
            }
            return -1
        }
        for id in graph.occupied where !protected.contains(id) {
            let b=survey.blocks[id], f=b.field, p=b.center
            if b.park || b.outline.count<3 {continue}
            let draw=Double(planKey(p,b.seed))/4294967296
            if b.outline.count==3 || (b.outline.count==4 && draw<0.11) {
                if !b.industry && !goods(p), let plot=corner(b,tile,map,frontage:frontage,
                     setback:setback,demand:demand(p),blocked:blocked) {
                    result[id]=plot
                    continue
                }
            }
            if draw>0.29 || b.outline.count<4 || blocked(p) {continue}
            let radius=b.outline.map {simd_distance(p,$0.p)}.max() ?? 0
            if radius<30 {continue}
            let access=demand(p), market=0.45*f.density+0.35*f.jobs+0.2*access
            let room=min(1.4,radius/95), jitter=draw*0.53
            if b.industry || goods(p) {
                bids[.post,default:[]].append((id,0.5*f.jobs+0.25*f.corridor+0.3*room+jitter))
                if f.density<0.36 && access<0.42 && simd_distance(p+tile.origin,tile.metro.center)>3000 {
                    let distance=buffer(p,radius)
                    if distance>125 {
                        let rank=0.25*room+0.28*f.corridor+distance/430-0.65*f.density+jitter
                        bids[.transfer,default:[]].append((id,rank))
                    }
                }
            } else {
                if market>0.32 {
                    bids[.hall,default:[]].append((id,market+0.16*room+jitter))
                    bids[.deck,default:[]].append((id,market+0.18*f.corridor+jitter))
                }
                if radius>55 && f.density>0.10 {
                    let nearWater=shore(p,radius)
                    if nearWater>=0 && market>0.15 {
                        bids[.midway,default:[]].append((id,0.32*room+0.38*market+nearWater+jitter))
                    }
                    if radius>75 && f.density<0.57 {
                        let gap=buffer(p,radius)
                        if gap>26 {
                            let green=room-abs(0.30-f.density)+min(0.78,gap/230)
                            bids[.zoo,default:[]].append((id,green+0.26*access+jitter))
                        }
                    }
                }
            }
        }
        var chosen=[Self]()
        // A municipal seat serves the principal employment centre. Major
        // visitor destinations need a regional catchment. Smaller settlements
        // can still support a garage or an industrial collection facility.
        let central=simd_abs(tile.metro.center-tile.origin)
        let core=max(central.x,central.y)<CruiseColumn.width/2
        let residents=tile.populations.values.reduce(0,+)
        for use in Use.allCases where use != .drum {
            if use == .hall && !core && residents<18000 {continue}
            if use == .midway && !core && residents<34000 {continue}
            if use == .zoo && !core && (residents<48000 || tile.metro.hubs.count<6) {continue}
            if use == .post && !core && residents<6000 {continue}
            if use == .transfer && !core && residents<8500 {continue}
            var award=0
            let pool=bids[use] ?? []
            let limit=use == .deck ? min(32,1+pool.count/120):1
            for (id,_) in pool.sorted(by:{$0.1>$1.1}).prefix(300+limit*12) where result[id]==nil {
                let b=survey.blocks[id], p=b.center
                let spacing=use == .deck ? 430.0:1170.0
                if chosen.contains(where:{simd_distance(p,$0.center)<spacing}) {continue}
                let walls=edges(b,setback)
                guard let site=PublicSpace.fit(walls,center:p,seed:b.seed,jobs:b.field.jobs,
                    density:b.field.density,ground:map.ground,blocked:blocked) else {continue}
                let w=site.width, d=site.depth
                let height:Double
                switch use {
                case .hall: guard w>=49,d>=36 else {continue};height=36
                case .deck: guard w>=44,d>=31 else {continue};height=25
                case .midway: guard w>=85,d>=60 else {continue};height=63
                case .zoo: guard w>=107,d>=76 else {continue};height=19
                default: guard w>=63,d>=44 else {continue};height=17
                }
                if let air=tile.airport,UrbanFabric.approachLimit(air,center:p,dx:site.axis*w/2,dz:site.normal*d/2)<site.datum+height+5 {continue}
                let gx=site.gradeX,gz=site.gradeZ
                guard hypot(gx,gz)<0.026 else {continue}
                var accepted=false
                for sign in [1.0,-1] {
                    let v=site.normal*sign, door=p-v*d/2
                    for vertex in b.outline {
                        if (use == .zoo || use == .transfer || use == .midway) &&
                           setback(vertex.incoming)<7.2 {continue}
                        guard let gap=frontage.gap(vertex.incoming,from:door,inward:v,width:7,streetOnly:true) else {continue}
                        let curb=map.ground(door-v*gap)+0.28
                        if abs(curb-(site.datum-gz*sign*d/2))>0.55+0.07*gap {continue}
                        if stride(from:1.0,to:gap-1,by:2).contains(where:{ blocked(door-v*$0) }) {continue}
                        let plot=Self(use:use,center:p,u:site.axis*sign,level:site.datum,gx:gx*sign,
                            gz:gz*sign,w:w,d:d,h:height,gap:gap,curb:curb,seed:b.seed)
                        result[id]=plot
                        chosen.append(plot)
                        award+=1
                        accepted=true
                        break
                    }
                    if accepted {break}
                }
                if award==limit {break}
            }
        }
        return result
    }

    static func edges(_ b:CitySurvey.Block,_ setback:(Int)->Double)->[PublicSpace.Edge] {
        let poly=b.outline
        return poly.indices.map { i in
            let a=poly[(i+poly.count-1)%poly.count].p
            return PublicSpace.Edge(a:a,b:poly[i].p,margin:setback(poly[i].incoming)/2+3.8)
        }
    }

    /// Maximise the inscribed circle in the eroded block. At the optimum
    /// at least three offset support lines can be tight, including on a
    /// narrow four-sided remnant. Refuse ordinary right-angled rectangles.
    static func inscribe(_ walls:[PublicSpace.Edge])->(Point,Double)? {
        guard (3...4).contains(walls.count) else {return nil}
        var n=[Point](), r=[Double]()
        for e in walls {
            let v=e.b-e.a
            guard simd_length(v)>0.1 else {return nil}
            let normal=simd_normalize(Point(-v.y,v.x))
            n.append(normal)
            r.append(simd_dot(e.a,normal)+e.margin)
        }
        if n.count==4 && !n.indices.contains(where:{simd_dot(n[$0],n[($0+1)%4]) < -0.45}) {return nil}
        var radius=0.0, center=Point.zero
        for i in n.indices {
            let j=(i+1)%n.count,k=(i+2)%n.count
            let a=n[j]-n[i], b=n[k]-n[i], t=r[j]-r[i], q=r[k]-r[i]
            let det=a.x*b.y-a.y*b.x
            if abs(det)<1e-7 {continue}
            let p=Point(t*b.y-q*a.y,a.x*q-b.x*t)/det
            let rad=n.indices.map{simd_dot(n[$0],p)-r[$0]}.min()!
            if rad>radius {center=p;radius=rad}
        }
        return radius>0 ? (center,radius):nil
    }
    static func corner(_ b:CitySurvey.Block,_ tile:CruiseColumn,_ map:Landscape,frontage:HomeFrontage,
                       setback:(Int)->Double,demand:Double,blocked:(Point)->Bool)->Self? {
        let f=b.field
        guard !b.park,!b.industry,b.outline.count<=4, f.jobs+f.density+demand>0.62 else {return nil}
        let walls=edges(b,setback)
        guard let (p,r)=inscribe(walls),r>=7.6,r<=32,!blocked(p) else {return nil}
        let height=map.ground(p)
        var high=height
        for k in 0..<20 {
            let a=Double(k)*0.1*Double.pi, u=Point(cos(a),sin(a))
            for scale in [0.5,1.0] {
                let q=p+u*r*scale, y=map.ground(q)
                if blocked(q) || abs(y-height)>1.22 {return nil}
                high=max(high,y)
            }
        }
        let appeal=min(1.0,0.34*demand+0.47*f.jobs+0.36*f.density)
        var h=7+floor(appeal*appeal*r*(0.85+Double(b.seed%19)/12))*3.55
        if let air=tile.airport {
            h=min(h,UrbanFabric.approachLimit(air,center:p,dx:Point(r,0),dz:Point(0,r))-high-4)
        }
        if h<9 {return nil}
        for i in walls.indices {
            let u=simd_normalize(walls[i].b-walls[i].a),v=Point(-u.y,u.x), front=p-v*r
            if let gap=frontage.gap(b.outline[i].incoming,from:front,inward:v,width:3,streetOnly:true) {
                let curb=map.ground(front-v*gap)+0.28
                if abs(high-curb)>0.55+0.065*gap {continue}
                return Self(use:.drum,center:p,u:u,level:high+0.12,gx:0,gz:0,
                            w:2*r,d:2*r,h:h,gap:gap,curb:curb,seed:b.seed)
            }
        }
        return nil
    }
    func emit(_ batch:inout CivicBatch,origin:Point,views:inout [TrialPlan.View]) {
        let angle=atan2(u.y,u.x),v=Point(-u.y,u.x)
        let drive = use == .post || use == .transfer || use == .deck || use == .zoo
        let model=architecture()
        model.emit(to:&batch,center:center,yaw:angle,datum:level,gradeX:gx,gradeZ:gz)
        batch.add("surface",center-v*((d+gap)/2),curb,angle,drive ? 6.6:3,1,gap+0.6,
                  drive ? 0x666666:0xc5bba4,drive ? 6:52,rise:level-gz*d/2-curb+0.085)
        if views.lazy.filter({$0.name==use.rawValue}).prefix(8).count<8 {
            views.append(.init(name:use.rawValue,point:center+origin,datum:level+(use == .drum ? h*0.37:0),angle:angle))
        }
    }
}
