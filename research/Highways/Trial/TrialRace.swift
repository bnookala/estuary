import Foundation
import simd
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

/// A course takes a whole meadow. Survey a continuous plane, including
/// the infield, along the quieter approaches to the metropolitan area.
enum TrialRace {
    struct Parcel {
        let center,u:Point
        let radius,halfStraight,side,road,level,gx,gz,curb,pressure:Double
        var v:Point { Point(-u.y,u.x) }
        var angle:Double {atan2(u.y,u.x)}
        var north:Double {radius+26}
        var south:Double {radius+108}
        func at(_ x:Double,_ z:Double)->Point {center+u*x+v*z}
        var lap:Double {4*halfStraight+2*Double.pi*radius}
    }

    static func emit(_ tile:CruiseColumn,_ map:Landscape,plan:TrialPlan,mask:inout PlantingMask,
                     clear:inout Clearing,to bytes:inout Data,directory d:inout Directory)->[TrialPlan.View] {
        guard tile.procedural,let streets=d.streetNetwork else {return []}
        var offers=[(Parcel,Double)]()
        func blocked(_ p:Point)->Bool {
            mask.contains(p) || clear.contains(p) || map.isWet(p) || plan.blocked(p)
        }
        var seen=Set<RegionIndex>()
        // Keep the public entrance off residential streets, including
        // otherwise suitable farm roads across from a subdivision.
        var houses=Clearing()
        bytes.withUnsafeBytes { (raw:UnsafeRawBufferPointer) in
            for batch in d.draws where batch.mesh=="residence" && !batch.global && batch.level==0 {
                let f=raw.baseAddress!.advanced(by:batch.offset).assumingMemoryBound(to:Float.self)
                for i in stride(from:0,to:batch.count*16,by:16) {
                    houses.reserve(Point(Double(f[i]),Double(f[i+2])),10)
                }
            }
        }
        for edge in streets.edges where edge.kind == .regional || edge.kind == .connector {
            let axis=edge.b-edge.a, len=simd_length(axis)
            guard len>5 else {continue}
            let samples=max(1,Int(ceil(len/100)))
            for k in 0..<samples {
                let gate=edge.a+axis*((Double(k)+0.5)/Double(samples))
                if max(abs(gate.x),abs(gate.y))>CruiseColumn.width/2-820 {continue}
                let cell=RegionIndex(Int(floor(gate.x/73)),Int(floor(gate.y/73)))
                if !seen.insert(cell).inserted || map.isWet(gate) {continue}
                let along=axis/len, side=Point(-along.y,along.x)
                let residential=stride(from:-90.0,through:90,by:15).contains { x in
                    stride(from:-75.0,through:75,by:15).contains { z in houses.contains(gate+along*x+side*z) }
                }
                if residential {continue}
                let curb=map.ground(gate)+0.22
                for sign in [-1.0,1] {
                    let u=axis*(sign/len), v=Point(-u.y,u.x)
                    if blocked(gate-v*97) || blocked(gate-v*252) {continue}
                    let field=tile.metro.sample(tile.origin+gate,elevation:curb)
                    if field.density>0.36 || field.jobs>0.49 {continue}
                    let town=tile.townCenters.map {max(0,1-simd_distance($0,gate)/12600)}.max() ?? 0
                    let reach=min(1,field.density*1.1+0.53*town+0.17*tile.metro.urbanWeight)
                    guard reach>0.09, town>0.18 || !tile.towns.isEmpty || (field.corridor>0.34 && map.cultivation(gate)>0.46) else {continue}
                    var stream=CitySurvey.Random(state:planKey(gate-v*125,tile.seed))
                    let room=map.cultivation(gate-v*220)
                    for probe in 0..<6 {
                    let scale=probe.isMultiple(of:2) ? 1.0:0.74
                    let radius=(80+reach*34+stream.draw()*21)*scale
                    let straight=(110+reach*58+room*32+stream.draw()*36)*scale
                    let side=straight+radius+24
                    let road=radius+179+Double(probe/2)*112+stream.draw()*39
                    let p=gate-v*road, center=map.ground(p)
                    if blocked(p) || abs(center-curb)>9 {continue}
                    if let air=tile.airport {
                        if air.reserves(p,margin:side+75) ||
                          UrbanFabric.approachLimit(air,center:p,dx:u*side,dz:v*(radius+108))<center+38 {continue}
                    }
                    let gx=(map.ground(p+u*side)-map.ground(p-u*side))/(2*side)
                    let span=radius+26
                    let gz=(map.ground(p+v*span)-map.ground(p-v*span))/(2*span)
                    guard hypot(gx,gz)<0.019 else {continue}
                    var lo=0.0,hi=0.0
                    func ok()->Bool {
                        for z in stride(from:-span,through:span+82,by:31) {
                            for x in stride(from:-side,through:side,by:34) {
                                let q=p+u*x+v*z
                                if blocked(q) {return false}
                                let dh=map.ground(q)-center-x*gx-z*gz
                                lo=min(lo,dh);hi=max(hi,dh)
                                if hi-lo>4.4 {return false}
                            }
                        }
                        return true
                    }
                    if !ok() {continue}
                    let level=center+hi+0.9
                    let gateGap=road-span-82
                    if abs(level+(span+82)*gz-curb)>gateGap*0.069 {continue}
                    let plot=Parcel(center:p,u:u,radius:radius,halfStraight:straight,side:side,
                                    road:road,level:level,gx:gx,gz:gz,curb:curb,pressure:reach)
                    let score=reach+0.33*room+0.15*field.corridor-0.093*(hi-lo)
                    offers.append((plot,score+scale*0.18))
                    }
                }
            }
        }
        selection: for (lot,_) in offers.sorted(by:{$0.1>$1.1}) {
            for z in stride(from:-lot.north,through:lot.south+4,by:4) {
                for x in stride(from:-lot.side,through:lot.side+4,by:4) {
                    let q=lot.at(x,z)
                    if blocked(q) || map.ground(q)>lot.level+lot.gx*x+lot.gz*z-0.10 {continue selection}
                }
            }
            let approach=lot.road-lot.south
            let end=lot.level+lot.gz*lot.south
            for dist in stride(from:0.0,through:approach,by:3) {
                let q=lot.at(0,lot.road-dist)
                let y=blend(lot.curb,end,dist/approach)
                for x in [-6.0,0,6] {
                    let r=q+lot.u*x
                    if (dist>35 && blocked(r)) || map.isWet(r) || map.ground(r)>y-0.05 {continue selection}
                }
            }
            var kit=CivicBatch()
            let key=planKey(lot.center,tile.seed)
            let model=build(lot,key)
            model.emit(to:&kit,center:lot.center,yaw:lot.angle,datum:lot.level,gradeX:lot.gx,gradeZ:lot.gz)
            let mid=lot.at(0,(lot.road+lot.south)/2)
            kit.add("block",mid,end-4.02,lot.angle,11,4,approach,0x807d70,6,rise:lot.curb-end)
            kit.add("surface",mid,end+0.07,lot.angle,10,1,approach,0x565957,30,rise:lot.curb-end)
            let first=d.draws.count
            kit.write(to:&bytes,directory:&d)
            mask.protect(Array(d.draws.dropFirst(first)),bytes)
            for z in stride(from:-lot.north,through:lot.south+12,by:18) {
                for x in stride(from:-lot.side,through:lot.side+12,by:18) {clear.reserve(lot.at(x,z),15)}
            }
            if ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] != nil {
                print("COURSE",map.seed,"lap",Int(lot.lap),"radius",Int(lot.radius),
                      "straight",Int(lot.halfStraight*2),"access",Int(approach))
            }
            return [.init(name:"race",point:lot.at(0,37)+tile.origin,datum:lot.level,angle:lot.angle)]
        }
        return []
    }
}

extension TrialRace {
    static func build(_ q:Parcel,_ key:UInt32)->SiteModel {
        let r=q.radius, h=q.halfStraight
        let w=q.side*2, d=q.north+q.south
        var m=SiteModel(width:w,depth:d,seed:key)
        var rng=CitySurvey.Random(state:key)
        let green=0x749452, turf=0x629046, rail=0xf5f0df, dirt=0xc69765
        let apron=0xbaab91, stone=0xe6d9bc, greenRoof=0x325e55
        m.box(0,(q.south-q.north)/2,-5,w,5,d,green,4)
        // Mowing stripes run uninterrupted beneath the two courses.
        for i in 0..<Int(2*h/16) {
            let x = -h+Double(i)*16+8
            m.plate(x,0,16,2*r-32,i.isMultiple(of:2) ? turf:0x729d51,4,0.035)
        }
        // Radius is the measured path of the horses. Extend the tangents
        // through the outer edge of each bend so the dirt has no slits.
        let turns=Int(ceil(.pi*r/7.8)), step=Double.pi/Double(turns)
        let lane=16+q.pressure*7
        func straight(_ x:Double,_ z:Double,_ a:Double,_ run:Double,_ width:Double,_ y:Double,
                      _ height:Double,_ color:Int) {
            m.box(x,z,y,run,height,width,color,0,0,a)
        }
        for sign in [-1.0,1] {
            straight(0,r*sign,0,2*h,lane,0.04,0.14,dirt)
            straight(0,(r-lane/2-10)*sign,0,2*h,15,0.04,0.11,0x58903d)
            for side in [-1.0,1] {
                let z=(r+side*lane/2)*sign
                straight(0,z,0,2*h,0.34,1.29,0.26,rail)
                for x in stride(from:-h,through:h,by:6.2) {m.box(x,z,0,0.18,1.36,0.19,rail)}
            }
            for i in 0..<turns {
                let a = -Double.pi/2+(Double(i)+0.5)*step
                let c=sign*cos(a), s=sign*sin(a)
                func arc(_ radius:Double,_ width:Double,_ y:Double,_ height:Double,_ tint:Int) {
                    let len=2*(radius+width/2)*tan(step/2)
                    straight(h*sign+radius*c,radius*s,a + .pi/2,len+0.06,width,y,height,tint)
                }
                arc(r,lane,0.04,0.14,dirt)
                arc(r-lane/2-10,15,0.04,0.11,0x58903d)
                for side in [-1.0,1] {
                    let radius=r+side*lane/2
                    arc(radius,0.34,1.29,0.26,rail)
                    m.box(h*sign+radius*c,radius*s,0,0.19,1.35,0.19,rail)
                }
            }
        }
        // Finish judges, infield tote board, and distance markers.
        let finish=h*0.33
        m.plate(finish,r,0.63,lane,0xf4edd3,4,0.21)
        for sign in [-1.0,1] {
            let z=r+sign*(lane/2+0.6)
            m.box(finish,z,0,0.71,6,0.71,rail)
            for y in [1.0,3,5] {m.box(finish,z,y,0.8,1,0.8,0xcd4436)}
        }
        let board=r*0.5
        for x in [-12.0,12] {m.box(x,board,0,1.2,9,1.2,greenRoof)}
        m.box(0,board,6,36,11,2.1,greenRoof)
        m.box(0,board,17,37,0.85,3,stone)
        for k in 0..<10 {
            m.box(Double(k)*3.3-14.85,board+1.09,7,2.9,7,0.19,
                  k.isMultiple(of:2) ? 0xb5683b:0x333432)
        }
        // Exercise ring, stalls and grandstand all share the same apron.
        let seats=Int(5+5*q.pressure+2*rng.draw())
        let west=Double(seats)*8
        let post=r+21
        m.plate(0,r+60,2*q.side-36,90,apron,4,0.12)
        for j in 0..<seats {
            let x=Double(j)*16-west+8
            for tier in 0..<13 {
                let t=Double(tier)
                m.box(x,post+t*1.3,0,15.8,0.9+t*0.59,1.31,
                      tier.isMultiple(of:3) ? stone:0x326b69)
            }
            m.box(x,post+22,0,16,9,10,stone,19)
            m.box(x,post+22,9,16,5.2,12,0x3e636e,40)
            m.box(x,post+22,14.2,16,0.45,13,rail)
            for z in [post+17,post+26] {m.box(x-7.6,z,0,0.73,16.4,0.73,stone)}
            m.box(x,post+13.2,16.55,16.1,0.81,31,rail,0,0,0,rise:-1.76)
            m.box(x-7.6,post+13.2,17.11,0.59,0.73,31,greenRoof,0,0,0,rise:-1.76)
            m.box(x,post+23,17,9.8,0.5,4,0x738d97)
        }
        let stalls=Int((q.side-west-42)/5)
        for i in 0..<stalls {
            let x=west+16+Double(i)*5
            for z in [r+31,r+61,r+90] {
                m.box(x,z,0,5,3.7,9,stone,19)
                m.box(x,z-4.5,0,3,3.1,0.35,0x68513a)
                m.part("gable",x,z,3.7,5.05,1.9,11,greenRoof,3)
            }
        }
        // Public arrival, parking aisles and an unbroken rear service drive.
        m.plate(0,r+75,10,66,0x605f59,4,0.19)
        m.plate(0,r+73,2*q.side-48,9,0x605f59,4,0.2)
        let bay=Int((q.side-49)/3)
        for i in 0..<bay {
            let x = -15-Double(i)*3
            for z in [r+60,r+66,r+81,r+87] {
                m.plate(x,z,2.9,5.8,0x747472,4,0.19)
                if rng.draw()<0.37+q.pressure*0.39 {
                    let paint=[0xa43d2b,0x354953,0x637b88,0xd5c6af,0xe0e2e1][Int(rng.draw()*5)]
                    m.part("saloon",x,z,0.22,1.92,1.48,4.62,paint)
                }
            }
        }
        for x in stride(from:-q.side+20,through:q.side-20,by:16) where abs(x)>12 {
            m.part("crown",x,r+101,0,8,9+rng.draw()*4,8,0x486537,9)
        }
        let ring=min(50,(q.side-west-34)/2)
        let x = -(q.side+west)/2
        m.part("drum",x,r+34,0.12,ring*2,0.21,33,dirt)
        m.part("drum",x,r+34,0.33,ring*2-12,0.22,22,turf)
        for i in 0..<Int(4+q.pressure*7) {
            let px=finish-14-Double(i)*4.6
            let pz=r+(rng.draw()-0.5)*(lane-3)
            m.box(px,pz,1.1,1.85,0.71,0.69,0x683627)
            m.box(px+0.78,pz,1.55,0.49,0.71,0.38,0x683627)
            m.box(px+1.04,pz,2.05,0.76,0.36,0.36,0x683627)
            for a in [-0.65,0.65] {for b in [-0.24,0.24] {
                m.box(px+a,pz+b,0.17,0.14,1.1,0.14,0x382721)
            }}
            let silks=[0xde4833,0x336e93,0xf7cc49,0xebead7][i%4]
            m.box(px,pz,1.72,0.58,0.68,0.48,silks)
            m.part("drum",px+0.12,pz,2.4,0.4,0.38,0.4,silks)
        }
        return m
    }
}
