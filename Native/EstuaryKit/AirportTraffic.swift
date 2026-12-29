import Foundation
import simd

/// The airport clock runs at two samples per second. Compile conflict-free
/// movements once, then the renderer may scrub or stream the tile in any order.
struct AirportTraffic {
    enum Phase: String {
        case final, landing, taxiIn, parked, pushback, taxiOut, queue, holdShort, lineUp, takeoff, climb
    }
    struct Frame {
        let point: Point
        let height, yaw: Double
        let phase: Phase
    }
    struct Flight {
        let stand, inbound, outbound: Int
        let frames: [Frame]
        let start: Int
        let scale: Double
        let tint: Int
    }

    let flights: [Flight]
    let period: Int
    let epoch: Int
    let reverse: Bool

    /// Each turnaround owns a stand. A common direction of flow is held for
    /// a whole cycle. The outer strip accepts arrivals, the terminal side
    /// handles departures, and a third parallel shares the arrival stream.
    init(plan: AirportPlan, network: AirportNetwork, model: SiteModel, reverse: Bool? = nil) {
        let strips = plan.runways
        let active = plan.activeRunways.count
        let flow = reverse ?? (plan.seed & 1 == 1)
        self.reverse = flow
        let count = plan.family == .regional ? 3 : plan.family.largeSite ? 6:4
        let jets = model.parts.filter { $0.mesh == "airliner" }
        let docks = model.parts.filter { $0.mesh == "drum" && $0.width == 4.6 }
        let gates = network.stands.indices.filter { network.stands[$0].isContact }
        let ramp = plan.family.largeSite ? 0.62:0.50
        var board = Reservations(strips:strips)
        var turns = [Flight]()
        var candidates = [Int]()
        if !gates.isEmpty {
            let first = Int(plan.seed)%gates.count
            for i in 0..<gates.count {
                let group = i%count
                let index = (first + group*(gates.count/count) + min(group,gates.count%count) + i/count)%gates.count
                candidates.append(gates[index])
            }
        }
        var nextArrival = 0, nextRelease = 0
        for gate in candidates where turns.count<count {
            let i = turns.count, inbound = i%max(1,active-1), outbound = active-1
            let stand = network.stands[gate]
            let outward = simd_normalize(stand.entry-stand.nose)
            let occupant = jets.first { simd_distance($0.position+$0.axis*(18.85*$0.width),stand.nose)<2 }
            let bridge = docks.first { simd_distance_squared($0.position,stand.nose)<64 }
            let scale = min(1.12,occupant?.width ?? (bridge?.height ?? 6.336)/6.6)
            let stop = stand.nose+outward*(18.85*scale)
            guard let arrival = network.route(stand:gate,runway:inbound,reverse:flow,arriving:true),
                  let departure = network.route(stand:gate,runway:outbound,reverse:flow,arriving:false),
                  arrival.count>1, departure.count>1 else { continue }
            let motion = Movement(ground:ramp,reverse:flow)
            let incoming = motion.arrive(strips[inbound],via:arrival,stop:stop)
            let outgoing = motion.depart(strips[outbound],via:departure,stop:stop)
            // Never dispatch through an occupied neighbouring stand. Include
            // the full wingspan of each parked wide-body, even on the bends.
            let other = jets.filter { $0.position != occupant?.position }
            let paths = [incoming,outgoing.taxi,outgoing.advance]
            guard !paths.contains(where: { path in
                path.contains { frame in
                    guard frame.height < 2 else { return false }
                    return other.contains {
                        let gap = 19.4*(scale+$0.width)+4
                        return simd_distance_squared(frame.point,$0.position)<gap*gap
                    }
                }
            }) else { continue }
            let landing = board.protected(incoming,runway:inbound,arriving:true)
            let launch = board.protected(outgoing.roll,runway:outbound,arriving:false)
            let start = board.firstSlot(landing,from:nextArrival)
            let parked = start+incoming.count
            // Ensure inbound and outbound ground routes have a protected
            // stand throughout the turnaround, including any delayed push.
            var ready = parked + 160
            var departureFrames = [Frame]()
            var release = 0
            while true {
                let second = ready+outgoing.taxi.count
                // Wait one aircraft length further back when the head of
                // the queue has not yet been cleared onto the runway.
                let advance = max(second+4,nextRelease-152)
                let hold = advance+outgoing.advance.count
                release = board.firstSlot(launch,from:max(hold+24,nextRelease))
                departureFrames = outgoing.taxi
                departureFrames += repeatElement(outgoing.queue,count:advance-second)
                departureFrames += outgoing.advance
                departureFrames += repeatElement(outgoing.hold,count:release-hold)
                if board.free(departureFrames,from:ready) { break }
                ready += 16
            }
            let turn = incoming + Array(repeating:incoming.last!,count:ready-parked) + departureFrames + outgoing.roll
            let nonFlying = board.protected(Array(turn[incoming.count..<(release-start)]))
            // A path may briefly pass an empty gate. If the assigned gate
            // would be blocked during the turn, leave it out of this bank.
            if !board.free(nonFlying,from:parked) { continue }
            board.reserve(landing,at:start)
            board.reserve(nonFlying,at:parked)
            board.reserve(launch,at:release)
            turns.append(Flight(stand:gate,inbound:inbound,outbound:outbound,frames:turn,start:start,
                                scale:scale,tint:occupant?.color ?? [0x326183,0xa13736,0x2e9692][i%3]))
            nextArrival = start+232
            nextRelease = release+192
        }
        flights = turns
        // No interpolation across a wrap. Aircraft enter and leave the
        // simulation well beyond both thresholds, on the extended axes.
        period = max(1,turns.map { $0.start+$0.frames.count }.max() ?? 0)
        epoch = turns.first.map { f in
            f.start + (f.frames.firstIndex { $0.phase == .takeoff } ?? 0)
        } ?? 0
    }

    var parkedCenters: [Point] {
        flights.compactMap { $0.frames.first { $0.phase == .parked }?.point }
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
    private struct Reservations {
        struct Slot {
            let point: Point
            let height: Double
            let mask: Int
        }
        let strips: [AirportPlan.Runway]
        var slots = [[Slot]]()

        func protected(_ frames:[Frame],runway:Int? = nil,arriving:Bool = false) -> [Slot] {
            let firstRoll = frames.firstIndex { $0.phase == .landing } ?? 0
            let lift = frames.firstIndex { $0.phase == .climb } ?? frames.count
            return frames.enumerated().map { i,f in
                var mask = 0
                if f.height<6 {
                    for (j,r) in strips.enumerated() {
                        let p = f.point-Point(r.x,r.z)
                        if abs(simd_dot(p,r.axis)) < r.length/2+46 && abs(simd_dot(p,r.normal))<76 {
                            mask |= 1 << j
                        }
                    }
                }
                if let runway {
                    if arriving ? (i>=firstRoll-148 && f.phase != .taxiIn && f.phase != .parked) : i<lift+88 {
                        mask |= 1 << runway
                    }
                }
                return Slot(point:f.point,height:f.height,mask:mask)
            }
        }
        func free(_ frames:[Frame],from:Int) -> Bool { free(protected(frames),from:from) }
        func free(_ path:[Slot],from:Int) -> Bool {
            guard from<slots.count else { return true }
            for i in 0..<min(path.count,slots.count-from) {
                let p = path[i]
                for q in slots[from+i] {
                    if p.mask & q.mask != 0 { return false }
                    let gap = max(p.height,q.height)>5 ? 220.0:56
                    if abs(p.height-q.height)<80 && simd_distance_squared(p.point,q.point)<gap*gap { return false }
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
    struct Movement {
        let ground: Double
        let reverse: Bool

        func frame(_ p:Point,_ facing:Point,_ phase:Phase,_ height:Double = 0) -> Frame {
            Frame(point:p,height:ground+height,yaw:atan2(facing.y,facing.x),phase:phase)
        }

        /// A straight final, rounded flare and constant-deceleration roll to
        /// the last exit. The aircraft passes over the threshold at about 15 m.
        func arrive(_ strip:AirportPlan.Runway,via route:[Point],stop:Point) -> [Frame] {
            let axis = strip.axis*(reverse ? -1.0:1)
            let threshold = strip.point(reverse ? strip.end:strip.start)
            let touchdown = threshold+axis*310
            var path = [Frame]()
            for tick in stride(from:312,through:1,by:-1) {
                let d = Double(tick)*34
                let y = d>=120 ? (d-60)*0.056:d*d*0.056/240
                path.append(frame(touchdown-axis*d,axis,.final,y))
            }
            let exitStart = route[0]-axis*38
            let distance = simd_distance(touchdown,exitStart)
            let ticks = Int((4*distance/(68+8)).rounded())
            for i in 0..<ticks {
                let t = Double(i)/Double(ticks)
                let s = distance*t*(68-30*t)/38
                path.append(frame(touchdown+axis*s,axis,.landing))
            }
            path += taxi([exitStart]+route+[stop],phase:.taxiIn,start:8,end:0)
            path.append(frame(stop,stop-route.last!,.parked))
            return path
        }

        struct Departure {
            let taxi,advance,roll: [Frame]
            let queue,hold: Frame
        }
        func depart(_ strip:AirportPlan.Runway,via route:[Point],stop:Point) -> Departure {
            let axis = strip.axis*(reverse ? -1.0:1)
            let start = route[0], portal = route.last!
            // Push the tail around the corner so the nose is already pointing
            // along the centreline when forward taxi begins.
            let tangent = simd_normalize(route[1]-start)
            let tugEnd = start-tangent*20
            var outbound = taxi([stop,start,tugEnd],phase:.pushback,start:0,end:0,backward:true)
            outbound += repeatElement(frame(tugEnd,tangent,.pushback),count:12)
            let rollStart = portal+axis*43
            // Split the surveyed path by distance, preserving every bend
            // upstream of the straight connector into the runway.
            let path = [tugEnd]+route
            let (before,after) = split(path,remaining:205)
            let (line,final) = split(after,remaining:98,normal:strip.normal)
            outbound += taxi(before,phase:.taxiOut,start:0,end:0)
            let advance = taxi(line,phase:.taxiOut,start:0,end:0)
            var roll = taxi(final+[rollStart],phase:.lineUp,start:0,end:0)
            roll += repeatElement(frame(rollStart,axis,.lineUp),count:12)
            // Accelerate from rest to rotation, then climb along the
            // extended centreline. Distance and velocity agree at liftoff.
            let ticks = Int(min(96,(strip.length-360)/18))
            let distance = Double(ticks)*18
            for i in 0..<ticks {
                let t = Double(i)/Double(ticks)
                roll.append(frame(rollStart+axis*(distance*t*t),axis,.takeoff))
            }
            let lift = rollStart+axis*distance
            for i in 0...360 {
                let x = Double(i)*36
                let y = x<280 ? x*x*0.083/560:(x-140)*0.083
                roll.append(frame(lift+axis*x,axis,.climb,y))
            }
            return Departure(taxi:outbound,advance:advance,roll:roll,
                             queue:frame(line[0],line[1]-line[0],.queue),
                             hold:frame(final[0],final[1]-final[0],.holdShort))
        }

        func split(_ path:[Point],remaining:Double,normal:Point? = nil) -> ([Point],[Point]) {
            var left = remaining
            for j in (1..<path.count).reversed() {
                let u = path[j]-path[j-1]
                let d = normal.map { -simd_dot(u,$0) } ?? simd_length(u)
                if d>=left && d>0 {
                    let p = path[j]-u*(left/d)
                    var a = Array(path[..<j]), b = Array(path[j...])
                    if simd_distance(a.last!,p)>0.01 { a.append(p) }
                    if simd_distance(b[0],p)>0.01 { b.insert(p,at:0) }
                    return (a,b)
                }
                left -= d
            }
            return ([path[0]],path)
        }

        /// Sample filleted corners by travel time. A forward and backward
        /// speed pass brakes before turns, queues, stops and jet bridges.
        func taxi(_ points:[Point],phase:Phase,start:Double,end:Double,backward:Bool = false) -> [Frame] {
            var path = [Point]()
            for p in points {
                if let last = path.last,simd_distance(last,p)<0.05 { continue }
                if path.count>1 {
                    let a = path[path.count-2], b = path.last!
                    if simd_dot(simd_normalize(b-a),simd_normalize(p-b))>0.99999 {
                        path.removeLast()
                    }
                }
                path.append(p)
            }
            guard path.count>=2 else { return [] }
            let cruise = backward ? 2.7:phase == .lineUp ? 6.5:10.5
            var samples = [path[0]], speed = [start]
            func add(_ p:Point,_ limit:Double) {
                let a = samples.last!, d = simd_distance(p,a)
                guard d>0.001 else { return }
                let n = Int(ceil(d/6))
                for j in 1...n {
                    samples.append(a+(p-a)*(Double(j)/Double(n)))
                    speed.append(j==n ? limit:cruise)
                }
            }
            for j in 1..<(path.count-1) {
                let p = path[j], a = path[j-1]-p, b = path[j+1]-p
                let cut = min(backward ? 19:27,min(simd_length(a),simd_length(b))*0.48)
                let u = simd_normalize(a)*cut, v = simd_normalize(b)*cut
                let limit = min(cruise,5.8+4*max(0,-simd_dot(simd_normalize(a),simd_normalize(b))))
                for k in 0...5 {
                    let t = Double(k)/5
                    add(p+u*((1-t)*(1-t))+v*(t*t),limit)
                }
            }
            add(path.last!,end)
            let count = samples.count
            for j in 1..<count {
                let d = simd_distance(samples[j],samples[j-1])
                speed[j] = min(speed[j],sqrt(speed[j-1]*speed[j-1]+2.1*d))
            }
            for j in (1..<count).reversed() {
                let d = simd_distance(samples[j],samples[j-1])
                speed[j-1] = min(speed[j-1],sqrt(speed[j]*speed[j]+2.1*d))
            }
            var time = 0.0, result = [Frame]()
            for j in 1..<count {
                let delta = samples[j]-samples[j-1], d = simd_length(delta)
                let duration = 2*d/max(0.4,speed[j]+speed[j-1])
                while Double(result.count)*0.5 < time+duration {
                    let dt = Double(result.count)*0.5-time
                    let t = dt*(speed[j-1]+0.5*(speed[j]-speed[j-1])*dt/duration)/d
                    result.append(frame(samples[j-1]+delta*t,backward ? -delta:delta,phase))
                }
                time += duration
            }
            // Average signed heading changes across the wheelbase. Turning
            // a segmented curve into one yaw step per mesh edge makes the
            // airframe visibly snap at every vertex, particularly at low speed.
            guard result.count>2 else { return result }
            var angles = [result[0].yaw]
            for f in result.dropFirst() {
                let a = angles.last!, d = f.yaw-a
                angles.append(a+atan2(sin(d),cos(d)))
            }
            let span = backward ? 6:4
            for i in result.indices {
                var sum = 0.0
                for j in (i-span)...(i+span) { sum += angles[min(max(0,j),angles.count-1)] }
                let f = result[i]
                result[i] = Frame(point:f.point,height:f.height,yaw:sum/Double(span*2+1),phase:phase)
            }
            return result
        }
    }
}
