import Foundation
import simd

/// Hold potential kerbside spaces until the accepted buildings have placed
/// their actual garage aprons. A detached house can still lose its driveway
/// to a clipped corner, in which case the curb stays available.
struct TrialCurb {
    private struct Row {
        let strip:StreetLighting.Strip
        let edge, start, pitch:Double
        let count:Int
        let occupancy:Double
        let seed:UInt32
    }
    private struct Opening {
        let center, axis:Point
        let half:Double
    }
    private var rows=[Row]()
    private var drives=[SIMD2<Int>:[Opening]]()
    private var gardenViews=[TrialPlan.View]()
    private var longest=0.0
    private var gardens=0

    private static func cell(_ p:Point)->SIMD2<Int> {
        SIMD2(Int(floor(p.x/32)),Int(floor(p.y/32)))
    }
    mutating func drive(_ p:Point,_ axis:Point,_ width:Double) {
        if rows.isEmpty {return}
        let d=Opening(center:p,axis:axis,half:width/2)
        drives[Self.cell(p),default:[]].append(d)
    }

    private func available(_ p:Point)->Bool {
        let c=Self.cell(p)
        for x in -1...1 {for y in -1...1 {
            guard let openings=drives[c &+ SIMD2<Int>(x,y)] else {continue}
            for d in openings {
                let v=p-d.center
                if abs(simd_dot(v,d.axis))<d.half+3.3 && abs(simd_dot(v,Point(-d.axis.y,d.axis.x)))<7.4 {
                    return false
                }
            }
        }}
        return true
    }

    // A heavy vehicle can occupy 1.35 m beyond a lane centre at 2.2 m.
    // Leave at least 25 cm between that envelope and a 1.74 m parked car.
    // At 12.5 m the existing simulation opens a second moving lane.
    mutating func offer(_ strip:StreetLighting.Strip,width:Double,profile:StreetMouths.Profile,offset:Double,
                        tile:CruiseColumn,seed:UInt32) {
        let edge=width/2-0.97
        guard width<12.5, edge-0.87>=3.8, abs(strip.rise)<strip.length*0.052,
              abs(strip.bank)<strip.width*0.04 else {return}
        let length=strip.length-1.3
        guard profile.trim(offset-length/2)<0.01, profile.trim(offset+length/2)<0.01 else {return}
        // Measure the ends against the WHOLE approach. Even a short
        // terrain strip next to a stop bar can contain a crosswalk.
        let a=max(-length/2,max(profile.start.negative,profile.start.positive)+10.5-offset)
        let b=min(length/2,profile.run-max(profile.finish.negative,profile.finish.positive)-10.5-offset)
        let n=Int((b-a)/6.4)
        guard n>0 else {return}
        let zone=tile.metro.sample(strip.center+tile.origin,elevation:strip.level)
        let demand=0.48*zone.density+0.39*zone.jobs+0.19*zone.corridor
        guard demand>0.24 else {return}
        let key=planKey(tile.origin+strip.center,seed ^ 0x1fd74651)
        rows.append(Row(strip:strip,edge:edge,start:a,pitch:(b-a)/Double(n),count:n,
                        occupancy:min(0.89,demand),seed:key))
    }

    func finish(origin:Point,to kit:inout CivicBatch,views:inout [TrialPlan.View]) {
        let colors=[0x304353,0xc2cac7,0x983d32,0xe6e4dc,0x39403c,0x305888,0x95754d,0x708685]
        var shown=0, count=0, most=0
        for row in rows {
            let s=row.strip
            var rng=CitySurvey.Random(state:row.seed)
            var filled=0
            for sign in [-1.0,1] {
                let yaw = -atan2(s.axis.x,s.axis.y)+(sign<0 ? .pi:0)
                let center=s.center+s.side*sign*row.edge
                for i in 0..<row.count {
                    let occupied=rng.draw()<row.occupancy
                    let car=Int(rng.draw()*Double(colors.count)) % colors.count
                    let long=4.13+0.55*rng.draw()
                    let offset=row.start+(Double(i)+0.5)*row.pitch
                    let p=center+s.axis*offset
                    guard occupied, available(p) else {continue}
                    let rise=s.rise/s.length*long*sign
                    kit.add("saloon",p,s.height(p)+0.025-rise/2,yaw,1.74,1.45,long,colors[car],
                            0,1,rise:rise,bank:s.bank/s.width*1.74*sign)
                    filled+=1
                }
            }
            count+=filled
            if filled>most || (filled>=6 && shown<6) {
                views.append(.init(name:"curb",point:s.center+origin,datum:s.level,angle:atan2(s.axis.y,s.axis.x)))
                most=max(most,filled)
                shown+=1
            }
        }
        for mark in gardenViews {
            views.append(.init(name:"flowers",point:mark.point+origin,datum:mark.datum,angle:mark.angle))
        }
        if ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] != nil {
            print("KERB",rows.count,"strips",count,"cars",gardens,"flowering borders")
        }
    }

    /// A clipped hedge follows the lawn plane. Flowering shrubs occupy
    /// the remaining strip between the hedge and the public walk.
    static func garden(_ p:Point,axis u:Point,length w:Double,level:Double,cross:Double,
                       grade:Double,key:UInt32,to kit:inout CivicBatch) {
        let yaw=atan2(u.y,u.x), n=Point(-u.y,u.x)
        let h=0.72+Double((key>>9)%8)*0.062
        kit.add("block",p,level-0.06,yaw,w,h,0.62,key&32==0 ? 0x48693c:0x3d6639,
                0,1,rise:grade*0.62,bank:cross*w)
        if key&16 != 0 && w<4.8 {return}
        let bed=p-n*0.82
        let y=level-grade*0.82
        let tones=[0xe8ae3e,0xc74138,0xe78499,0xf1e0ac,0xa481c3]
        let base=Int((key>>15)%UInt32(tones.count))
        let count=min(9,max(2,Int(w/0.82)))
        let span=min(0.89,w/Double(count)*0.92)
        kit.add("block",bed,y+0.045,yaw,w,0.125,0.76,0x704c38,0,1,
                rise:grade*0.76,bank:cross*w)
        for i in 0..<count {
            let x=w*((Double(i)+0.5)/Double(count)-0.5)
            let q=bed+u*x
            let leaf=y+cross*x
            let tint=tones[(base+(i%3==1 ? 1:0))%tones.count]
            kit.add("bedPlant",q,leaf+0.1,yaw,span,0.48,0.68,0x66823f,0,1)
            kit.add("bedPlant",q,leaf+0.38,yaw,span*0.85,0.32,0.56,tint,0,1)
        }
        kit.trialCurb.gardens+=1
        if w>kit.trialCurb.longest || (w>5 && kit.trialCurb.gardenViews.count<5) {
            kit.trialCurb.gardenViews.append(.init(name:"flowers",point:p,datum:level,angle:yaw))
            kit.trialCurb.longest=w
        }
    }
}
