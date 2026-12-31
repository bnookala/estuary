import Foundation
import simd
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

extension TrialAir {
    /// The gate count, width of a pushback alley and available walking
    /// distance determine which piers can share a ticket hall and road.
    struct Concourse {
        let x, pitch, width: Double
        let bays: Int
        var reach: Double { Double(bays)*pitch + 43 }
    }
    struct Terminal {
        let piers: [Concourse]
        let root, depth: Double
        var doors: Double { root+depth }
        var bays: Int { piers.reduce(0) { $0+$1.bays } }

        /// Choose one main check-in hall per building. Bias toward piers with
        /// more seats and shorter transfers to the others along the gallery.
        var primary: Concourse {
            func walk(_ pier: Concourse) -> Double {
                piers.reduce(0) { $0 + abs($1.x-pier.x)*Double($1.bays) }
            }
            return piers.min { a,b in
                let u=walk(a), v=walk(b)
                return u==v ? abs(a.x)<abs(b.x):u<v
            }!
        }
        var left: Double { piers.first!.x-154 }
        var right: Double { piers.last!.x+154 }
        var center: Double { (left+right)*0.5 }
    }
    struct Satellite {
        let center: Point
        let bays: Int
        let pitch, depth: Double
        var length: Double { Double(bays)*pitch+32 }
        var left: Double { center.x-length/2 }
        var right: Double { center.x+length/2 }
        /// The lobby and the bus stop go at the end facing the transfer.
        func entrance(to aisle: Double) -> (side:Double, curb:Point) {
            let side=aisle<center.x ? -1.0:1
            return (side,center+Point(side*(length/2+17),0))
        }
    }
    struct Campus {
        let terminals: [Terminal]
        let satellites: [Satellite]
        let lead, cross: Double
        let requested: Int
        var left: Double { terminals.first!.left }
        var right: Double { terminals.last!.right }
        var doors: Double { terminals.map(\.doors).max()! }
        /// A shuttle must not cross another shuttle route or share a stop.
        /// Match the satellite row to a subsequence of the secure aisles.
        /// The terminal budget caps this search at four satellites.
        var transfers: [Double] {
            guard !satellites.isEmpty else {return []}
            let piers=terminals.flatMap(\.piers)
            let centers=zip(piers,piers.dropFirst()).map { ($0.x+$1.x)/2 }
            let aisles=[piers.first!.x-139]+centers+[piers.last!.x+139]
            var best=[Double](), shortest=Double.infinity
            func match(_ stops:[Double],_ start:Int,_ distance:Double) {
                guard distance<shortest else {return}
                let remaining=satellites.count-stops.count
                if remaining==0 {
                    shortest=distance
                    best=stops
                    return
                }
                let s=satellites[stops.count]
                for i in start...(aisles.count-remaining) {
                    let x=aisles[i], gate=s.entrance(to:x)
                    match(stops+[x],i+1,distance+abs(gate.curb.x-x)*Double(s.bays))
                }
            }
            match([],0,0)
            return best
        }
        var capacity: Int {
            (terminals.flatMap(\.piers).map(\.bays).reduce(0,+) + satellites.map(\.bays).reduce(0,+))*2
        }
    }

    static func campus(_ site: Survey) -> Campus {
        var rng=CitySurvey.Random(state:site.terminalState)
        let inner=site.strips.last!, half=site.half
        let demand=site.demand
        let gates=Int(14+36*demand+15*rng.draw())
        let lead=inner.taxi+96+54*rng.draw()
        let depth=half.y-lead
        // Connecting passengers can go straight to a midfield concourse.
        // Never put a public road across an active apron to reach it.
        let feeder = min(0.52,0.17*demand+rng.draw()*0.40)
        let transfer = Int(Double(gates)*feeder/2)
        let walk = 300+170*rng.draw()
        let satelliteBays = depth>998 && gates>=38 && transfer>=6 ? transfer:0
        let desiredIslands = satelliteBays>0 ? Int(ceil(Double(satelliteBays)*54/walk)):0
        let cross = lead + (desiredIslands>0 ? 238:0)
        // Reserve curb, loop, rear road and room to tie into the city.
        let maxReach = min(608,half.y-cross-575)
        let load = (gates+1)/2-satelliteBays
        let limit = max(2,Int((maxReach-43)/58))
        let desired = min(limit,5+Int(3*rng.draw()))
        let total = max(2,Int(ceil(Double(load)/Double(desired))))
        let curbMarket = Int(17+13*demand+19*rng.draw())
        let step = 282+42*rng.draw()
        var partitions=[[Concourse]](), group=[Concourse]()
        var left = load, x=0.0, boarders=0
        // A small hall can grow more fingers until its walking or curb
        // capacity is reached. A new hall starts across a clear service gap.
        let walkLimit = 270+(0.52+feeder)*1040*rng.draw()
        for i in 0..<total {
            let pitch=51+7*rng.draw()
            let goal=Double(left)/Double(total-i)
            let minBays=max(2,left-limit*(total-i-1))
            let proposed=Int((goal+(total-i>1 ? rng.draw()*2.5-1.25:0)).rounded())
            let bays=min(limit,left-2*(total-i-1),max(minBays,proposed))
            let width=29+15*rng.draw()
            if let first=group.first, (x-first.x>walkLimit || boarders+2*bays>curbMarket) {
                partitions.append(group)
                group.removeAll(keepingCapacity:true)
                boarders=0
                x+=116+147*rng.draw()
            }
            group.append(Concourse(x:x,pitch:pitch,width:width,bays:bays))
            x+=step+32*rng.draw()
            boarders+=2*bays
            left-=bays
        }
        partitions.append(group)
        let span=group.last!.x
        let reach = max(0,min(half.x-536,inner.length*0.48)-span/2)
        let axis = min(reach,max(-reach,inner.x*0.48))
        var halls=[Terminal]()
        for bank in partitions {
            let fingers=bank.map { Concourse(x:axis+$0.x-span/2,pitch:$0.pitch,width:$0.width,bays:$0.bays) }
            let length=bank.map(\.reach).max()!
            let root=cross+length+86+23*rng.draw()
            halls.append(Terminal(piers:fingers,root:root,depth:88+29*rng.draw()))
        }
        // The detached halls parallel the runway between two through
        // taxi lanes. Leave a transverse aircraft passage at every gap.
        let islands=min(total+1,desiredIslands)
        var modules=[Satellite]()
        var spare=satelliteBays
        for n in 0..<islands {
            let bays=(spare+islands-n-1)/(islands-n)
            modules.append(Satellite(center:.zero,bays:bays,pitch:50+6*rng.draw(),depth:38+16*rng.draw()))
            spare-=bays
        }
        let freeWidth=span-modules.map(\.length).reduce(0,+)
        let spreading=0.56*freeWidth/Double(max(1,islands-1))
        let spacing=max(154,min(358,spreading))+56*rng.draw()
        let extent=modules.map(\.length).reduce(0,+)+Double(max(0,islands-1))*spacing
        var west=axis-extent/2
        var satellites=[Satellite]()
        for s in modules {
            let center=Point(west+s.length/2,(cross+lead)/2)
            satellites.append(Satellite(center:center,bays:s.bays,pitch:s.pitch,depth:s.depth))
            west+=s.length+spacing
        }
        // Move the gates towards their shuttle connections, keeping a
        // transverse taxiway with protected shoulders between every pair.
        // Never grow into either maintenance apron to save a bus detour.
        let draft=Campus(terminals:halls,satellites:satellites,lead:lead,cross:cross,requested:gates)
        let aisles=draft.transfers
        let fitted=satellites.enumerated().map { i,s -> Satellite in
            let gate=s.entrance(to:aisles[i])
            let first=i==0 ? min(s.left,draft.left) : (satellites[i-1].right+s.left)/2+77
            let last=i+1==islands ? max(s.right,draft.right) : (satellites[i+1].left+s.right)/2-77
            let shift=max(first-s.left,min(last-s.right,aisles[i]-gate.curb.x))
            return Satellite(center:s.center+Point(shift,0),bays:s.bays,pitch:s.pitch,depth:s.depth)
        }
        return Campus(terminals:halls,satellites:fitted,lead:lead,cross:cross,requested:gates)
    }

    static func reverseTaxi(_ strip: Strip,_ half: Double) -> Double {
        strip.z-min(167,(strip.z+half)-113)
    }

    static func midfield(_ air: Airfield,_ campus: Campus,_ strip: Strip) {
        let west=campus.satellites.first.map{$0.left-88} ?? campus.left
        let east=campus.satellites.last.map{$0.right+88} ?? campus.right
        let start=min(campus.left,west), end=max(campus.right,east)
        let y=campus.lead, z=campus.cross
        air.pavement([Point(start,y),Point(end,y)],30)
        var links=[start,end]
        if let first=campus.satellites.first, let last=campus.satellites.last {
            // One connected apron between the two through lanes. Include
            // every internal crossing and the full bus turning pockets.
            // At the two outside edges, absorb short gaps up to the taxiway
            // but leave the infield where the outlying connector is distant.
            let left=max(start,first.left-first.pitch*2-first.depth)
            let right=min(end,last.right+last.pitch*2+last.depth)
            air.pad(Point((left+right)/2,(y+z)/2),right-left,z-y+36,air.slab,0.245)
            air.pavement([Point(start,z),Point(end,z)],30)
            for (a,b) in zip(campus.satellites,campus.satellites.dropFirst()) {
                links.append((a.right+b.left)/2)
            }
        }
        if campus.satellites.isEmpty && end-start>1050 { links.append((start+end)/2) }
        for x in links {
            let u=max(strip.start+165,min(strip.end-165,x))
            air.pavement([Point(u,strip.taxi),Point(x,y)])
            if z>y {
                air.pavement([Point(x,y),Point(x,z)])
                for sign in [-1.0,1] where (sign>0 && x<end) || (sign<0 && x>start) {
                    for (v,d) in [(y,1.0),(z,-1.0)] {
                        let turn=air.arc(Point(x+sign*44,v),Point(x,v),Point(x,v+d*44))
                        for (a,b) in zip(turn,turn.dropFirst()) {air.line(a,b,1.25,air.yellow,0.41)}
                    }
                }
            }
        }
        let transfers=campus.transfers
        for (i,s) in campus.satellites.enumerated() {
            let p=s.center, length=s.length, depth=s.depth
            let tint=air.liveries[(i+2)%air.liveries.count]
            air.hall(p,length,depth,15)
            // A roof light spans each pair of opposite holding rooms.
            // The expanded transfer lobby faces the access end of the hall.
            air.box(p,19.7,length-6,1.1,depth*0.39,tint)
            let hubs = campus.terminals.flatMap(\.piers)
            let to=transfers[i]
            let (side,at)=s.entrance(to:to)
            let linear=length>depth*7.5
            if linear {
                // On a long, narrow island, light the main walk along
                // its axis. The larger vault marks the transfer lobby.
                let walk=p-Point(side*s.pitch/2,0)
                let span=length-s.pitch
                air.part("barrel",walk,20.8,span,7.5,depth+4,air.white)
                for j in 1..<s.bays {
                    let x = -side*(Double(j)-Double(s.bays-1)*0.5)*s.pitch
                    air.box(p+Point(x,0),27,s.pitch-3,2.2,depth*0.26,air.glass)
                }
            }
            let rooms=linear ? 1:s.bays
            for j in 0..<rooms {
                let step=Double(j)-Double(s.bays-1)*0.5
                let q=p+Point(-side*step*s.pitch,0)
                let span=s.pitch*(j==0 ? 1.06:0.74)
                let h=j==0 ? 12:5+depth/17
                air.part("barrel",q,20.8,span,h,depth+(j==0 ? 11:3),air.white)
                air.part("barrel",q,21.6,span*0.43,h,depth+1,air.glass)
            }
            for sign in [-1.0,1] {
                let wall=p+Point(0,sign*depth/2)
                let clearance=119-depth/2
                for j in 0..<s.bays {
                    let x=(Double(j)-Double(s.bays-1)*0.5)*s.pitch
                    let gate=wall+Point(x,0)
                    air.gate(gate,Point(0,sign),1,clearance,satellite:true)
                    air.pad(gate+Point(0,sign*38),s.pitch-6,71,0x929590,0.26)
                }
                air.line(wall+Point(-length/2,sign*70),wall+Point(length/2,sign*70),1,0xb95035,0.385)
            }
            // Shuttle buses collect at the end facing the closest secure
            // equipment court. A marked service path crosses the apron lane.
            let receiver=hubs.min{abs($0.x-to)<abs($1.x-to)}!
            let front=campus.terminals.first{$0.piers.contains(where:{$0.x==receiver.x})}!.root
            let stop=Point(to,front-24)
            let road=[at,Point(at.x,z-24),Point(to,z-24),stop,Point(receiver.x+copysign(39,to-receiver.x),front-24)]
            for (a,b) in zip(road,road.dropFirst()) where simd_distance(a,b)>0.5 {
                let v=simd_normalize(b-a)
                let edge=Point(-v.y,v.x)*4.7
                air.line(a,b,13.2,0x92948e,0.293)
                air.line(a,b,10.2,0x686f71,0.305)
                for q in [edge,-edge] {air.line(a+q,b+q,0.55,air.white,0.40)}
            }
            let pad=at+Point(side*11,4)
            air.pad(pad,39,59,0x92948e,0.26)
            for j in 0..<3 {
                let q=pad+Point(side*Double(j)*5,14)
                air.part("van",q,0.35,3,3.1,7.1,air.white)
                air.line(q+Point(side*2.5,-6),q+Point(side*2.5,6),0.4,air.white,0.39)
            }
            air.part("coach",at,0.36,3,3.5,13,tint)
            air.part("coach",stop,0.36,3,3.5,13,tint)
            air.box(at-Point(side*10,0),3.8,15,1,27,air.metal)
            for f in [-1.0,1] { air.box(at+Point(-side*7,f*11),0.3,0.7,3.5,0.7,air.metal) }
        }
    }
}

extension TrialAir {
    /// Airside work is accessible by the outside parallel. Trucks stay
    /// behind the doors on the perimeter road and never traverse a runway.
    static func farApron(_ air: Airfield,_ outer: Strip,_ demand: Double,
                         _ rng: inout CitySurvey.Random) -> Int {
        let half=air.plan.halfSize
        let back = -half.y+55
        let lane=reverseTaxi(outer,half.y)
        let room=lane-back
        guard room>294 else {return 0}
        let bays=Int(3+6*demand+rng.draw()*5)
        let length=outer.length-475
        let pitch=min(166+43*rng.draw(),(length-186)/Double(bays))
        let split = max(2,Int((0.31+0.33*rng.draw())*Double(bays)))
        let gap = 166+min(347,max(0,length-pitch*Double(bays)-166))*rng.draw()
        let travel=pitch*Double(bays)+gap
        let origin=outer.x-travel/2+(length-travel)*(rng.draw()-0.5)
        for group in [0..<split,split..<bays] {
            let start=origin+Double(group.lowerBound)*pitch+(group.lowerBound>0 ? gap:0)
            let width=pitch*Double(group.count)
            let depth=min(137,room*0.32)
            let face=back+53+depth
            let row=lane-61
            let head=start+width/2
            air.pad(Point(head,(lane+back+17)/2),width+18,room-12,air.slab,0.245)
            let a=start+35,b=start+width-35
            air.pavement([Point(a,lane),Point(a,row),Point(b,row),Point(b,lane)])
            drive(air,Point(a,back),Point(a,back+31),10)
            drive(air,Point(b,back),Point(b,back+31),10)
            drive(air,Point(a,back+31),Point(b,back+31),12)
            for i in group {
                let x=start+(Double(i-group.lowerBound)+0.5)*pitch
                let big=group.lowerBound==0
                let p=Point(x,face-depth/2)
                let rise=(big ? 23.0:14)+5*rng.draw()
                let span=pitch-22-28*rng.draw()
                air.box(p,0.28,span,rise,depth,0xa5b0b2,0,13)
                if big {
                    air.part("barrel",p,rise,span+4,10,depth+6,air.roof)
                    air.box(Point(x,face),0.32,span-13,rise-2,2,0x304550)
                } else {
                    for j in -2...2 {
                        let offset=Double(j)*span/5
                        air.part("sawtooth",p+Point(offset,0),rise,span/5,5,depth,air.white)
                        air.part("container",Point(x+offset,face+9),0.32,12,3.3,2.6,air.liveries[air.bits(7)])
                        air.box(Point(x+offset,face),0.3,8,6,2,0x39434c)
                    }
                }
                air.box(Point(x,face),rise-2,span+1,2.2,5,big ? 0x26708e:0xbc703c)
                for j in -2...2 {
                    air.box(p+Point(Double(j)*span*0.16,0),rise+(big ? 10:5),4,0.83,depth*0.68,0x5a778d)
                }
                let stand=Point(x,face+(row-face)*0.48)
                air.line(Point(x,row),Point(x,face+15),1.3,air.yellow,0.39)
                air.line(stand+Point(-13,-26),stand+Point(13,-26),0.9,air.white,0.39)
                if air.bits(10)<8 { air.plane(stand,-.pi/2,big ? 1.36:1.06) }
                air.part("van",Point(x+span*0.35,face+32),0.33,3.4,3.7,11,air.white)
            }
        }
        return bays
    }
}
