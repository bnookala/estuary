import Foundation
import simd
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

extension TrialAir {
    /// Halls size themselves to their own gate load and the approach spacing.
    /// All projections over the gate line remain above the passenger bridges.
    static func ticketHall(_ air: Airfield,_ x: Double,_ root: Double,_ depth: Double,
                           _ pitch: Double,_ n: Int,_ primary: Bool,
                           _ length: Double,_ pier: Double,_ rise: Double,_ finger: Bool) {
        let hall = Point(x,root+depth/2)
        let width = min(pitch-45,(primary ? 124:86)+length*0.245)
        let tint = air.liveries[(n+Int(air.plan.seed%5))%air.liveries.count]
        let roof = (primary ? 18.0:12)+length/52
        air.box(hall,0.21,width,roof,depth,air.glass,0,40)
        for h in [0.3,7.0,roof-2] {air.box(hall,h,width+2.1,1.7,depth+1.6,0xd1d7d3)}
        air.box(hall,roof,width+6,1,depth+4,tint)
        let bays = Int(width/21)
        if primary && width>1.81*depth {
            air.part("timberCanopy",hall,roof+1,width+22,depth*0.22,depth+28,0xbe8044)
        } else if !primary && width<1.93*depth {
            // A short wing needs a few clear spans over the desks. The
            // barrel runs along the counters. Fit the skylights between
            // ribs so a low approach still shows their glazed crowns.
            let rows=max(2,Int((depth/(pier*0.88)).rounded()))
            let bay=(depth+8)/Double(rows)
            let lights=max(2,Int(width/45))
            let step=(width-12)/Double(lights)
            for j in 0..<rows {
                let q=Point(x,root-4+bay*(Double(j)+0.5))
                let lift=bay*0.19
                let overhang=4+Double(j)*1.6
                air.part("barrel",q,roof+1,width+overhang,lift,bay-0.3,air.white)
                for i in 0..<lights {
                    let at=q+Point((Double(i)-0.5*Double(lights-1))*step,0)
                    air.box(at,roof+lift,step-3,1.6,bay*0.23,air.glass)
                }
            }
        } else {
            let span = (width+9)/Double(bays)
            for j in 0..<bays {
                let t = (Double(j)+0.5)/Double(bays)
                let p = hall+Point((t-0.5)*(width+9),0)
                let f = sin(t * .pi)
                let h = 5.4+(primary ? 12:5)*f
                let w = depth+5+16*f
                air.part("barrel",p,roof+1,span-0.2,h,w,air.white)
                air.part("barrel",p,roof+1.9,span*0.34,h,w-5,air.glass)
                air.box(Point(p.x,root+depth+3),0.1,1.3,roof,1.3,air.metal)
            }
        }
        guard finger else {return}
        let at = Point(x,root-length/2)
        air.box(at,0.22,pier,rise,length,0x3d6877,0,40)
        for y in [0.3,rise/2,rise-1] { air.box(at,y,pier+1.2,1.1,length+1,air.metal) }
        air.box(at,rise,pier+4,1.1,length,air.white)
        air.part("barrel",at,rise+1.1,pier*0.63,5,length,0x527e8a)
        let ribs = max(2,Int(length/21))
        for i in 0...ribs {
            let q = Point(x,root-length*Double(i)/Double(ribs))
            air.part("barrel",q,rise+1.12,pier*0.71,5.7,1.45,air.white)
        }
        let lounge = Point(x,root-length+18)
        let diameter = pier + 14
        if !primary && length>pier*6 {
            air.box(lounge,rise+1,pier+6,6.5,36,air.glass,0,40)
            air.box(lounge,rise+7.5,pier+10,1.4,41,air.white)
            air.box(lounge,rise+8.9,pier,0.7,31,tint)
        } else {
            for (base,h,d,color) in [(rise+1,6.5,diameter,0x355a66),(rise+7.5,1.8,diameter+3,air.white),
                                (rise+9.3,1.2,diameter-12,air.glass),(rise+10.5,1.1,diameter-23,air.white)] {
                air.part("drum",lounge,base,d,h,d,color)
            }
        }
        let sign = Point(x,root-25)
        air.box(sign,rise+1,pier+4,7.5,46,air.glass,0,40)
        air.box(sign,rise+8.5,pier+7,1.3,46,tint)
        air.mark(String(n),at:sign,angle:0,level:rise+9.95)
    }

    static func serviceCourt(_ air: Airfield,_ p: Point,_ width: Double,_ depth: Double) {
        air.pad(p,width,depth,0x6b7371,0.29)
        for edge in [-1.0,1] {
            air.line(p+Point(edge*width/2,-depth/2),p+Point(edge*width/2,depth/2),0.78,air.white,0.32)
            for j in 0..<Int(depth/22) {
                let y = p.y-depth/2+11+22*Double(j)
                air.part("van",Point(p.x+edge*(width/2-8),y),0.31,2.7,2.9,6.6,air.white,.pi/4)
            }
        }
        guard width>57 else { return }
        let span = min(width-38,51)
        air.box(p,0.3,span,4,depth*0.7,0x8d9c9e)
        air.box(p,4.3,span+2,0.8,depth*0.7+2,air.white)
        for i in -1...1 {
            air.box(p+Point(0,Double(i)*depth*0.2),5.1,span*0.62,0.8,depth*0.14,0x536f82)
        }
    }

    /// The patrol lane follows the usable boundary. Leave a gap for the
    /// boulevard, keep buildings behind the apron and keep approach lights
    /// low and inside the reserved pad even on staggered runways.
    static func perimeter(_ air: Airfield,_ strips: [Strip],_ doors: Double,
                          _ left: Double,_ right: Double) {
        let extent = air.plan.halfSize
        let x = extent.x-55, front = extent.y-55
        let back = -front
        for side in [-1.0,1] {
            let path = [Point(side*62,front),Point(side*(x-90),front)]
                + air.arc(Point(side*(x-83),front),Point(side*x,front),Point(side*x,front-80))
                + air.arc(Point(side*x,back+80),Point(side*x,back),Point(side*(x-80),back))
                + [Point(0,back)]
            for (a,b) in zip(path,path.dropFirst()) {
                air.line(a,b,8,air.asphalt,0.25)
                let offset = (side>0 ? 1.0:-1.0)*simd_normalize(Point(a.y-b.y,b.x-a.x))*6
                let delta = b-a
                air.box((a+b)*0.5+offset,0.15,simd_length(delta)+0.6,2.2,0.46,0x5b6763,atan2(delta.y,delta.x))
            }
            air.line(Point(side*x,doors+56),Point(side>0 ? right:left,doors+56),13,air.asphalt,0.23)
            for strip in strips {
                let end = side<0 ? strip.start:strip.end
                let run = min(675,x-side*end-25)
                for s in stride(from:30.0,to:run,by:30) {
                    let q = Point(end+side*s,strip.z)
                    air.box(q,0.59,s==300 ? 2:1.15,0.68,s==300 ? 29:4,0xfff4d5,0,71)
                }
            }
        }
    }

    /// A low-speed street with marked lanes and sparse vehicles. Each
    /// connection is generated from its two real endpoints.
    static func drive(_ air: Airfield,_ a: Point,_ b: Point,_ width: Double) {
        let length = simd_distance(a,b)
        guard length>1 else { return }
        let axis = (b-a)/length
        let v = Point(-axis.y,axis.x)
        air.line(a,b,width+3,0x969993,0.18)
        air.line(a-axis,b+axis,width,0x454c4e,0.27)
        let yaw = atan2(axis.y,axis.x)+Double.pi/2
        for sign in [-1.0,1] {
            let q = v*(sign*(width*0.5-0.69))
            air.line(a+q,b+q,0.46,air.white,0.33)
        }
        if length>45 {
            for u in stride(from:12.0,to:length-11,by:16) {
                let p = a+axis*u
                air.line(p-axis*3,p+axis*3,0.55,air.white,0.33,1)
            }
            for u in stride(from:22.0,to:length-25,by:63) {
                let sign = air.bits(2)==0 ? -1.0:1
                let p = a+axis*(u+Double(air.bits(18)))+v*(width*sign*0.24)
                let bus = width>=13 && air.bits(5)==0
                air.part(bus ? "coach":"saloon",p,0.29,bus ? 2.8:2,bus ? 3.2:1.61,bus ? 11:4.6,
                         air.liveries[air.bits(7)],yaw+(sign<0 ? .pi:0))
            }
        }
    }

    static func trees(_ air: Airfield,_ a: Point,_ b: Point,_ interval: Double = 18) {
        let count = Int(simd_distance(a,b)/interval)
        guard count>0 else { return }
        for i in 0..<count {
            let f = (Double(i)+0.5)/Double(count)
            let p = a+(b-a)*f
            let size = 8.0+Double(air.bits(8))
            air.part("crown",p,0.25,size,size*1.12,size,air.bits(2)==0 ? 0x557f45:0x476d3d,0,9)
        }
    }

    private static func bridge(_ air: Airfield,_ a: Point,_ b: Point,_ width: Double=11) {
        let span = simd_distance(a,b)
        guard span>0.5 else { return }
        let axis = (b-a)/span, theta = atan2(axis.y,axis.x)
        let p = (a+b)/2
        air.box(p,9.3,span,1,width,air.metal,theta)
        air.box(p,10.3,span,4.4,width-1.7,air.glass,theta,40)
        air.box(p,14.7,span,0.88,width+1,air.white,theta)
        for run in stride(from:9.0,to:span-1,by:14) {
            air.box(a+axis*run,15.58,10,0.21,width*0.54,0x477584,theta)
        }
    }

    /// An airport shuttle terminates at the gate hall and the remote transfer
    /// court. It runs above the median and does not claim a regional rail link.
    private static func shuttle(_ air: Airfield,_ gallery: Point,_ curb: Double,
                                _ street: Double,_ stations: [Double],_ demand: Double) {
        let head = street+38
        let end = (stations.last ?? street)-48
        guard end-head>254, demand>0.46 else { return }
        bridge(air,gallery,Point(0,head))
        let length = end-head
        let center = Point(0,(head+end)/2)
        air.box(center,7.8,19,1.8,length,0xa2acac)
        for side in [-1.0,1] {
            air.pad(center+Point(side*6.4,0),4.4,length,0x656664,9.65,0,7)
            air.box(center+Point(side*9.25,0),9.5,0.5,1.3,length,air.white)
        }
        for y in stride(from:head+3,to:end,by:38) {
            guard stations.allSatisfy({ abs($0-y)>17 }) else { continue }
            air.box(Point(0,y),0.1,4,7.7,3,0xa4aeac)
            air.box(Point(0,y),6.8,15,1,3,air.metal)
        }
        let size = min(126.0,length*0.32)
        for side in [-1.0,1] {
            let y = side<0 ? head+size*0.5:end-size*0.5
            let tint = side<0 ? 0x177e85:0xbe693f
            air.box(Point(0,y),9.6,9,1.05,size,0xd3ccba)
            air.model.append(.platformRoof(length:size-10,depth:10,color:tint,terminus:true),
                             at:0,y,y:10.65,yaw:.pi/2)
            for i in 0..<Int((size-3)/19) {
                let q = Point(6.4*side,y-size/2+13+Double(i)*19)
                air.part("railcar",q,9.8,3,3.8,18.2,tint)
            }
            let gate = Point(0,y+side*(size/2-12))
            air.box(gate,9.6,30,7,19,air.glass,0,40)
            air.part("barrel",gate,16.6,34,5,21,air.white)
            if side>0 {
                bridge(air,Point(-53,gate.y),Point(53,gate.y))
                for side in [-1.0,1] {
                    let p = Point(side*53,gate.y)
                    air.box(p,0.2,13,16.4,17,air.glass,0,40)
                    air.box(p,16.6,15,1.1,19,tint)
                    air.pad(p,23,32,0xbab6a6,0.21)
                    let last = air.plan.halfSize.y-55
                    air.line(p,Point(p.x,last),5,air.metal,0.21)
                    let depot=Point(side*102,gate.y+14)
                    air.pad(depot,64,46,0x8a9190,0.24)
                    drive(air,depot,Point(depot.x,last),10)
                    air.line(p,Point(depot.x,gate.y),5,air.metal,0.27)
                    air.part("coach",depot+Point(19,0),0.31,2.8,3.4,13,tint)
                    air.part("barrel",depot+Point(0,-15),4.2,43,2.4,10,air.white)
                    for dx in [-17.0,17]{air.box(depot+Point(dx,-15),0.25,0.8,4,0.8,air.metal)}
                }
            }
        }
    }

    /// A garage gets a sheltered crossing over the curb. Elsewhere on the
    /// loop, distribute passengers between bus bays and short-stay lots.
    static func transfer(_ air: Airfield,_ x: Double,_ target: Double,
                         _ width: Double,_ depth: Double,_ y: Double,
                         _ loading: Forecourt,_ street: Double,_ demand: Double,_ terminal: Int) {
            let p=Point(x,y)
            let sign=(x<target ? -1.0:1)
            drive(air,Point(x,street),Point(x,y+depth/2-4),11)
            if sign<0 && demand>0.6 {
                let decks = Int(3+demand*3)
                let roof = 3.6*Double(decks)+1.5
                air.box(p,0.2,width,roof-1,depth,0x414f59)
                for level in 0...decks {
                    air.box(p,Double(level)*3.6+0.21,width+2,1.3,depth+1.7,air.metal)
                }
                air.pad(p,width-3,depth-4,0x586364,roof+0.12)
                for side in [-1.0,1] {
                    air.box(p+Point(side*(width/2-7),0),0.3,12,roof+4,24,air.glass,0,40)
                    for j in 0..<Int((width-40)/7) {
                        let car = p+Point(21+Double(j)*7-width/2,side*depth*0.32)
                        air.part("saloon",car,roof+0.18,1.9,1.5,4.7,air.liveries[air.bits(7)])
                    }
                }
                // Fit a short-stay roof aisle between the lift cores.
                // The eye-level bridge must reach the actual hall even
                // when a second curb shifts the garage away from it.
                let run=width-40
                air.pad(p,run,0.5,air.white,roof+0.15)
                for i in 0..<Int(run/7) {
                    let q=p+Point(Double(i)*7-run/2,0)
                    for sign in [-1.0,1] {
                        air.box(q+Point(0,sign*depth*0.32),roof+0.16,0.41,0.12,8,air.white)
                    }
                }
                if depth>63 {
                    let panels=max(1,Int(run/23))
                    let bay=run/Double(panels)
                    for j in 0..<panels {
                        let x=(Double(j)+0.5)*bay-run/2
                        for side in [-1.0,1] {
                            let q=p+Point(x,side*depth*0.19)
                            air.box(q,roof+0.12,0.69,3.2,0.69,air.metal)
                            air.box(q,roof+3.32,bay-0.5,0.56,8.2,0x385575)
                            air.box(q,roof+3.89,bay-0.5,0.15,0.45,air.white)
                        }
                    }
                }
                bridge(air,Point(target,loading.near-68),Point(x,y-depth/2+2))
            } else {
                let seed = UInt32(air.bits(1<<24))
                let lot: SiteModel
                if (terminal%2==0 || width>147) && demand>0.6 {
                    lot = sign<0 ? .busDepot(width:width,depth:depth,seed:seed):
                                   .taxiDepot(width:width,depth:depth,seed:seed)
                } else {
                    lot = .parking(width:width,depth:depth,seed:seed)
                }
                air.model.append(lot,at:x,y,y:0.25,yaw:.pi)
            }
            let z = loading.far+21
            air.line(Point(x,loading.far+14),Point(x,y-depth/2+1),7.2,0xc5bfab,0.29)
            trees(air,Point(x-width/2,z),Point(x-14,z),14)
            trees(air,Point(x+14,z),Point(x+width/2,z),14)
    }

    private enum Use { case lodging, interchange, freight, fuel, solar, basin, motorPool }

    /// Size workshops by available truck court and load, then fit roof lights,
    /// bays, trailers and a setback from the through street.
    private static func warehouse(_ air: Airfield,_ p: Point,_ width: Double,_ depth: Double,
                                  _ key: UInt32) {
        let w = width*(key&2 == 0 ? 0.85:0.61)
        let d = min(depth*(key&4 == 0 ? 0.67:0.43),w*0.93)
        let center = Point(p.x,p.y+(depth-d)/2-8)
        let h = 9+Double(key%9)
        let paint = [0x9ba99b,0x95a5af,0xb89974,0x98928b][Int(key%4)]
        air.pad(p,width,depth,0x808786,0.225)
        air.box(center,0.25,w,h,d,paint,0,13)
        air.box(center,h+0.25,w+2,1.3,d+2,0xdadbd6)
        let high = key&8==0
        if high {
            let shed = Point(center.x-w*0.29,center.y)
            air.box(shed,h+1.5,w*0.36,6,d*0.86,0x7b8d93,0,13)
            air.box(shed,h+7.5,w*0.37,1.4,d*0.89,0xe0dfd5)
        }
        if width-w>59 && depth>104 {
            let office = Point(p.x+width/2-14,p.y-depth*0.24)
            air.box(office,0.3,23,13,depth*0.44,air.glass,0,40)
            air.box(office,13.3,25,1.4,depth*0.44+2,paint)
            for j in 0...2 {
                let q = Point(office.x,center.y+Double(j-1)*13)
                air.part("container",q,0.26,14,3.6,2.5,air.liveries[air.bits(7)])
                air.part("container",q+Point(0,4),0.26,14,3.6,2.5,air.white)
            }
        }
        let bays = max(2,Int(w/19))
        let pitch = w/Double(bays)
        let door = center.y-d/2
        air.box(Point(p.x,door-2),h-1.2,w,1,6,0x3e696e)
        for i in 0..<bays {
            let x = p.x-w/2+pitch*(Double(i)+0.5)
            if high && x<center.x-w*0.07 {
                air.box(Point(x,center.y),h+8.9,4.2,0.7,d*0.7,0x63848a)
            } else if key&1==0 {
                air.box(Point(x,center.y),h+1.55,4.1,0.92,d*0.81,0x7a98a1)
            } else {
                air.part("barrel",Point(x,center.y),h+1.55,pitch-0.4,4.9,d,air.roof)
                air.box(Point(x,center.y),h+6.3,2.4,0.8,d*0.83,air.glass)
            }
            air.box(Point(x,door-0.8),0.3,7,5.6,1.6,0x394345)
            if air.bits(8)<5 {
                air.part("container",Point(x,door-9),1.1,13,3.1,2.6,
                         air.bits(3)==0 ? air.liveries[air.bits(7)]:air.white,.pi/2)
                air.box(Point(x,door-17.5),0.28,3,3,4,paint)
            }
        }
    }

    private static func utility(_ air: Airfield,_ p: Point,_ width: Double,_ depth: Double,
                               _ use: Use) {
        switch use {
        case .fuel:
            air.pad(p,width,depth,0x949993,0.22)
            let n = max(2,Int(width/80)), m = max(1,Int(depth/81))
            let dia = 0.71*min(width/Double(n),depth/Double(m))
            for i in 0..<n {
                for j in 0..<m {
                    let x = p.x + width*((Double(i)+0.5)/Double(n)-0.5)
                    let y = p.y + depth*((Double(j)+0.5)/Double(m)-0.5)
                    let q = Point(x,y)
                    air.part("drum",q,0.29,dia,18,dia,0x9da7a7)
                    air.part("drum",q,18.29,dia+1,1.9,dia+1,air.white)
                    air.part("drum",q,20.19,dia-7,0.5,dia-7,air.metal)
                }
            }
        case .solar:
            for y in stride(from:p.y-depth/2+9,to:p.y+depth/2-5,by:17) {
                for x in stride(from:p.x-width/2+28,to:p.x+width/2-20,by:51) {
                    air.model.box(x,y,3.2,46,0.52,10,0x39587b,rise:-4.5)
                    air.box(Point(x,y),0.2,0.9,3,0.9,0x60686b)
                }
            }
        default:
            // Detention landscaping remains outside the operating airfield.
            air.part("drum",p,0.08,width,0.14,depth,0xc0b999)
            air.part("drum",p,0.22,width-12,0.15,depth-12,0x76a5aa)
            for i in 0..<25 {
                let theta = Double(i)*2*Double.pi/25
                let q = p+Point(cos(theta)*(width/2+9),sin(theta)*(depth/2+9))
                air.part("crown",q,0.15,12,11,12,0x57703b,0,9)
            }
        }
    }

    /// Survey each frontage independently. Rail access makes a hotel or a
    /// shuttle court useful. Freight operators value a truck entrance near
    /// the cargo sheds. Distant low-demand strips can stay undeveloped.
    private static func develop(_ air: Airfield,_ sign: Double,_ near: Double,_ far: Double,
                                _ road: Double,_ limit: Double,_ demand: Double,
                                _ passenger: Bool,_ rng: inout CitySurvey.Random,_ tanks: inout Bool) {
        let span = far-near, run = limit-road
        guard span>171,run>134 else { return }
        let widthGoal = passenger ? 185+181*rng.draw():268+225*rng.draw()
        let count = max(1,Int(span/widthGoal))
        var edges = [near]
        for i in 1..<count {
            let offset = (rng.draw()-0.5)*0.28
            edges.append(near+(Double(i)+offset)*(span/Double(count)))
        }
        edges.append(far)
        var basin = false, solar = false
        for i in 0..<count {
            let lo = edges[i], hi = edges[i+1]
            let x = sign*(lo+hi)*0.5
            let close = abs(x)<890 && passenger
            let q = rng.draw()
            let use: Use
            if close && i==0 {
                use = q<0.43 ? .interchange:.lodging
            } else if close {
                use = q<0.36 ? .lodging:q<0.62 ? .interchange:.motorPool
            } else if sign>0 && !tanks && lo>1630 && run>206 && demand>0.55 {
                use = .fuel
                tanks = true
            } else if q<0.35+0.10*demand || run<148 {
                use = .freight
            } else if q<0.59 && !solar {
                use = .solar
                solar = true
            } else if q<0.70 && !basin && hi-lo>239 && run>225 {
                use = .basin
                basin = true
            } else if q<0.88 {
                use = .motorPool
            } else {
                continue
            }
            let width = min(313,(hi-lo-39)*(0.72+0.28*rng.draw()))
            let depth = min(use == .basin ? width*0.57:291,(run-64)*(0.76+0.24*rng.draw()))
            let key = UInt32(air.bits(1<<24))
            let y = road+31+depth/2
            let p = Point(x,y)
            if use != .basin {
                drive(air,Point(x,road),Point(x,road+39),use == .freight ? 16:10)
            }
            switch use {
            case .lodging:
                let hotel = SiteModel.hotel(width:min(width,124),depth:min(82,depth),
                                           seed:key,streetFloors:8+Int(6*demand))
                air.model.append(hotel,at:x,road+31+hotel.depth/2,y:0.23)
                if width>229 {
                    let dir = x<0 ? -1.0:1
                    let lot = SiteModel.parking(width:79,depth:65,seed:key)
                    air.model.append(lot,at:x+dir*112,road+64,y:0.2)
                    drive(air,Point(x,road+23),Point(x+dir*112,road+23),8)
                    drive(air,Point(x+dir*112,road+23),Point(x+dir*112,road+36),8)
                }
            case .interchange:
                let w = min(168,width), d = min(108,depth)
                let depot: SiteModel
                if rng.draw()>0.53 {
                    depot = .busDepot(width:w,depth:d,seed:key)
                } else {
                    depot = .parking(width:w,depth:d,seed:key)
                }
                air.model.append(depot,at:x,road+31+d/2,y:0.2)
                let u = Point(x,road+21)
                for side in [-1.0,1] {
                    air.box(u+Point(side*w*0.31,0),0.2,0.8,5.5,1,air.metal)
                }
                air.part("barrel",u,5.7,9,1.6,w*0.77,air.white,.pi/2)
            case .motorPool:
                let w = min(126,width), d = min(depth,98)
                let site:SiteModel = close ? .taxiDepot(width:w,depth:d,seed:key):
                    .busDepot(width:w,depth:d,seed:key)
                air.model.append(site,at:x,road+31+d/2,y:0.24)
                if width>203 {
                    let second = Point(x-sign*91,road+31+d/2)
                    air.box(second,0.22,40,11,d,0xbcada1,0,13)
                    air.part("barrel",second,11.21,41,4,d+2,0xe3e2de)
                    drive(air,Point(x,road+22),Point(second.x,road+22),6)
                    drive(air,Point(second.x,road+22),Point(second.x,road+36),6)
                }
            case .freight:
                warehouse(air,p,width,depth,key)
            default:
                utility(air,p,width,depth,use)
            }
            if depth>95 && rng.draw()>0.33 {
                trees(air,Point(sign*(hi-11),road+27),Point(sign*(hi-11),road+depth+21),22)
            }
            if run>depth+109 && rng.draw()>0.43 {
                trees(air,Point(x-width*0.41,road+depth+61),Point(x+width*0.43,road+depth+61),15)
            }
            if close {
                for side in [-1.0,1] {
                    trees(air,Point(x+side*19,road+16),Point(x+side*width*0.45,road+16),14)
                }
            }
        }
    }

    /// Build the entrance as two one-way arms. Place the crosswalk
    /// behind both turning lanes and keep planting off their swept area.
    static func boulevard(_ air: Airfield,_ street: Double,_ shore: Double,_ rail: Bool) {
        let span=shore-street
        let bend=min(69,span*0.44)
        let split=shore-bend
        let landing=street+min(56,(split-street)*0.62)
        let pavement=0x454c4e
        func curve(_ points: [Point],_ width: Double,_ turn: Bool=false) {
            for (a,b) in zip(points,points.dropFirst()) {
                let axis=simd_normalize(b-a)
                let normal=Point(-axis.y,axis.x)
                air.line(a-axis,b+axis,width+3,0xa5a79e,0.19)
                air.line(a-axis,b+axis,width,pavement,0.27)
                for side in [-1.0,1] {
                    let off=normal*(side*(width/2-0.65))
                    var start=a+off-axis*0.24
                    let end=b+off+axis*0.24
                    if turn {
                        // Never carry an edge stripe across the through
                        // lane while the turning pavement overlaps it.
                        guard min(abs(start.x),abs(end.x))>35 else {continue}
                    } else if off.x*a.x>0 {
                        start.y=max(start.y,landing)
                        guard end.y>start.y else {continue}
                        // Interrupt the outer edge at the patrol lane.
                        if start.y<shore-50 && end.y>shore-60 {continue}
                    }
                    air.line(start,end,0.39,air.white,0.34)
                }
            }
        }
        // The street has two lanes in each direction. Clear stray
        // paint at each mouth and mark the pedestrian refuge crossing.
        for side in [-1.0,1] {
            let x=side*27
            let tip=Point(x,split)
            let start=Point(x,street+6)
            let end=Point(side*15,shore-20)
            let leg=[start,tip]+air.arc(tip,Point(x,shore-38),end).dropFirst()
            curve(leg,16)
            let turn=air.arc(Point(x+side*3,landing),Point(x+side*3,street+4.5),
                             Point(side*73,street+4.5))
            curve(turn,9.2,true)
            for y in stride(from:landing+7,to:split-2,by:12) {
                air.pad(Point(x,y),0.38,5,air.white,0.35)
            }
            // Both lanes enter or leave the circulating roadway in the
            // same direction. Arrows continue toward the appropriate curb.
            for offset in [-3.7,3.7] {
                let p=Point(x+offset,split-7)
                let v=Point(0,-side)
                air.line(p-v*4,p+v*3,0.68,air.white,0.37)
                for t in [-1.0,1] {
                    air.line(p+v*3,p+Point(t*1.6,0),0.67,air.white,0.37)
                }
            }
            air.pad(Point(side*45,street+6),69,6.9,pavement,0.36)
            air.pad(Point(x,street+9),17,6,pavement,0.36)
            air.pad(Point(x,street+15),14,0.78,air.white,0.39)
            for i in -4...4 {
                air.pad(Point(x+Double(i)*1.7,street+10),0.91,5.5,air.white,0.39)
            }
            // Perimeter service lane meets the outer carriageway.
            let lane=Point(side*66,shore-55)
            air.line(Point(side*32,lane.y),lane,8,pavement,0.27)
            for offset in [-3.5,3.5] {
                let y=lane.y+offset
                air.line(Point(side*35,y),Point(side*66,y),0.39,air.white,0.34)
            }
            if split>landing+28 {
                trees(air,Point(side*45,landing+6),Point(side*45,split-5),19)
            }
            if split>landing+46 {
                let p=Point(x,landing+19)
                let theta=side>0 ? .pi:0.0
                air.part("coach",p+Point(3.7,0),0.29,2.8,3.2,11,air.liveries[air.bits(7)],theta)
                air.part("saloon",p-Point(3.7,13),0.29,2,1.61,4.6,air.liveries[air.bits(7)],theta)
            }
        }
        // A planted strip separates the two movements. Low hedges
        // leave sightlines to the ring and clear the overhead shuttle.
        let top=street+28, bottom=shore-59
        let center=Point(0,(top+bottom)/2)
        for (h,w,color) in [(0.28,37.0,0xc9c1ad),(0.33,31.0,0x688046)] {
            air.pad(center,w,bottom-top,color,h)
            for end in [top,bottom] {
                air.part("drum",Point(0,end),h-0.05,w,0.05,w,color)
            }
        }
        for side in [-1.0,1] {
            let n=max(1,Int((bottom-top)/17))
            for i in 0..<n {
                let x=side*11
                let y=top+(bottom-top)*(Double(i)+0.5)/Double(n)
                air.part("crown",Point(x,y),0.34,rail ? 4:8,rail ? 2:9,rail ? 4:8,0x47673a,0,9)
                if !rail {
                    air.box(Point(side*6,y),0.34,1.6,0.95,(bottom-top)/Double(n)-2,0x586a35)
                }
            }
        }
    }

    static func district(_ air: Airfield,_ left: Double,_ right: Double,_ doors: Double,
                         _ curb: Double,_ street: Double,_ demand: Double,_ rng: inout CitySurvey.Random,_ gallery: Point) {
        let h = air.plan.halfSize
        let last = h.y-78
        let gap = last-street
        let reach = h.x-55
        var stations = [street]
        if gap>235 {
            let rows = max(1,Int((gap/(510-89*demand)).rounded()))
            for i in 1..<rows {
                let shift = 0.33*(rng.draw()-0.5)
                stations.append(street+gap*(Double(i)+shift)/Double(rows))
            }
            stations.append(last)
        }
        shuttle(air,gallery,curb,street,stations,demand)
        boulevard(air,street,h.y,gap>340 && demand>0.46)
        var tanks = false
        for side in [-1.0,1] {
            let inside = side<0 ? -left:right
            // When a second row of lots will not fit, use the remaining
            // pocket for the short-stay lots and bus bays by the entrance.
            if gap<=235 && gap>72 {
                let run=min(reach-129,max(inside,683))
                let count=max(1,Int(run/229))
                let pitch=run/Double(count)
                for i in 0..<count {
                    let x=side*(88+(Double(i)+0.5)*pitch)
                    let depth=min(gap-35,111.0)
                    let w=pitch-36
                    let p=Point(x,street+24+depth/2)
                    let key=UInt32(air.bits(1<<24))
                    let lot:SiteModel = i==0 && side<0 ? .busDepot(width:w,depth:depth,seed:key):
                        .parking(width:w,depth:depth,seed:key)
                    air.model.append(lot,at:p.x,p.y,y:0.23)
                    drive(air,Point(x,street),Point(x,street+29),11)
                    let row=x+side*(w/2+6)
                    trees(air,Point(row,street+27),Point(row,street+depth+24),17)
                }
            }
            drive(air,Point(side*(inside+24),street),Point(side*reach,street),14)
            drive(air,Point(side*(inside+24),doors+56),Point(side*(inside+24),street),11)
            develop(air,side,inside+48,reach-40,doors+56,street,demand,false,&rng,&tanks)
            // Access from the central boulevard follows actual parcel demand.
            // Individual branches can turn, stop at a fleet yard or reach the
            // security lane, rather than bisecting every reserve end to end.
            var origins = stations
            if origins.count>2 {
                for k in 1..<(origins.count-1) {
                    origins[k] += (rng.draw()-0.5)*95
                }
            }
            for (i,pair) in zip(origins,origins.dropFirst()).enumerated() {
                let (a,b) = pair
                let treeStart = i==0 ? a+68:a+27
                if b-treeStart>50 {
                    trees(air,Point(side*54,treeStart),Point(side*54,b-29),20)
                }
                let setback = (i==origins.count-2 && gap>340 ? 143.0:82.0)+rng.draw()*27
                let extent = (reach-149)*(0.40+0.60*rng.draw())
                let extentX = i==0 ? reach-42:extent
                if i>0 {
                    drive(air,Point(side*27,a),Point(side*extentX,a),14)
                    if reach-extentX < 870 {
                        let start = Point(side*extentX,a)
                        let dock = Point(side*reach,a+min(142,(b-a)*0.46))
                        let curve = air.arc(start,Point(side*blend(extentX,reach,0.49),a),dock)
                        for (p,q) in zip(curve,curve.dropFirst()) {
                            drive(air,p,q,12)
                        }
                    } else {
                        let head = Point(side*extentX,a)
                        air.part("drum",head,0.15,47,0.16,47,0x454c4e)
                        air.part("drum",head,0.31,16,0.35,16,0x86a25b)
                        let land = min(268,b-a-100)
                        if land>89 {
                            let p = Point(side*(reach-182),a+46+land/2)
                            utility(air,p,238,land,.solar)
                            drive(air,p+Point(side*120,0),Point(side*reach,p.y),9)
                        }
                    }
                }
                let split = b-a>364
                let boundary = split ? a+(b-a)*0.55:b
                let passenger = i==0 || i==origins.count-2
                develop(air,side,setback,extentX,a,boundary,demand,passenger,&rng,&tanks)
                if split {
                    let spur = min(extentX-105,reach*(0.23+rng.draw()*0.44))
                    drive(air,Point(side*27,boundary),Point(side*spur,boundary),11)
                    develop(air,side,setback,spur,boundary,b,demand,false,&rng,&tanks)
                }
            }
        }
    }
}
