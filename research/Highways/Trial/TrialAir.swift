import Foundation
import simd
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

/// Render-only dry-airfield trial. The surrounding bake owns the serviced pad,
/// its elevation, surveyed bearing, and the public road endpoint. No runway
/// table, terminal family, prebuilt site, or stored stand graph supplies geometry.
enum TrialAir {
    typealias Strip = AirportPlan.Runway

    /// Compare footprints before any marking or aircraft instance is emitted.
    /// Use the pregrading surface for the cut/fill estimate. The final flattened
    /// terrain alone cannot distinguish competing alignments on the same pad.
    static func survey(_ plan: AirportPlan, _ terrain: Landscape,
                       _ demand: Double, _ rng: inout CitySurvey.Random) -> [Strip] {
        var result = [Strip]()
        let half = plan.halfSize
        let desired = 1 + Int(demand + rng.draw() * 0.44) + (demand > 1.05 && rng.draw() > 0.52 ? 1 : 0)
        for i in 0..<min(3,desired) {
            let length = min(2 * half.x - 610, 2190 + 1300 * demand + 430 * rng.draw() - Double(i) * 290)
            let allowance = half.x - length / 2 - 205
            let edge = result.last.map { $0.z + 410 } ?? (-half.y + 204)
            let last = -min(210, half.y * 0.16)
            guard length > 2050, edge < last else { break }
            let envelope = (last-edge) * 0.76 / Double(desired-i)
            // A small outer setback allows shorter transfers across the infield.
            let reach = i==0 ? min(envelope,half.y*0.18):envelope
            var best: (score: Double, center: Point)?
            for _ in 0..<16 {
                let p = Point((2 * rng.draw() - 1) * allowance,edge + rng.draw() * reach)
                var score = abs(p.x) * 0.077
                for j in -6...6 {
                    let q = plan.world(p + Point(length * Double(j) / 12,0))
                    score += abs(terrain.naturalGround(q) - plan.elevation)
                }
                // Keep a crossing of the next taxi spine between thresholds.
                if let prev = result.last {
                    score += max(0, 440 - abs(prev.start - (p.x - length / 2))) * 0.08
                }
                if score < best?.score ?? .infinity { best = (score,p) }
            }
            guard let p = best?.center else { break }
            let exits = max(4,Int((length-200) / (475 + 170*rng.draw())) + 1)
            result.append(Strip(x:p.x,z:p.y,length:length,width:length>3350 ? 60:45,suffix:"",exits:exits))
        }
        return result.enumerated().map { i,r in
            let id = result.count == 1 ? "" : i == 0 ? "L" : i == result.count-1 ? "R" : "C"
            return Strip(x:r.x,z:r.z,length:r.length,width:r.width,suffix:id,exits:r.exits)
        }
    }

    private static func runway(_ air: Airfield,_ strip: Strip,_ previous: Strip?) {
        let center = Point(strip.x, strip.z)
        let a = strip.start+91, b = strip.end-91, w = strip.width, z = strip.z
        let t = strip.taxi
        air.pad(center,strip.length+305,w+130,0x93925c,0.14,0,4)
        air.pad(center,strip.length+210,w+24,0x707070,0.20)
        let radius = 48.0
        air.pavement([Point(a+radius,t), Point(b-radius,t)])
        let outer = reverseTaxi(strip,air.plan.halfSize.y)
        air.pavement([Point(a+radius,outer), Point(b-radius,outer)])
        for i in 0..<strip.exits {
            let f = Double(i)/Double(strip.exits-1)
            let x = blend(a,b,f)
            air.pavement([Point(x,z), Point(x,t-radius)])
            let crossing = previous.map { x > $0.start+170 && x < $0.end-170 &&
                (i==1 || i==strip.exits-2 || i==strip.exits/2) } ?? false
            // Carry the outer lane around both ends and meet the preceding
            // strip at the same holding points used by the runway crossings.
            if crossing || i==0 || i==strip.exits-1 || i%2==0 {
                air.pavement([Point(x,z), Point(x,outer+radius)])
                for sign in [-1.0,1] where (sign>0 || i>0) && (sign<0 || i<strip.exits-1) {
                    air.pavement(air.arc(Point(x,outer+radius),Point(x,outer),Point(x+sign*radius,outer)))
                }
                air.line(Point(x-12,z-78),Point(x+12,z-78),1.3,air.yellow,0.40)
                air.line(Point(x-12,z+78),Point(x+12,z+78),1.3,air.yellow,0.40)
            }
            for sign in [-1.0,1] where (sign>0 || i>0) && (sign<0 || i<strip.exits-1) {
                let bend = air.arc(Point(x,t-radius),Point(x,t),Point(x+sign*radius,t))
                air.pavement(bend)
            }
            if strip.length>2850 && i>0 && i<strip.exits-1 && abs(f-0.5)<0.19 {
                let sign = f<0.5 ? -1.0:1
                let end = Point(x+sign*80,t)
                air.pavement([Point(x-sign*304,z)] + air.arc(Point(x-sign*56,t-24),Point(x,t),end))
            }
            // Continue only the exit stations that also fit the preceding parallel.
            if let prev = previous, crossing {
                air.pavement([Point(x,prev.taxi),Point(x,outer+radius)])
                for dir in [-1.0,1] {
                    for (y,sign) in [(outer,-1.0),(prev.taxi,1.0)] {
                        let bend = air.arc(Point(x,y+sign*30),Point(x,y),Point(x+dir*30,y))
                        for (a,b) in zip(bend,bend.dropFirst()) {air.line(a,b,1.2,air.yellow,0.40)}
                    }
                }
            }
        }
        air.pad(center,strip.length,w,air.asphalt,0.48)
        for side in [-1.0,1] {
            air.pad(Point(strip.x,z+side*(w/2-1.5)),strip.length,1.6,air.white,0.56)
            let end = strip.x - side*strip.length/2
            for sign in [-1.0,1] {
                for j in 1...6 {
                    air.pad(Point(end+side*31,z+sign*Double(j)*w*0.065),41,w*0.037,air.white,0.57)
                }
                for j in 1...4 {
                    let q = Point(end+side*Double(j)*152,z+sign*w*0.267)
                    air.pad(q,j==2 ? 52:24,j==2 ? 6.3:3.2,air.white,0.57)
                    let overrun = Point(end-side*Double(j)*22,z+sign*w*0.17)
                    air.pad(overrun,w*0.4,1.8,air.yellow,0.41,-sign*side*0.78)
                }
            }
            air.paintRunway(strip,reverse:side<0)
        }
        for x in stride(from:a+90,to:b-90,by:60) {
            air.pad(Point(x,z),29,1.72,air.white,0.57)
        }
    }

    private static func terminal(_ air: Airfield,_ bank: Terminal,_ campus: Campus,
                                 _ serial: Int,_ rng: inout CitySurvey.Random) {
        let piers=bank.piers, root=bank.root, hallDepth=bank.depth
        let cross=campus.cross, doors=bank.doors
        air.pad(Point(bank.center,(root+cross)/2),bank.right-bank.left+12,root-cross+50,air.slab,0.245)
        // Only neighbouring piers in this terminal share a gallery. The
        // clear space between independent halls belongs to the apron.
        let frontage=Frontage(bank,campus)
        let primary=bank.primary
        if ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] != nil {
            let q=frontage.fronts.first?.center ?? Point(primary.x,root-primary.reach/2)
            let world=air.plan.world(q)
            print("AIRFORM",air.plan.seed,serial,frontage.label,world.x,world.y,air.plan.yaw,
                  "radius",frontage.fronts.first?.radius ?? 0,"gates",bank.bays*2)
        }
        if piers.count>1 {
            let width=piers.last!.x-piers.first!.x
            let spine=Point(bank.center,root+hallDepth*0.45)
            air.box(spine,0.2,width,11,29,air.glass,0,40)
            air.box(spine,11.2,width,1.1,31,air.white)
            air.box(spine,12.3,width,0.8,14,0x547684)
            // A passenger gallery can widen into an arrivals hall where a
            // long connection would otherwise leave a gap behind the curb.
            for (west,east) in zip(piers,piers.dropFirst()) {
                let room=east.x-west.x-218
                guard room>58 else { continue }
                let center=Point((east.x+west.x)/2,root+hallDepth*0.64)
                let h=13.5+Double(west.bays+east.bays)*0.48
                let depth=hallDepth*0.72
                air.box(center,0.2,room-4,h,depth,air.glass,0,40)
                air.box(center,h,room+3,1.1,depth+7,air.white)
                let arc=min(room-14,depth*0.92)
                air.part("barrel",center,h+1.1,arc,6,depth+6,air.glass)
                air.box(Point(center.x,doors+7),6.5,room,1.5,18,air.white)
            }
        }
        for (index,pier) in piers.enumerated() {
            let cx=pier.x
            let reach = min(root-cross-82,pier.reach)
            let tip = root-reach
            let rise = 10+5*rng.draw()
            let pitch = min(index>0 ? pier.x-piers[index-1].x : 330,
                            index+1<piers.count ? piers[index+1].x-pier.x : 330)
            let finger=frontage.fingers.contains { $0.x==cx }
            ticketHall(air,cx,root,hallDepth,pitch,serial+1,cx==primary.x,reach,pier.width,rise,finger)
            for sign in [-1.0,1] {
                let door = Point(cx + sign*34,doors+3)
                air.box(door,6.8,66,1.4,17,air.metal)
                air.box(door,8.2,66,0.6,17,air.liveries[air.bits(air.liveries.count)])
            }
            if !finger {
                _ = rng.draw() // retain independent downstream street and support survey
                continue
            }
            if index>0 && campus.satellites.isEmpty && frontage.fingers.contains(where:{$0.x==piers[index-1].x}) {
                let last = piers[index-1].x
                let available = cx-last-2*126
                // Between the opposed taxi lanes, fill only the remaining
                // central strip with protected equipment courts.
                if available>29 {
                    serviceCourt(air,Point((last+cx)/2,root-(root-cross)*0.49),
                                 available,min(213,(root-cross)*0.49))
                }
            }
            // The unused head of a shorter pier can receive a remote stand.
            // Longer fingers have only enough room for the turn and safety gap.
            if tip-cross>129 {
                air.pad(Point(cx,tip-54),75,95,0x959892,0.256)
                air.line(Point(cx,tip-19),Point(cx,cross),1.25,air.yellow,0.38)
                air.line(Point(cx-8,tip-21),Point(cx+8,tip-21),0.7,air.white,0.39)
                if index%2 == 0 || tip-cross>195 {
                    air.part("airliner",Point(cx,tip-45),0.3,1.08,1.08,1.08,
                             air.liveries[(index+1)%7],.pi/2)
                }
                air.part("coach",Point(cx-32,tip-30),0.29,2.8,3.2,12,air.white)
            }
            let link = 81 + 8*rng.draw()
            for sign in [-1.0,1] {
                let wall = cx+sign*pier.width/2
                let lane = wall+sign*link
                air.pavement([Point(lane,cross),Point(lane,root-39)],23)
                for turn in [-1.0,1] {
                    let start = Point(lane+turn*34,cross)
                    let bend = air.arc(start,Point(lane,cross),Point(lane,cross+34),6)
                    for (a,b) in zip(bend,bend.dropFirst()) {
                        air.line(a,b,1.23,air.yellow,0.404)
                    }
                }
                let edge = wall+sign*66
                air.line(Point(edge,tip+10),Point(edge,root-23),0.85,0xb95035,0.36)
                for y in stride(from:tip+20,to:root-24,by:38) {
                    let u = Point(edge+sign*6,y)
                    air.line(u,u+Point(0,12),0.47,air.white,0.34)
                }
                for j in 0..<pier.bays {
                    let y = root-51-Double(j)*pier.pitch
                    if y < tip+21 { break }
                    air.gate(Point(wall,y),Point(sign,0),1,link)
                    let q = Point(wall+sign*37,y)
                    air.pad(q,69,43,0x959892,0.255)
                    air.line(q+Point(0,20),q+Point(sign*35,20),0.68,air.white,0.32,1)
                    for j in 0..<3 {
                        air.box(q+Point(-sign*26,15-Double(j)*3.4),0.3,3.8,1.3,2.2,
                                j==1 ? 0xcea03b:air.metal,0,0,1)
                    }
                }
            }
        }
        frontage.emit(air,bank,cross,serial)
    }

    /// Fit cargo and maintenance bays between the gate envelope and the pad
    /// boundary. A common access street stays behind all loading doors.
    private static func support(_ air: Airfield,_ strip: Strip,_ left: Double,_ right: Double,
                                _ doors: Double,_ demand: Double,_ rng: inout CitySurvey.Random) {
        for sign in [-1.0,1] {
            let inside = sign<0 ? -left:right
            let start = inside+172
            let finish = min(air.plan.halfSize.x-148,start+425+663*demand+215*rng.draw())
            let bays = Int((finish-start)/168)
            guard bays>=1 else { continue }
            let span = finish-start
            let center = sign*(start+finish)/2
            let pitch = span/Double(bays)
            let front = min(doors-160,strip.taxi+429)
            let apron = front-220
            air.pad(Point(center,front-48),span+43,416,air.slab,0.245)
            let port = sign < 0 ? max(strip.start+186,center) : min(strip.end-186,center)
            let turn = Point(port,(apron+strip.taxi)*0.5)
            air.pavement([Point(port,strip.taxi),turn,Point(center,apron)])
            air.pavement([Point(sign*start,apron), Point(sign*finish,apron)])
            // A second connection avoids a long dead-end tow from the
            // remote stands. Where the collector is offset, link the inner bay.
            if span>515 {
                let x = sign*(start+63)
                air.pavement([Point(x,apron),Point(x,apron-77),Point(x,strip.taxi)])
                if x<strip.start+142 || x>strip.end-142 {
                    let u = min(strip.end-151,max(strip.start+151,x))
                    air.pavement([Point(x,strip.taxi),Point(u,strip.taxi)])
                }
            }
            air.line(Point(center,front+134),Point(center,doors+56),14,air.asphalt,0.24)
            air.line(Point(sign*start,front+134),Point(sign*finish,front+134),14,air.asphalt,0.24)
            for j in 0..<bays {
                let x = sign*(start+pitch*(Double(j)+0.5))
                let shell = Point(x,front+52)
                let width = pitch-26, height = (sign<0 ? 22.0:14) + Double(air.bits(5))
                air.box(shell,0.2,width,height,103,air.metal,0,13)
                if sign<0 {
                    air.part("barrel",shell,height,width+4,8.7,110,air.roof)
                    air.box(Point(x,front),0.2,width-18,height-2,3,0x424c51)
                } else {
                    for j in -2...2 {
                        let u = x+Double(j)*width/5
                        air.part("sawtooth",Point(u,shell.y),height,width/5,4,104,air.roof)
                        air.part("container",Point(u,front+114),0.2,13,3.2,2.6,air.liveries[air.bits(7)])
                    }
                }
                for u in [-0.37,-0.18,0,0.18,0.37] {
                    air.box(Point(x+u*width,front+52),height+(sign<0 ? 9:4),5.6,1.8,74,0x7c9da9)
                    air.box(Point(x+u*width,front+104),0.29,8,6,1.4,0x4a5763)
                    air.part("van",Point(x+u*width,front+123),0.28,3,3,8,air.white)
                }
                air.box(Point(x,front-3),height-2,width,2,8,sign>0 ? 0xb26638:0x286783)
                air.line(Point(x,apron),Point(x,front-50),1.3,air.yellow,0.39)
                if air.bits(10)<7 {
                    air.plane(Point(x,front-77),.pi/2,sign<0 ? 1.08:1.5)
                }
                air.part("van",Point(x+55,front-35),0.21,3,3,7,air.white)
            }
            if sign<0 {
                let tower = Point(-inside-88,doors-43)
                let h = 39+28*demand
                air.line(tower,Point(tower.x,doors+56),12,air.asphalt,0.25)
                air.box(tower,0.1,74,8,50,air.metal)
                air.part("drum",tower,8,16,h-8,16,air.white)
                air.part("drum",tower,h,28,3,28,air.metal)
                air.part("drum",tower,h+3,26,8,26,0x305263)
                air.part("drum",tower,h+11,32,2,32,air.roof)
                air.part("drum",tower,h+13,1.6,12,1.6,air.white)
            }
            air.line(Point(center,doors+56),Point(sign*inside,doors+56),15,air.asphalt,0.24)
        }
    }

    static func publicSide(_ air: Airfield,_ campus: Campus,_ demand: Double,
                           _ rng: inout CitySurvey.Random) {
        let end=air.plan.halfSize.y
        let street=min(end-141,campus.doors+179+64*rng.draw())
        let curb=campus.doors+32
        // A continuous distributor accepts both legs of each curb loop.
        // Its two carriageways stay clear of the median shuttle.
        for (index,bank) in campus.terminals.enumerated() {
            let loading=Forecourt(bank,demand,street)
            loading.emit(air,bank,index,street)
            let left=loading.left, right=loading.right, front=loading.far
            let across=bank.center
            for sign in [-1.0,1] {
                let x=across+sign*(right-left)*0.24
                let width = (right-left-80)*0.40
                let depth = min(179,street-front-68)
                let y = front+31+depth/2
                let target=bank.piers.min{abs($0.x-x)<abs($1.x-x)}!.x
                let anchor=abs(x)<width/2+18 && end-street>428
                if !anchor && width>66 && depth>40 {
                    transfer(air,x,target,width,depth,y,loading,street,demand,index)
                } else if anchor {
                    // Keep the elevated centreline and its piers free even
                    // when a small terminal straddles the station axis.
                    for side in [-1.0,1] {
                        let edge=x+side*(width/2-7)
                        if abs(edge)>26 { trees(air,Point(edge,front+27),Point(edge,street-25)) }
                    }
                }
            }
        }
        // Surface access to the service spaces between separate terminals.
        // Use the remaining width after the two loops for bus staging and
        // shaded paths to both doorways.
        for (west,east) in zip(campus.terminals,campus.terminals.dropFirst()) {
            let gap=east.left-west.right
            let w=gap-32, mid=(east.left+west.right)/2
            let start=max(east.doors,west.doors)+36
            let depth=street-start-56
            guard w>60 && depth>52 else {continue}
            let lot=SiteModel.busDepot(width:w,depth:min(depth,148),seed:UInt32(air.bits(1<<24)))
            let center=Point(mid,street-27-lot.depth/2)
            air.model.append(lot,at:mid,center.y,y:0.25,yaw:.pi)
            drive(air,Point(mid,street),Point(mid,street-31),11)
            for sign in [-1.0,1] {
                let x=mid+sign*(w/2+7)
                trees(air,Point(x,start),Point(x,street-27),14)
            }
        }
        drive(air,Point(campus.left-26,street),Point(campus.right+26,street),18)
        let near=campus.terminals.min{abs($0.center)<abs($1.center)}!
        let stop=near.piers.min{abs($0.x)<abs($1.x)}!.x
        district(air,campus.left,campus.right,campus.doors,curb,street,demand,&rng,Point(stop,near.doors-48))
    }

    static func emit(_ field: AirportPlan,terrain: Landscape,to bytes: inout Data,directory d: inout Directory,
                     survey: Survey? = nil) {
        // The experiment is limited to existing dry sites. Offshore earthworks,
        // live departures and host operations must stay on the original bake.
        precondition(field.reclamation == nil)
        let site = survey ?? initial(field,terrain)
        let strips = site.strips, demand = site.demand
        var rng = CitySurvey.Random(state:site.terminalState)
        guard let inner = strips.last else { return }
        let air = Airfield(field)
        for (i,strip) in strips.enumerated() {
            runway(air,strip,i>0 ? strips[i-1]:nil)
        }
        let layout = campus(site)
        midfield(air,layout,inner)
        for (i,bank) in layout.terminals.enumerated() { terminal(air,bank,layout,i,&rng) }
        for joint in layout.joints { joint.emit(air) }
        let (left,right,doors) = (layout.left,layout.right,layout.doors)
        let maintenance = farApron(air,strips[0],demand,&rng)
        if ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] != nil {
            print("CAMPUS",field.seed,"terminals",layout.terminals.count,"satellites",layout.satellites.count,
                  "gates",layout.capacity,"target",layout.requested,"rear",maintenance,
                  "joints",layout.joints.count,"forms",layout.terminals.map{Frontage($0,layout).label},"banks",layout.terminals.map{$0.piers.count},"approach",field.mainland)
        }
        support(air,inner,left,right,doors,demand,&rng)
        if demand>0.66 {
            // A waiting aircraft on a full-width taxiway. Its wheels and
            // wingtips clear the centerline-to-runway buffer.
            let x = inner.x + 0.29*inner.length
            air.part("airliner",Point(x,inner.taxi),0.32,1.18,1.18,1.18,0x276e9c,.pi)
        }
        publicSide(air,layout,demand,&rng)
        perimeter(air,strips,doors,left,right)
        air.model.airportPavement = AirportPavement(air.model)
        var out = CivicBatch()
        air.model.emit(to:&out,center:field.center,yaw:field.yaw,datum:field.elevation)
        out.write(to:&bytes,directory:&d)
    }
}
