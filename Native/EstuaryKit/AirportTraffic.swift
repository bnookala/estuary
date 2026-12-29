import Foundation
import simd

/// A replayable schedule on one half-second clock. The same reservations
/// drive native aircraft, the reference viewer and the fallback renderer.
struct AirportTraffic {
    enum Phase: String {
        case final, landing, taxiIn, parked, pushback, taxiOut, queue, holdShort, lineUp, takeoff, climb
    }
    struct Frame {
        let point: Point
        let height, yaw: Double
        let phase: Phase
        var missed=false
        var forward:Point { Point(cos(yaw),sin(yaw)) }
    }
    struct Flight {
        let stand, inbound, outbound: Int
        let frames: [Frame]
        let start: Int
        let plane:AirportAircraft
        var scale:Double { plane.reference/18.85 }
        let tint: Int
    }

    let flights: [Flight]
    let period, epoch: Int
    let reverse: Bool
    let parkedCenters:[Point]

    init(plan:AirportPlan,network:AirportNetwork,model:SiteModel,reverse:Bool? = nil,
         manifest:[AirportAircraft]? = nil,closedStands:Set<Int> = [],closedStrips:Set<Int> = [],
         delays:[Int:Double] = [:],holds:[Int:Double] = [:],missed:Set<Int> = [],
         assignments:[Int:Int]=[:]) {
        let strips=plan.runways
        let active=strips.indices.filter { !strips[$0].isCrosswind && !closedStrips.contains($0) }
        let flow=reverse ?? (plan.seed & 1 == 1)
        self.reverse=flow
        let size=plan.family == .regional ? 3:plan.family.largeSite ? 6:4
        let types=["b779","a20n","b77w","a21n","b38m","a223"].prefix(size)
        let roster=manifest ?? types.compactMap { AirportAircraft.types[$0] }
        let markers=network.holds
        let clearance=Clearance(network.obstacles)
        var board=Reservations(strips:strips)
        var turns=[Flight]()
        var nextArrival=0, nextRelease=0
        let gates=network.stands.indices.filter { network.stands[$0].isContact && !closedStands.contains($0) }
        let narrow=gates.filter { !network.stands[$0].isHeavy }, heavy=gates.filter { network.stands[$0].isHeavy }
        let primary=heavy.filter { !network.stands[$0].isSatellite }
        let satellite=heavy.filter { network.stands[$0].isSatellite }
        var used=Set<Int>()
        for (i,plane) in roster.enumerated() {
            guard let outbound=active.last else { break }
            let inbound=active[i%max(1,active.count-1)]
            // Keep seeded variety within each group. A satellite is a
            // fallback only after checking all main concourse routes.
            func rotate(_ group:[Int]) -> [Int] {
                guard !group.isEmpty else { return [] }
                let first=(Int(plan.seed)+i*max(1,group.count/size))%group.count
                return Array(group[first...]+group[..<first])
            }
            let ordered=plane.heavy ? rotate(primary)+rotate(satellite) : rotate(narrow)
            var selected=false
            for gate in ordered {
                if used.contains(gate) || (assignments[i] ?? gate) != gate ||
                    (assignments[i]==nil && assignments.values.contains(gate)) { continue }
                let stand=network.stands[gate]
                guard plane.fits(heavy:stand.isHeavy,width:plan.bayWidth(heavy:stand.isHeavy,satellite:stand.isSatellite)),
                      let arrival=network.route(stand:gate,runway:inbound,reverse:flow,arriving:true),
                      let departure=network.route(stand:gate,runway:outbound,reverse:flow,arriving:false) else { continue }
                let motion=Movement(ground:plan.family.largeSite ? 0.62:0.50,reverse:flow,plane:plane,
                                    pavement:network.pavement,clearance:clearance)
                let axle=stand.nose+stand.outward*plane.mainGear
                guard let incoming=motion.arrive(strips[inbound],via:arrival,stop:axle,missed:missed.contains(i)),
                      let tow=network.release(stop:axle,route:departure,radius:plane.turnRadius),
                      let outgoing=motion.depart(strips[outbound],via:tow),
                      motion.valid(incoming,plan),motion.valid(outgoing.taxi,plan),
                      motion.valid(outgoing.advance,plan),motion.valid(outgoing.roll,plan),
                      simd_distance(outgoing.taxi.first!.point,incoming.last!.point)<0.0001,
                      let taxi=outgoing.taxi.firstIndex(where:{$0.phase == .taxiOut}),taxi>0,
                      simd_distance(outgoing.taxi[taxi-1].point,outgoing.taxi[taxi].point)<0.0001,
                      motion.aligned(outgoing.hold,with:strips[outbound],markers:markers) else { continue }
                let landing=board.protected(incoming,runway:inbound,arriving:true)
                let launch=board.protected(outgoing.roll,runway:outbound,arriving:false)
                let delay=Int(ceil((delays[i] ?? 0)*2))
                var start=board.firstSlot(landing,from:nextArrival)
                // Never reserve half of a turn. An arrival delayed by an occupied
                // stand must shift every subsequent ground and departure slot.
                var departureFrames=[Frame](), ready=0, release=0
                while true {
                    let parked=start+incoming.count
                    ready=parked+180+delay
                    while true {
                        let second=ready+outgoing.taxi.count
                        let advance=max(second+8,nextRelease-128)
                        let hold=advance+outgoing.advance.count
                        let dwell=plane.id=="b779" ? AirportAircraft.tipTicks:24
                        release=board.firstSlot(launch,from:max(hold+dwell+Int(ceil((holds[i] ?? 0)*2)),nextRelease))
                        departureFrames=outgoing.taxi
                        departureFrames+=repeatElement(outgoing.queue,count:advance-second)
                        departureFrames+=outgoing.advance
                        departureFrames+=repeatElement(outgoing.hold,count:release-hold)
                        if board.free(departureFrames,from:ready) { break }
                        ready+=16
                    }
                    if board.free(Array(repeating:incoming.last!,count:ready-parked),from:parked) { break }
                    start=board.firstSlot(landing,from:start+32)
                }
                let turn=incoming+Array(repeating:incoming.last!,count:ready-start-incoming.count)+departureFrames+outgoing.roll
                board.reserve(landing,at:start)
                board.reserve(board.protected(Array(turn[incoming.count..<(release-start)])),at:start+incoming.count)
                board.reserve(launch,at:release)
                turns.append(Flight(stand:gate,inbound:inbound,outbound:outbound,frames:motion.rideHeight(turn),start:start,plane:plane,
                                    tint:[0x326183,0xa13736,0x2e9692][i%3]))
                nextArrival=start+232
                nextRelease=release+192
                used.insert(gate)
                selected=true
                break
            }
            if !selected { break }
        }
        flights=turns
        period=max(1,turns.map { $0.start+$0.frames.count }.max() ?? 0)
        epoch=turns.first.map { f in f.start+(f.frames.firstIndex { $0.phase == .takeoff } ?? 0) } ?? 0
        // Remove scenery-only jets that would obstruct the assigned paths,
        // including any aircraft already occupying a selected nose stop.
        let parked=model.parts.filter { $0.mesh=="airliner" }
        parkedCenters=parked.compactMap { jet in
            let nose=jet.position+jet.axis*(18.85*jet.width)
            if used.contains(where:{ simd_distance_squared(network.stands[$0].nose,nose)<4 }) { return jet.position }
            for flight in turns {
                let gap=flight.plane.radius+19.4*jet.width+4
                if flight.frames.contains(where:{ $0.height<4 && simd_distance_squared(jet.position,$0.point)<gap*gap }) {
                    return jet.position
                }
            }
            return nil
        }
    }

    func write(plan:AirportPlan,datum:Double,to bytes:inout Data,directory d:inout Directory) {
        for flight in flights {
            let samples = flight.frames.map { f -> SIMD4<Float> in
                let p = plan.world(f.point)
                return SIMD4(Float(p.x),Float(datum+f.height),Float(p.y),Float(plan.yaw+f.yaw))
            }
            let s = Float(flight.scale)
            d.tracks.append(.init(mesh:"airliner",tint:flight.tint,offset:bytes.store(samples),count:samples.count,
                                  w:s,h:s,d:s,period:Float(period)/2,flightStart:Float(flight.start-epoch)/2))
        }
    }

    /// Slots protect the full runway (including a taxi crossing) as well as
    /// separation on the apron. Only intersecting time intervals compete.
    struct Reservations {
        struct Slot {
            enum Movement { case other, taxi, clearingStand }
            let point: Point
            let height, yaw: Double
            let mask: Int
            let movement: Movement

            /// On a shared stub, keep the tug from releasing a jet facing
            /// oncoming traffic. Both noses must point along the same lane,
            /// within half the width of a 36 m widebody taxiway.
            func meetsPushback(_ other:Slot) -> Bool {
                guard movement == .clearingStand || other.movement == .clearingStand,
                      movement != .other, other.movement != .other else { return false }
                let d=other.point-point, across=Point(-d.y,d.x)
                let u=Point(cos(yaw),sin(yaw)), v=Point(cos(other.yaw),sin(other.yaw))
                return simd_dot(d,u)>0 && simd_dot(d,v)<0 &&
                    abs(simd_dot(across,u))<=18 && abs(simd_dot(across,v))<=18
            }
        }
        static let groundGap=96.0
        // A jet at 10.5 m/s can cover 189 m during the 18 s tug detach.
        // Round that distance plus the usual separation up to 300 m.
        static let pushbackLookahead=300.0
        let strips: [AirportPlan.Runway]
        var slots = [[Slot]]()

        func protected(_ frames:[Frame],runway:Int? = nil,arriving:Bool = false) -> [Slot] {
            let firstRoll = frames.firstIndex { $0.phase == .landing } ?? 0
            let missed=frames.firstIndex { $0.missed }
            let lift = frames.firstIndex { $0.phase == .climb } ?? frames.count
            var release:Point?
            return frames.enumerated().map { i,f in
                var mask = 0
                if f.height<6 {
                    for (j,r) in strips.enumerated() {
                        let p = f.point-Point(r.x,r.z)
                        if abs(simd_dot(p,r.axis)) < r.length/2+56 && abs(simd_dot(p,r.normal))<122 {
                            mask |= 1 << j
                        }
                    }
                }
                if let runway {
                    if let missed, i>=missed-148 && i<missed+180 { mask |= 1 << runway }
                    if arriving ? (i>=firstRoll-148 && f.phase != .taxiIn && f.phase != .parked) : i<lift+88 {
                        mask |= 1 << runway
                    }
                }
                // Protect the exit through the stationary detach and
                // until the aircraft has taxied 96 m clear of the tug.
                let movement:Slot.Movement
                switch f.phase {
                case .pushback:
                    release=f.point
                    movement = .clearingStand
                case .taxiOut:
                    if let p=release, simd_distance_squared(p,f.point)>=Self.groundGap*Self.groundGap { release=nil }
                    movement = release == nil ? .taxi:.clearingStand
                case .taxiIn,.queue,.holdShort: movement = .taxi
                default: movement = .other
                }
                return Slot(point:f.point,height:f.height,yaw:f.yaw,mask:mask,movement:movement)
            }
        }
        func free(_ frames:[Frame],from:Int) -> Bool { free(protected(frames),from:from) }
        func free(_ path:[Slot],from:Int) -> Bool {
            guard from<slots.count else { return true }
            for i in 0..<min(path.count,slots.count-from) {
                let p = path[i]
                for q in slots[from+i] {
                    if p.mask & q.mask != 0 { return false }
                    guard abs(p.height-q.height)<100 else { continue }
                    let gap = max(p.height,q.height)>5 ? 240.0:Self.groundGap
                    let distance=simd_distance_squared(p.point,q.point)
                    if distance<gap*gap { return false }
                    if distance<Self.pushbackLookahead*Self.pushbackLookahead && p.meetsPushback(q) { return false }
                }
            }
            return true
        }
        func firstSlot(_ path:[Slot],from:Int) -> Int {
            var t = from
            while !free(path,from:t) { t += 16 }
            return t
        }
        mutating func reserve(_ path:[Slot],at start:Int) {
            if slots.count<start+path.count { slots += repeatElement([],count:start+path.count-slots.count) }
            for (i,p) in path.enumerated() { slots[start+i].append(p) }
        }
    }
}

private extension AirportTraffic {
    /// Bin the static footprints once per bank. Distances use the oriented
    /// footprint, including narrow light masts. A circular aircraft envelope
    /// covers intermediate headings and every angle of a folding wing.
    struct Clearance {
        struct Box {
            let center,axis,half:Point
            func blocks(_ p:Point,_ reach:Double) -> Bool {
                let d=p-center
                let local=Point(simd_dot(d,axis),axis.x*d.y-axis.y*d.x)
                let gap=simd_max(.zero,simd_abs(local)-half)
                return simd_length_squared(gap)<reach*reach
            }
        }
        private var bins=[SIMD2<Int>:[Box]]()
        private static func key(_ p:Point) -> SIMD2<Int> { SIMD2<Int>(floor(p/100)) }
        init(_ obstacles:[SiteModel.Part]) {
            let reach=AirportAircraft.fleet.map(\.radius).max()!+3
            for part in obstacles {
                let lo=Self.key(part.position-part.extent-reach),hi=Self.key(part.position+part.extent+reach)
                let box=Box(center:part.position,axis:part.axis,half:Point(part.width,part.depth)/2)
                for x in lo.x...hi.x {
                    for z in lo.y...hi.y { bins[SIMD2(x,z),default:[]].append(box) }
                }
            }
        }
        func blocked(_ point:Point,radius:Double) -> Bool {
            // The radius includes two metres. Add two for the margin and
            // one to cover the midpoint between consecutive 2 m samples.
            bins[Self.key(point)]?.contains { $0.blocks(point,radius+3) } ?? false
        }
    }

    struct Movement {
        let ground:Double
        let reverse:Bool
        let plane:AirportAircraft
        let pavement:AirportPavement?
        let clearance:Clearance

        func frame(_ p:Point,_ facing:Point,_ phase:Phase,_ height:Double=0) -> Frame {
            Frame(point:p,height:ground+height,yaw:atan2(facing.y,facing.x),phase:phase)
        }

        /// Follow the physical apron, taxi bridges and strips. Use the
        /// highest supporting wheel surface with a two-centimetre skin.
        /// Feather small seams in distance, so stopping never moves the rig.
        func rideHeight(_ track:[Frame])->[Frame] {
            guard let pavement else { return track }
            var frames=track
            let gear=plane.wheels
            for i in track.indices {
                let f=track[i]
                if f.phase == .final || f.phase == .climb { continue }
                let u=f.forward,port=Point(u.y,-u.x)
                var level=0.0
                for wheel in gear {
                    let p=f.point+u*(plane.reference-wheel.x)+port*wheel.y
                    level=max(level,pavement.height(p) ?? 0)
                }
                frames[i]=frame(f.point,u,f.phase,level+0.02-ground)
            }
            func soften(_ i:Int,from j:Int) {
                let a=frames[i],b=frames[j]
                guard a.phase != .final && a.phase != .climb && b.phase != .final && b.phase != .climb else { return }
                let floor=b.height-0.015*simd_distance(a.point,b.point)
                if a.height<floor { frames[i]=Frame(point:a.point,height:floor,yaw:a.yaw,phase:a.phase) }
            }
            for i in 1..<frames.count { soften(i,from:i-1) }
            for i in (1..<frames.count).reversed() { soften(i-1,from:i) }
            return frames
        }

        func aligned(_ hold:Frame,with strip:AirportPlan.Runway,markers:[RunwayHold]) -> Bool {
            let u=hold.forward
            let q=hold.point-Point(strip.x,strip.z)
            let across=simd_dot(q,strip.normal)
            let distance=((across>0 ? 75.0:-75.0)-across)/simd_dot(u,strip.normal)
            guard distance>plane.reference+4 else { return false }
            return markers.contains { bar in
                let d=bar.center-hold.point
                // The 777-9 opens its wings here, facing the marked runway entry.
                let folding = plane.id=="b779"
                return simd_dot(bar.forward,u)>(folding ? 0.99:0.95)
                    && abs(simd_dot(d,Point(-u.y,u.x)))<(folding ? 6:12.5)
                    && abs(simd_dot(d,u)-distance)<2 && simd_dot(d,bar.forward)>plane.reference+4
            }
        }

        func arrive(_ strip:AirportPlan.Runway,via route:[Point],stop:Point,missed:Bool) -> [Frame]? {
            let axis=strip.axis*(reverse ? -1.0:1)
            let threshold=strip.point(reverse ? strip.end:strip.start)
            let touchdown=threshold+axis*310
            let exit=route[0]-axis*68
            let distance=simd_distance(touchdown,exit)
            let speed=plane.touchdown
            guard distance>(speed*speed-64)/5,let way=AirportPath([exit]+route+[stop],radius:plane.turnRadius)
            else { return nil }
            var path=[Frame]()
            for tick in stride(from:312,through:1,by:-1) {
                let d=Double(tick)*speed/2
                let y=d>=120 ? (d-60)*0.056:d*d*0.056/240
                path.append(frame(touchdown-axis*d,axis,.final,y))
            }
            if missed {
                // Decision at about 55 m above the deck. Climb straight
                // ahead, fly a racetrack, and rejoin the original final at
                // its first timestamp. Both approaches reserve the runway.
                let decision=path.firstIndex { $0.height-ground<55 }!
                let abeam=path[decision],entry=path[0]
                let side=Point(-axis.y,axis.x)
                let forward=7700.0
                let back=forward+simd_distance(abeam.point,entry.point)
                let r=1850.0, arc=Double.pi*r
                let length=forward+back+2*arc
                let n=Int(ceil(length*2/speed))
                var detour=[Frame]()
                for k in 0..<n {
                    let d=length*Double(k)/Double(n)
                    let center:Point, direction:Point
                    if d<forward {
                        center=abeam.point+axis*d
                        direction=axis
                    } else if d<forward+arc {
                        let a=(d-forward)/r
                        center=abeam.point+axis*(forward+r*sin(a))+side*(r*(1-cos(a)))
                        direction=axis*cos(a)+side*sin(a)
                    } else if d<forward+arc+back {
                        center=entry.point+axis*(length-arc-d)+side*(2*r)
                        direction = -axis
                    } else {
                        let a=(length-d)/r
                        center=entry.point-axis*(r*sin(a))+side*(r*(1-cos(a)))
                        direction=axis*cos(a)-side*sin(a)
                    }
                    let altitude=min(abeam.height+d*0.07,entry.height+160,entry.height+(length-d)*0.056)
                    var sample=frame(center,direction,.final,altitude-ground)
                    sample.missed=true
                    detour.append(sample)
                }
                path=Array(path.prefix(decision))+detour+path
            }
            let ticks=Int((4*distance/(speed+8)).rounded())
            for i in 0..<ticks {
                let t=Double(i)/Double(ticks)
                let s=distance*t*(2*speed+(8-speed)*t)/(speed+8)
                path.append(frame(touchdown+axis*s,axis,.landing))
            }
            path+=way.drive(.taxiIn,ground:ground,plane:plane,start:8)
            path.append(way.pose(way.length,.parked,ground,plane))
            return path
        }

        struct Departure {
            let taxi,advance,roll: [Frame]
            let queue,hold: Frame
        }
        /// Reject the candidate and try another gate before reserving any
        /// resources. Steering is evaluated at the axle, before animation
        /// clamps, also for short, closely spaced junctions.
        func valid(_ frames:[Frame],_ plan:AirportPlan) -> Bool {
            for (a,b) in zip(frames,frames.dropFirst()) where a.phase != .final && a.yaw != b.yaw {
                let d=b.yaw-a.yaw, angle=abs(atan2(sin(d),cos(d)))
                if angle*plane.wheelbase > 0.899*max(0.5,simd_distance(a.point,b.point)) { return false }
            }
            guard let pavement else { return false }
            let decks=plan.shoreline?.crossings ?? []
            func supported(_ p:Point)->Bool {
                guard pavement.supports(p) else { return false }
                guard let shore=plan.shoreline else { return true }
                return decks.contains { $0.width>=60 && abs(p.x-$0.x)<$0.width/2 && p.y >= $0.start && p.y <= $0.end }
                    || shore.signedDistance(p)<=0.01
            }
            let wheels=plane.wheels.map { Point(plane.reference-$0.x,$0.y) }
            var prev=frames.first!
            for f in frames {
                defer { prev=f }
                if f.phase == .climb || f.phase == .final { continue }
                let n=prev.phase == .final ? 1:max(1,Int(ceil(simd_distance(prev.point,f.point)/2)))
                let u=f.forward, before=prev.forward
                for j in 1...n {
                    let t=Double(j)/Double(n)
                    let dir=j==n ? u:simd_normalize(before+(u-before)*t)
                    let p=prev.point+(f.point-prev.point)*t
                    if plane.heavy && clearance.blocked(p,radius:plane.radius) { return false }
                    let left=Point(dir.y,-dir.x)
                    for offset in wheels {
                        let wheel=p+dir*offset.x+left*offset.y
                        if !supported(wheel) { return false }
                    }
                }
            }
            return true
        }

        func depart(_ strip:AirportPlan.Runway,via tow:AirportNetwork.Tow) -> Departure? {
            let axis=strip.axis*(reverse ? -1.0:1)
            let portal=tow.taxi.last!, radius=plane.turnRadius
            let rollStart=portal+axis*68
            let profile=AirportAircraft.rolls[plane.id]!
            guard plane.canDepart(length:strip.length-148),
                  let push=AirportPath(tow.path,radius:radius),
                  let taxi=AirportPath(tow.taxi+[rollStart],radius:radius) else { return nil }
            var outbound=push.drive(.pushback,ground:ground,plane:plane)
            // Stationary tow release, crew walk-away and engine start.
            outbound+=repeatElement(push.pose(push.length,.pushback,ground,plane),count:36)
            var lo=max(0,taxi.length-420),hi=taxi.length
            for _ in 0..<28 {
                let mid=(lo+hi)/2, p=taxi.pose(mid,.holdShort,ground,plane).point
                if abs(simd_dot(p-portal,strip.normal))>123 { lo=mid } else { hi=mid }
            }
            let hold=hi, queue=hold-132
            guard queue>40 else { return nil }
            outbound+=taxi.drive(.taxiOut,ground:ground,plane:plane,to:queue)
            let advance=taxi.drive(.taxiOut,ground:ground,plane:plane,from:queue,to:hold)
            var roll=taxi.drive(.lineUp,ground:ground,plane:plane,from:hold)
            let aligned=taxi.pose(taxi.length,.lineUp,ground,plane)
            roll+=repeatElement(aligned,count:14)
            let ticks=Int(ceil(profile.seconds*2))
            for i in 0..<ticks {
                let t=Double(i)/Double(ticks)*Double(profile.distances.count-1)
                let k=Int(t), a=profile.distances[k], b=profile.distances[k+1]
                roll.append(frame(aligned.point+axis*(a+(b-a)*(t-Double(k))),axis,.takeoff))
            }
            let lift=aligned.point+axis*profile.length
            for i in 0...360 {
                let x=Double(i)*profile.speed/2
                let y=x<280 ? x*x*0.083/560:(x-140)*0.083
                roll.append(frame(lift+axis*x,axis,.climb,y))
            }
            return Departure(taxi:outbound,advance:advance,roll:roll,
                             queue:taxi.pose(queue,.queue,ground,plane),hold:taxi.pose(hold,.holdShort,ground,plane))
        }
    }
}
