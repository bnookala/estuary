import Foundation
import simd

/// Compiled with Window Seat's actual AirportReplay.swift. Exercise the
/// geometry, reservations and player together, including repeated positions.
struct Acceptance: Encodable {
    struct Tow: Encodable {
        let aircraft:String
        let nose,entry:Point
        let heavy:Bool
        let frames:[[Double]]
    }
    struct Profile: Encodable {
        let id:String
        let radius,length,span,clearanceSpan,reference,noseGear,mainGear,halfTrack,touchdown,rotate:Double
        let door:SIMD3<Double>
        let wheels:[Point]
        let runway,seconds,speed:Double
    }
    struct Field:Encodable {
        let family:String
        let seed:UInt32
        let layout:String
        let island:Bool
        let turns,variants,failures:Int
    }
    var fields=[Field](), failures=[String](), tows=[Tow]()
    var additionalBanks=0,additionalFlights=0,additionalTerminal777=0
    var mainTerminalTurns=0, mainTerminal777=0, satellite777=0
    var superTurns=0, superRejected=0, foldedTurns=0, gearChecks=0, bodySteering=0
    var turns=0, ticks=0, pairs=0, intervals=0, crossings=0, queued=0, held=0, rejects=0
    var closest=Double.infinity, steering=0.0, shortestHold=Double.infinity
    let profiles=AirportAircraft.fleet.map { p -> Profile in
        let roll=AirportAircraft.rolls[p.id]!
        return Profile(id:p.id,radius:p.radius,length:p.length,span:p.span,clearanceSpan:p.clearanceSpan,reference:p.reference,noseGear:p.noseGear,
                       mainGear:p.mainGear,halfTrack:p.halfTrack,touchdown:p.touchdown,rotate:p.rotate,
                       door:p.door,wheels:p.wheels,runway:roll.length,seconds:roll.seconds,speed:roll.speed)
    }

    mutating func check(_ plan:AirportPlan,_ row:AirportAuditRow) {
        let label="\(row.family) \(row.seed) \(row.layout)"
        let start=turns, issues=failures.count
        var seen=Set<String>()
        defer {
            fields.append(Field(family:row.family,seed:row.seed,layout:row.layout,island:row.island,
                                turns:turns-start,variants:seen.count,failures:failures.count-issues))
        }
        let count=plan.family == .regional ? 3:plan.family.largeSite ? 6:4
        if row.active != count || row.unmatched != 0 || row.offWaterSupport != 0 { failures.append(label+" scenery") }
        if row.missing+row.unnamed+row.holdsWithoutSigns != 0 || !row.namesWithoutSigns.isEmpty
            || !row.endsWithoutSigns.isEmpty { failures.append(label+" network") }
        guard let base=EstuaryAirport(plan:plan,origin:.zero) else { failures.append(label+" base"); return }
        // Retain all five original banks. Add the superjumbo separately so
        // the odd heavy count cannot drop an existing type or trade away coverage.
        let heavy=AirportAircraft.fleet.filter { $0.heavy && $0.id != "a388" }.map(\.id)
        let heavyGates=base.stands.filter(\.heavy)
        let wideGates=heavyGates.filter { !$0.mainTerminal }
        for (stand,mark) in zip(base.stands,row.stands) where stand.contact {
            if stand.mainTerminal != mark.mainTerminal || stand.heavy != mark.heavy || abs(stand.width-(mark.scale ?? 0)*40.6)>0.001 {
                failures.append(label+" marked width "+stand.id)
            }
        }
        let small=AirportAircraft.fleet.filter { !$0.heavy }.map(\.id)
        if heavyGates.filter(\.mainTerminal).count != 2 ||
            base.scheduled(aircraft:Array(repeating:"b779",count:heavyGates.count+1)) != nil ||
            base.scheduled(aircraft:["b779"],closedGates:Set(heavyGates.map(\.id))) != nil {
            failures.append(label+" invalid assignment")
        } else { rejects+=2 }
        var banks=(0..<(heavy.count/2)).map { i in
            [heavy[i*2],small[i%small.count],heavy[i*2+1],small[(i+1)%small.count]]
        }
        guard wideGates.count==2, let superjet=AirportAircraft.types["a388"] else {
            failures.append(label+" missing heavy gates or A380");return
        }
        if base.stands.contains(where:{ $0.accepts(superjet) != ($0.contact && $0.heavy && !$0.mainTerminal && plan.family.largeSite) }) {
            failures.append(label+" A380 gate eligibility")
        }
        if plan.family.largeSite {
            // Both traffic directions and both wide gates. Keep the 777-9
            // in the same bank with a nonzero start time for its fold clock.
            banks += [["a20n","a388","b779","a223"], ["b779","a21n","a388","b38m"]]
        } else {
            for west in [false,true] {
                if base.scheduled(aircraft:["a388"],reverse:west) != nil ||
                    wideGates.contains(where:{ base.scheduled(aircraft:["a388"],reverse:west,gateRequests:[0:$0.id]) != nil }) {
                    failures.append(label+" A380 accepted at an undersized stand")
                } else { superRejected+=1 }
            }
        }
        for (wave,ids) in banks.enumerated() {
            let west=(wave+Int(row.seed))%2==0
            var request=[Int:String]()
            if let slot=ids.firstIndex(of:superjet.id) { request[slot]=wideGates[wave%2].id }
            guard let airport=base.scheduled(aircraft:ids,reverse:west,gateRequests:request),
                  airport.flights.map(\.aircraft)==ids,
                  request.allSatisfy({ airport.flights[$0.key].gate==$0.value }), Set(airport.flights.map(\.gate)).count==ids.count else {
                failures.append(label+" wave \(wave) west \(west)"); continue
            }
            // A satellite is legitimate only when neither main gate can
            // dispatch this exact bank in the selected runway direction.
            if let slot=ids.firstIndex(of:"b779"), airport.flights[slot].stand.isSatellite {
                satellite777+=1
                for gate in heavyGates where gate.mainTerminal {
                    var forced=request
                    forced[slot]=gate.id
                    if base.scheduled(aircraft:ids,reverse:west,gateRequests:forced) != nil {
                        failures.append(label+" unused terminal gate "+gate.id)
                    }
                }
            }
            for flight in airport.flights {
                seen.insert(flight.aircraft)
                inspect(airport,flight,plan,label+" \(wave) \(flight.aircraft)")
            }
            for (i,a) in airport.flights.enumerated() {
                for b in airport.flights.prefix(i) { compare(a,b,plan,label) }
            }
        }
        let eligible=Set(profiles.filter { plan.family.largeSite || $0.id != "a388" }.map(\.id))
        if seen != eligible { failures.append(label+" incomplete coverage") }
    }

    mutating func inspect(_ airport:EstuaryAirport,_ f:EstuaryAirport.Flight,_ plan:AirportPlan,_ label:String) {
        let p=f.motion.plane, s=f.stand, frames=f.motion.frames
        guard let player=AirportReplay(airport:airport,id:f.id), player.milestones.count==11,
              player.milestones==player.milestones.sorted(),s.isHeavy==p.heavy,s.isContact,
              let h=f.events["holdShort"],let l=f.events["lineUp"],let k=f.events["parked"],
              let tow=f.events["pushback"],let taxi=f.events["taxiOut"],
              let queue=f.events["queue"],let advance=f.events["advance"],
              let takeoff=f.events["takeoff"],let lift=f.events["climb"] else { failures.append(label+" phases");return }
        turns+=1
        guard let stand=airport.stands.first(where:{$0.id==f.gate}), stand.accepts(p), stand.width>=p.clearanceSpan+8 else {
            failures.append(label+" insufficient wing clearance");return
        }
        if stand.mainTerminal {
            mainTerminalTurns+=1
            if p.id=="b779" { mainTerminal777+=1 }
        }
        if p.id=="a388" { superTurns+=1 }
        func replay(_ i:Int)->EstuaryAirport.Pose { player.sample(at:Double(i)/2) }
        let gate=replay(k), dock=replay(k+65), stop=replay(h)
        let forward=frames[k].forward
        let nose=frames[k].point+forward*p.reference
        let target=nose+s.outward*p.door.x+s.port*p.door.z
        let door=SIMD3(target.x,gate.height+p.door.y,-target.y)
        if simd_distance(nose,s.nose)>0.001 || dock.bridge != 1 || simd_distance(dock.bridgeDoor,door)>0.001 ||
           !gate.crew.contains(where:{$0.signal=="stop"}) || !dock.crew.contains(where:{$0.model=="belt"}) ||
           replay(tow).bridge != 0 || !replay(tow).crew.contains(where:{$0.signal=="tow"}) ||
           !replay(taxi-1).crew.isEmpty || !replay(taxi).crew.isEmpty { failures.append(label+" ramp") }
        if p.id=="a388" {
            // Native belt root on the service side. The web loader docks
            // into an open hold and uses a different offset from the skin.
            let beltPoint=nose+s.outward*51.11227-s.port*1.94
            let target=Point(beltPoint.x,-beltPoint.y)
            let working=dock.crew.filter { $0.model=="belt" }
            let setup=replay(k+42).crew.first { $0.model=="belt" }
            let stowed=replay(tow-70).crew.first { $0.model=="belt" }
            if working.count != 1 || abs(working[0].boom-0.90352530)>1e-7 ||
                simd_distance(working[0].point,target)>0.001 || setup?.boom != 0 || stowed?.boom != 0 {
                failures.append(label+" A380 belt")
            }
        }
        let r=plan.runways[f.motion.outbound]
        let run=simd_distance(frames[takeoff].point,frames[lift].point)
        let roll=AirportAircraft.rolls[p.id]!
        if abs(run-roll.length)>0.001 || run+148>r.length || abs(Double(lift-takeoff)/2-roll.seconds)>=0.5 {
            failures.append(label+" performance")
        }
        let matched=airport.holds.contains { bar in
            guard bar.runway.split(separator:"-").contains(Substring(f.departure)) else { return false }
            let d=bar.point-stop.point, u=Point(frames[h].forward.x,-frames[h].forward.y)
            return simd_dot(u,bar.forward)>0.95 && abs(simd_dot(d,Point(-u.y,u.x)))<12.5 &&
                abs(simd_dot(d,u)-48/abs(u.y))<2 && simd_dot(d,bar.forward)>p.reference+4
        }
        if !matched { failures.append(label+" hold marker \(f.departure) \(stop.point)") }
        shortestHold=min(shortestHold,Double(l-h)/2)
        queued+=advance-queue
        held+=l-h
        if l-h<24 || advance-queue<8 || player.time("holdShort") != Double(h)/2 { failures.append(label+" duration") }
        var bad=Set<String>()
        // Compare the replay clock to the physical runway exit and line-up.
        // Do not derive expectations from the fold implementation under test.
        let inbound=plan.runways[f.motion.inbound]
        let fold=frames.firstIndex {
            $0.phase == .taxiIn && abs(simd_dot($0.point-Point(inbound.x,inbound.z),inbound.normal)) >= inbound.width/2+42
        }
        if p.id=="b779" {
            guard let fold, f.time("runwayVacated")==f.start+Double(fold)/2,
                  f.time("extendTips")==f.start+Double(l)/2-20,
                  fold+40<=k, l-h>=40 else { failures.append(label+" fold events");return }
            foldedTurns+=1
        }
        var odometer=0.0
        for i in frames.indices {
            let a=frames[i], pose=replay(i)
            ticks+=1
            let expectedFold:Double
            if p.id=="b779",let fold {
                let t=min(1.0,max(0.0,Double(min(i-fold,l-i))/40))
                expectedFold=t*t*(3-2*t)
            } else { expectedFold=0 }
            let actual=player.wingFold(on:f,at:f.start+Double(i)/2)
            if !actual.isFinite || abs(Double(actual)-expectedFold)>0.0001 { bad.insert("wing fold") }
            if i>0 {
                let last=frames[i-1]
                if last.phase != .final && last.phase != .climb {
                    odometer += simd_distance(a.point,last.point)*(last.phase == .pushback ? -1:1)
                }
            }
            if !pose.wheelDistance.isFinite || abs(pose.wheelDistance-odometer)>0.0001 { bad.insert("wheel travel") }
            if p.id=="a388" && a.phase != .final && a.phase != .climb {
                let left=Point(a.forward.y,-a.forward.x)
                for wheel in p.wheels {
                    let q=a.point+a.forward*(p.reference-wheel.x)+left*wheel.y
                    let world=Point(q.x,-q.y)
                    if let top=airport.pavementHeight(at:world),top<=pose.height+0.001 { gearChecks+=1 }
                    else { bad.insert("wheel support") }
                }
                let degrees=abs(pose.steering)*42
                let amount=a.phase != .pushback && pose.speed>0 && pose.speed<=30*1852.0/3600 ? max(0,(degrees-20)/50):0
                let command=pose.steering<0 ? -amount:amount
                if !pose.mainSteering.isFinite || abs(pose.mainSteering-command)>0.0001 { bad.insert("body gear steering") }
                if abs(pose.mainSteering)>0.001 { bodySteering+=1 }
            }
            if simd_distance(pose.point,Point(a.point.x,-a.point.y))>0.0001 ||
                pose.phase != a.phase.rawValue || abs(pose.height-a.height)>0.0001 { bad.insert("native") }
            if (h..<l).contains(i) || (queue..<advance).contains(i) || (k..<tow).contains(i) ||
                (taxi-36..<taxi).contains(i) {
                if pose.speed>0.001 { bad.insert("lost stop") }
            }
            if a.phase == .taxiIn || a.phase == .taxiOut {
                if pose.taxiway.isEmpty { bad.insert("unnamed") }
                for (j,r) in plan.runways.enumerated() where j != f.motion.inbound || a.phase == .taxiOut {
                    let delta=a.point-Point(r.x,r.z)
                    if abs(simd_dot(delta,r.axis))<r.length/2 && abs(simd_dot(delta,r.normal))<75 {
                        if !pose.clearance.contains("cross") { bad.insert("crossing") }
                        let prev=simd_dot(frames[i-1].point-Point(r.x,r.z),r.normal)
                        if (prev<0) != (simd_dot(delta,r.normal)<0) { crossings+=1 }
                    }
                }
            }
            if i+1>=frames.count { continue }
            let b=frames[i+1],d=b.yaw-a.yaw,angle=abs(atan2(sin(d),cos(d)))
            let request=atan(angle*p.wheelbase/max(0.5,simd_distance(a.point,b.point)))*180/Double.pi
            steering=max(steering,request)
            if request>42 || abs(pose.steering)>1 { bad.insert("steering") }
            if !pose.bridge.isFinite || !(0...1).contains(pose.bridge) ||
                (pose.bridge>0 && (a.phase != .parked || simd_distance(pose.bridgeDoor,door)>0.001)) {
                bad.insert("bridge")
            }
            if i>=tow && i<taxi-36 {
                guard let tug=pose.crew.first(where:{$0.signal=="tow" && $0.model==(s.isHeavy ? "heavy":"pushback")}),
                      pose.crew.filter({$0.model=="walker"}).count==2 else { bad.insert("tug");continue }
                let axle=a.point+a.forward*(p.reference-p.noseGear)
                let heading=a.yaw+pose.steering*42*Double.pi/180
                let head=axle+Point(cos(heading),sin(heading))*(5.49+(s.isHeavy ? 8.382:4.672))
                if simd_distance(tug.point,Point(head.x,-head.y))>0.001 { bad.insert("tow hitch") }
            }
        }
        if !bad.isEmpty { failures.append(label+" "+bad.sorted().joined(separator:", ")) }
        tows.append(Tow(aircraft:p.id,nose:s.nose,entry:s.entry,heavy:p.heavy,
                         frames:frames[tow..<taxi].map { [$0.point.x,$0.point.y,$0.yaw] }))
    }

    mutating func compare(_ a:EstuaryAirport.Flight,_ b:EstuaryAirport.Flight,_ plan:AirportPlan,_ label:String) {
        let first=max(a.time("landing")!,b.time("landing")!)
        let last=min(a.time("climb")!,b.time("climb")!)
        if first>=last { return }
        intervals+=1
        // Closest point on each linear interval covers all interpolated
        // timestamps, including the tenths between native keyframes.
        let gap=a.motion.plane.radius+b.motion.plane.radius+4
        for i in Int(first*2)..<Int(last*2) {
            let x=i-a.motion.start, y=i-b.motion.start
            let v=a.motion.frames[x].point-b.motion.frames[y].point
            let u=a.motion.frames[x+1].point-b.motion.frames[y+1].point-v
            let t=min(1,max(0,-simd_dot(v,u)/max(1e-10,simd_length_squared(u))))
            let distance=simd_length(v+u*t)
            pairs+=1
            closest=min(closest,distance)
            if distance<gap { failures.append(label+" separation");return }
        }
    }

    /// Vary the gate seeds independently of the reference matrix. Every
    /// sampled site must support the complete default bank in both flows.
    mutating func stress() {
        var id:UInt32=95849
        for family in AirportPlan.Family.allCases {
            for k in 0..<64 {
                id=id &* 1664525 &+ 1013904223
                let layout=AirportPlan.CrossingLayout.allCases[k%4]
                let p=AirportPlan(center:Point(107,215),elevation:36,yaw:Double(id%628)*0.01,seed:id,family:family,
                        crossing:layout,reclamation:family.largeSite && k%8>=4 ? .init(bridgeLength:4400):nil)
                let net=Airfield(p).assemble().network
                for west in [false,true] {
                    additionalBanks+=1
                    guard let a=EstuaryAirport(plan:p,origin:.zero,site:net,reverse:west),
                          a.flights.count==(family == .regional ? 3:family.largeSite ? 6:4) else {
                        failures.append("Seed sweep \(family) \(id) west \(west)")
                        continue
                    }
                    additionalFlights+=a.flights.count
                    if let jet=a.flights.first(where:{ $0.aircraft=="b779" }), !jet.stand.isSatellite {
                        additionalTerminal777+=1
                    }
                }
            }
        }
        print("Seed sweep",additionalBanks,"banks",additionalFlights,"flights")
    }

    mutating func export(_ url:URL) throws {
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.sortedKeys]
        try encoder.encode(tows).write(to:url.appendingPathComponent("tow.json"))
        tows=[]
        try encoder.encode(self).write(to:url.appendingPathComponent("acceptance.json"))
        for f in failures.prefix(12) { print(f) }
        print(fields.count,"fields",turns,"turns",ticks,"ticks",intervals,"pairs",closest,"m",steering,"deg",failures.count,"failures")
    }
}
