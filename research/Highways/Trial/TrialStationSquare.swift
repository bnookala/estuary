import Foundation
import simd

/// A regional shop grant reserves 23 m of frontage. Pool adjacent titles
/// only on the same side of an entrance. No building crosses a refused lot
/// or the station drive. Measure each end of the street independently.
enum TrialStationSquare {
    static func emit(_ stops:[RegionalRail.Stop],_ grants:[Point],map:Landscape,kit:inout CivicBatch) {
        for stop in stops where stop.passenger {
            let u=stop.axis
            let sites=grants.filter {
                abs(simd_dot($0-stop.p,stop.side)+57)<0.1 && abs(simd_dot($0-stop.p,u))<stop.half
            }
            if sites.isEmpty {continue}
            let demand=TrialStation.regional(stop,map:map,end:0).demand
            func market(_ sign:Double)->Double {
                let q=stop.at(210*sign,-210)
                let activity=map.cruise.map { TrialStation.load($0,q,map.ground(q)) } ?? 0
                let frontage=sites.filter{simd_dot($0-stop.p,u)*sign>0}.count
                return activity+0.09*Double(frontage)-min(0.45,abs(map.ground(q)-stop.level)/60)
            }
            let busy=market(1)>market(-1) ? 1.0:-1.0
            for sign in [-1.0,1] {
                let side=sites.filter{simd_dot($0-stop.p,u)*sign>0}.sorted {
                    simd_dot($0-$1,u)*sign<0
                }
                var start=0
                while start<side.count {
                    var end=start
                    let elevated=stop.level-map.ground(stop.p)>7
                    while end+1<side.count && simd_distance(side[end],side[end+1])<23.1 {
                        if elevated && abs(map.ground(side[end+1])-map.ground(side[start]))>0.65 {break}
                        end+=1
                    }
                    let p=(side[start]+side[end])/2
                    let width=simd_distance(side[start],side[end])+22.6
                    let value=min(1,0.56*demand+0.44*max(0,market(sign)))
                    let depth=elevated ? 28.0:38.8
                    let center=p+stop.side*(depth/2-13.5)
                    var low=map.ground(center)
                    for x in [-width/2,width/2] {
                        for z in [-depth/2,depth/2] {
                            low=min(low,map.ground(center+u*x+stop.side*z))
                        }
                    }
                    let base=elevated ? map.ground(p)+0.22:stop.level-0.04
                    let yaw=atan2(u.y,u.x), bottom=min(low-1,base-0.6)
                    kit.add("block",center,bottom,yaw,width,base-bottom,depth,0xb1a997,6)
                    let key=planKey(p,map.seed)
                    let edge=sign*width/2
                    var open=width
                    let marketSide=sign==busy
                    let heightLimit=map.airport.map {
                        UrbanFabric.approachLimit($0,center:center,dx:u*(width/2),dz:stop.side*(depth/2))-base
                    } ?? Double.infinity
                    // A street hotel needs a wide, level through entrance and
                    // a rear delivery yard. Leave the inner corner public.
                    let hotel=min(width-13,32+22*value)
                    if marketSide && depth>37 && hotel>36 && heightLimit>32 {
                        let q=center+u*(edge-sign*hotel/2)
                        let inn=SiteModel.streetHotel(width:hotel,depth:depth-0.4,seed:key,floors:3+Int(value*4))
                        inn.emit(to:&kit,center:q,yaw:yaw,datum:base+0.03)
                        open-=hotel
                    } else if width>33 && heightLimit>12 && (value>0.14 || marketSide) {
                        let w=min(width-15,14+value*width*0.56)
                        let d=10+value*6
                        let q=center+u*(edge-sign*(w/2+0.6))-stop.side*(depth/2-d/2-1.5)
                        let h=min(heightLimit-4,4.6+3.35*floor(value*(marketSide ? 4:2)))
                        let style=FacadeStyle.make(use:.office,neighborhood:.oldTown,seed:key)
                        kit.add("block",q,base,yaw,w,4.6,d,0x4e666f,2)
                        if h>4.6 {
                            kit.add("block",q,base+4.6,yaw,w,h-4.6,d,style.color.rgb,19,trim:style.encoded())
                        }
                        kit.add("hip",q,base+h,yaw,w+0.6,2.63,d+0.6,key & 4 == 0 ? 0x506461:0x9c5540,3)
                        let front=q+stop.side*(d/2+1.6)
                        kit.add("block",front,base+3.15,yaw,w,0.38,3.5,0xe3d7c5)
                        let bays=max(2,Int(w/7))
                        for j in 0...bays {
                            let x=(Double(j)/Double(bays)-0.5)*(w-1)
                            kit.add("block",front+u*x+stop.side*1.2,base,yaw,0.3,3.17,0.3,0x555e60)
                        }
                        open-=w+1.2
                    }
                    let court=center-u*(sign*(width-open)/2)
                    let field=court-stop.side*(depth/2-6.5)
                    kit.add("surface",field,base+0.04,yaw,open-2,1,10.5,0x80975f,4)
                    let trees=max(1,Int(open/8))
                    for j in 0..<trees {
                        let x=open*((Double(j)+0.5)/Double(trees)-0.5)
                        let q=field+u*x
                        kit.add("crown",q,base+0.06,yaw,6.3,8.6,6.3,0x5a7d40,9)
                        kit.add("bench",q+stop.side*4.1,base+0.15,yaw,2.5,1.2,0.83,0x9e714a,0,1)
                    }
                    // Cover only as many waiting bays as fit beside the walk.
                    let cover=min(open-4,8+18*value)
                    let shelter=court+stop.side*(depth/2-6.3)
                    kit.add("barrel",shelter,base+3.47,yaw,cover,1.15,5.3,0x497579)
                    for x in [-cover/2+0.75,cover/2-0.75] {
                        let q=shelter+u*x
                        kit.add("block",q,base,yaw,0.32,3.52,0.52,0x455354)
                        kit.add("block",q,base+3.25,yaw,0.32,0.24,5.14,0xbab3a3)
                    }
                    kit.add("bench",shelter,base+0.04,yaw,3.3,1.3,0.8,0x7e583d,0,1)
                    if open>25 && !elevated {
                        let p=court+stop.side*(depth/2-1.99)
                        kit.add("surface",p,base+0.04,yaw,open-0.3,1,4,0x626261,6)
                        kit.add("coach",p,base+0.07,yaw+sign * .pi/2,2.6,3.12,12,0x307a88)
                    }
                    if ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] != nil {
                        print("SQUARE",stop.name,sign,"frontage",width,"court",open,"demand",value)
                    }
                    start=end+1
                }
            }
        }
    }
}
