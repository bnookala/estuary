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
        let length,span,reference,noseGear,mainGear,halfTrack,touchdown,rotate:Double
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
    var additionalBanks=0,additionalFlights=0
    var turns=0, ticks=0, pairs=0, intervals=0, crossings=0, queued=0, held=0, rejects=0
    var closest=Double.infinity, steering=0.0, shortestHold=Double.infinity
    let profiles=AirportAircraft.fleet.map { p -> Profile in
        let roll=AirportAircraft.rolls[p.id]!
        return Profile(id:p.id,length:p.length,span:p.span,reference:p.reference,noseGear:p.noseGear,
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
        let heavy=AirportAircraft.fleet.filter(\.heavy).map(\.id)
        let small=AirportAircraft.fleet.filter { !$0.heavy }.map(\.id)
        if base.stands.filter(\.heavy).count != 2 || base.scheduled(aircraft:Array(heavy.prefix(3))) != nil ||
            base.scheduled(aircraft:["b779"],closedGates:Set(base.stands.filter(\.heavy).map(\.id))) != nil {
            failures.append(label+" invalid assignment")
        } else { rejects+=2 }
        for wave in 0..<(heavy.count/2) {
            let ids=[heavy[wave*2],small[wave%small.count],heavy[wave*2+1],small[(wave+1)%small.count]]
            let west=(wave+Int(row.seed))%2==0
            guard let airport=base.scheduled(aircraft:ids,reverse:west),
                  airport.flights.map(\.aircraft)==ids, Set(airport.flights.map(\.gate)).count==ids.count else {
                failures.append(label+" wave \(wave) west \(west)"); continue
            }
            for flight in airport.flights {
                seen.insert(flight.aircraft)
                inspect(airport,flight,plan,label+" \(wave) \(flight.aircraft)")
            }
            for (i,a) in airport.flights.enumerated() {
                for b in airport.flights.prefix(i) { compare(a,b,plan,label) }
            }
        }
        if seen.count != profiles.count { failures.append(label+" incomplete coverage") }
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
        for i in frames.indices {
            let a=frames[i], pose=replay(i)
            ticks+=1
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
            if i>=tow && i<taxi-36 && !pose.crew.contains(where:{$0.signal=="tow"}) { bad.insert("tug") }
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
