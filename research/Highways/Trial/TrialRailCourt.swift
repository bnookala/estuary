import Foundation
import simd

/// A drive into an elevated station serves a compact taxi court outside
/// the hall. Align the head and crossing to the arriving drive rather than
/// carrying a striped road to a square end in the pedestrian plaza.
enum TrialRailCourt {
    static func landing(_ lane:RegionalRail.Approach,_ stop:RegionalRail.Stop,
                        map:Landscape,kit:inout CivicBatch) {
        let path=lane.route.samples
        guard lane.passenger, let a=path.first,path.count>1, lane.route.length>=13 else {return}
        let u=simd_normalize(path[1].point-a.point), v=Point(u.y,-u.x)
        let yaw = -atan2(u.x,u.y)
        let inward=simd_dot(a.point-stop.p,-stop.side)
        let radius=min(9.6,inward-23,lane.route.length-4)
        guard radius>6.4 else {return}
        let p=a.point
        let grade=(path[1].level-a.level)/path[1].distance
        let rise=grade*2*radius
        let bank=map.ground(p+v*radius)-map.ground(p-v*radius)
        guard abs(bank)<0.5, abs(rise)<0.75 else {return}
        kit.add("surface",p,a.level+0.105+rise/2,yaw + .pi,2*radius,3.65,2*radius,0x686867,59,
                rise:-rise,bank:-bank)
        // The crossing lies between the cab rank and the receiving street.
        let x=radius+1.7
        if lane.route.length>x+5 {
            for n in -5...5 {
                let q=p+u*x+v*(Double(n)*0.63)
                kit.add("surface",q,a.level+0.102+(x-0.92)*grade,yaw,0.34,1,1.84,0xe5dfc7,6,
                        rise:grade*1.84)
            }
        }
    }

    /// Carry the structure and electrical protection across both buffer
    /// stops. Through stations and tile boundaries keep open running tracks.
    static func buffers(_ station:RegionalRail.Stop,_ end:Double,elevated:Bool,
                        kit:inout CivicBatch) {
        let run=end*(station.half-1.1), yaw=atan2(station.axis.y,station.axis.x)
        let level=station.level
        if elevated {
            let p=station.at(run,-5)
            kit.add("block",p,level-1.95,yaw,2.2,3.66,21.2,0x96958c,6)
            kit.add("block",p,level+1.7,yaw,2.27,0.25,21.37,0xdddcd6)
            let length=station.half-94
            for z in [-15.1,5.16] {
                kit.add("block",station.at(end*(94+length/2),z),level-0.2,yaw,
                        length,1.63,0.52,0xb0b1aa,6)
            }
        }
        let post=station.at(run,0)
        for sign in [-1.0,1] {
            let q=post+station.side*sign*4.94
            kit.add("block",q,level,yaw,0.73,7.5,0.73,0x455761)
            let buffer=station.at(end*(station.half-3.45),sign*RegionalRail.gaugeOffset)
            kit.add("block",buffer,level,yaw,1,1.48,3.34,0xb04231)
            kit.add("block",buffer,level+1.48,yaw,1,0.19,3.34,0xeee6c8)
        }
        kit.add("block",post,level+6.86,yaw,1.22,0.88,10.8,0x334c5e)
        kit.add("block",post,level+7.72,yaw,1.38,0.24,11.05,0xd8dcd5)
    }
}

extension MetroRail {
    /// Clearing's 14 m cells include substantial *usable* land around the
    /// viaduct. Within that broad reservation retain a precise exclusion for
    /// supports, canopies, lifts, track tails and the maintenance shed.
    func shopSetbacks()->PavementSetbacks {
        var set=PavementSetbacks()
        func exclude(_ line:Line,tram:Bool) {
            let last=line.nodes.count-1
            for i in 1...last {
                set.street(line.nodes[i-1].p,line.nodes[i].p,halfWidth:tram ? 7:11)
            }
            for i in line.stops {
                let p=line.nodes[i].p,u=line.axis(i)
                let reach=tram ? 31.0:81
                set.street(p-u*reach,p+u*reach,halfWidth:tram ? 14:21)
            }
            for i in [0,last] {
                let p=line.nodes[i].p,u=line.axis(i)*(i==0 ? -1:1)
                let length=tram ? (i==0 ? 30:30+(feeder?.shopLength ?? 0)):MetroRail.Depot.start
                set.street(p,p+u*length,halfWidth:12)
            }
        }
        for line in lines {exclude(line,tram:false)}
        for depot in depots {
            let v=depot.axis*(MetroRail.Depot.length/2)
            set.street(depot.center-v,depot.center+v,halfWidth:19)
        }
        if let feeder {exclude(feeder.line,tram:true)}
        return set
    }
}

extension TrialRailCourt {
    /// Fit an active frontage *inside* a withheld title, behind the same
    /// pavement and parcel checks already made for the rejected building.
    static func kiosk(_ lot:PavementSetbacks.Pad,_ u:Point,_ key:UInt32,pressure:Double,
                      envelope:PavementSetbacks,map:Landscape,kit:inout CivicBatch)->Bool {
        guard pressure>0.42, let pad=envelope.fit(lot,along:u),
              pad.width>8, pad.depth>8 else {return false}
        let v=Point(-u.y,u.x),yaw=atan2(u.y,u.x)
        let w=min(23,pad.width-2),d=min(14,pad.depth-3)
        let p=pad.center+v*((pad.depth-d)/2-0.8)
        let a=u*(w/2),b=v*(d/2)
        let y=[p-a-b,p+a-b,p+a+b,p-a+b].map(map.ground)
        let level=y.max()!+0.17
        guard level-y.min()!<1.1 else {return false}
        let floors=min(4,Int(pressure*Double(2+key%4)+w/23)-1)
        let h=4.1+3.25*Double(max(0,floors))
        if let field=map.airport, UrbanFabric.approachLimit(field,center:p,dx:a,dz:b)<level+h+2 {return false}
        let color=[0xbb8264,0xafb7b8,0xd2c8b5,0x956350,0x88a1a3][Int(key%5)]
        kit.add("block",p,level-1.31,yaw,w,1.31,d,0xabaa9e,6)
        kit.add("block",p,level,yaw,w,4.1,d,0x405a60,2)
        kit.add("block",p-b-v*0.75,level+3.1,yaw,w-0.35,0.4,1.85,key&1==0 ? 0x385e65:0xb4603f)
        if floors>0 {
            let style=FacadeStyle.make(use:.office,neighborhood:.oldTown,seed:key)
            kit.add("block",p,level+4.1,yaw,w,h-4.1,d,color,19,trim:style.encoded())
        }
        kit.add("block",p,level+h,yaw,w+0.42,0.52,d+0.38,0xddd9ce)
        kit.add("block",p,level+h+0.51,yaw,w-0.32,0.06,d-0.32,0x757774)
        kit.add("chiller",p,level+h+0.57,yaw,2.9,1.1,1.82,0xa5a9a1)
        return true
    }
}
