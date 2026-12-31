import Foundation
import simd

/// Intercity expresses already have an independent running road and a
/// 188 m straight passenger platform. Upgrade the busiest halls, without
/// assuming the goods road is free for a second passenger platform.
enum TrialRailExpress {
    static func qualifies(_ s:RegionalRail.Stop,map:Landscape,plan:TrialStationLayout)->Bool {
        guard map.cruise?.procedural == true, s.passenger, s.half>=106,
              plan.demand>=0.58, plan.hallWidth>48 else {return false}
        if let field=map.airport {
            let top=UrbanFabric.approachLimit(field,center:s.at(0,-11),dx:s.axis*99,dz:s.side*12)
            if top<s.level+21 {return false}
        }
        return true
    }

    static func emit(_ s:RegionalRail.Stop,plan:TrialStationLayout,kit:inout CivicBatch) {
        let yaw=atan2(s.axis.y,s.axis.x), level=s.level
        let w=plan.hallWidth, height=9.7+3*plan.demand
        let ivory=0xe3e4db, blue=0x255686, glass=0x57909b, steel=0x455c64
        // A tall glass departure lounge sits over the entrance steps.
        // Offset to the back of the granted hall to shelter the door.
        let hall=s.at(0,-17.4)
        kit.add("block",hall,level+0.98,yaw,w,height-1.1,7.8,glass,40)
        kit.add("block",hall,level+5.8,yaw,w+0.35,0.34,8.3,blue)
        kit.add("block",hall,level+height-0.12,yaw,w+0.4,0.39,8.5,ivory)
        let bays=Int(w/4.3)
        for i in 0...bays {
            let x=(Double(i)/Double(bays)-0.5)*(w-0.26)
            kit.add("block",s.at(x,-21.37),level+0.98,yaw,0.28,height-1,0.32,ivory)
        }
        kit.add("block",s.at(0,-21.49),level+0.99,yaw,w*0.33,3.62,0.13,0x263e50)
        kit.add("block",s.at(0,-21.86),level+4.65,yaw,w*0.56,0.4,1.23,ivory)
        // A swept, ribbed roof cantilevers from the platform. Its short
        // glazed ridge peaks at the hall and falls towards the open ends.
        // Each bay changes pitch independently along and across the tracks.
        let n=Int(6+plan.demand*3), dx=92/Double(n)
        let folds=[(-13.3,0.0),(-10.4,1.6),(-7.3,2.4),(-5.1,2.6),(-1.0,1.8),(0.0,1.25)]
        let base=level+8.25
        func crest(_ x:Double)->Double {
            (height-7.55)*max(0,1-pow(x/92,2))
        }
        for i in -n...n {
            let x=Double(i)*dx, rise=crest(x)
            kit.add("block",s.at(x,-10.35),level+0.98,yaw,0.44,7.85+rise,0.59,steel)
            for j in 1..<folds.count {
                let (a,h)=folds[j-1], (b,k)=folds[j]
                // Local +Z is the street side, the opposite of s.side.
                let mid=(a+b)/2, start=base+rise+k
                kit.add("block",s.at(x,mid),start-0.68,yaw,0.58,1.13,b-a+0.02,ivory,rise:h-k)
                if i<n {
                    kit.add("block",s.at(x+dx/2,mid),start+(crest(x+dx)-rise)/2,yaw,dx+0.04,0.29,b-a+0.02,
                            j==3 ? glass:ivory,rise:h-k,bank:crest(x+dx)-rise)
                }
            }
        }
        let contact = -RegionalRail.gaugeOffset
        kit.add("block",s.at(0,contact),level+5.78,yaw,197,0.08,0.08,steel)
        for x in stride(from:-88.0,through:88,by:22) {
            kit.add("block",s.at(x,-9.45),level+0.98,yaw,0.21,5.73,0.26,steel)
            kit.add("block",s.at(x,-5.63),level+6.53,yaw,0.18,0.19,7.9,steel)
            kit.add("block",s.at(x,contact),level+5.78,yaw,0.09,0.82,0.09,steel)
        }
        // Screen doors leave the existing stopping mark and running gauge
        // intact. The service colour repeats on the departure board.
        for i in -8...8 {
            let x=Double(i)*10.6
            kit.add("block",s.at(x,-5.49),level+0.99,yaw,7.8,1.26,0.22,glass,40)
            kit.add("block",s.at(x,-5.49),level+2.25,yaw,7.84,0.2,0.24,blue)
        }
    }
}

enum TrialRailSurvey {
    static func views(_ tile:CruiseColumn,_ map:Landscape,_ directory:Directory)->[TrialPlan.View] {
        var result=[TrialPlan.View]()
        func mark(_ name:String,_ q:Point,_ level:Double,_ u:Point) {
            result.append(.init(name:name,point:tile.origin+q,datum:level,angle:atan2(u.y,u.x)))
        }
        if let tram=directory.metroRail?.feeder {
            let line=tram.line, last=line.nodes.last!
            let axis=line.axis(line.nodes.count-1)
            mark("light-depot",last.p+axis*(tram.shopLength/2+30),last.y,axis)
            for i in line.stops {
                mark("light-rail",line.nodes[i].p,line.nodes[i].y,line.axis(i))
            }
        }
        let stops=directory.regionalRail?.stops ?? []
        for (i,s) in stops.enumerated() where s.passenger {
            let end=i==0 ? -1.0:i==stops.count-1 ? 1.0:0.0
            let plan=TrialStation.regional(s,map:map,end:end)
            if TrialRailExpress.qualifies(s,map:map,plan:plan) {
                mark("high-speed",s.at(0,-9),s.level,s.axis)
            }
        }
        return result
    }
}
