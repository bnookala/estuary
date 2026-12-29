import Foundation
import simd

struct TrafficPose {
    let vehicle: TrafficVehicle
    let seed: UInt32
    let point: Point
    let level, yaw, rise: Double
    let braking: Bool
}

/// Through traffic on surveyed metropolitan streets. Bake a timetable per
/// lane, not per car or per frame. A stream can jump forward or backward
/// without warmup, and reducing density never changes the remaining paths.
struct RoadTraffic {
    /// A vehicle has cleared an intersection only after its rear bumper
    /// passes the far walk. All junction plans leave six seconds between
    /// closing one entry window and opening its conflicting movement.
    private struct Passage {
        let near, far: TrafficApproach
        var conflict: Double { near.openSeconds+6 }
    }

    private struct Stop {
        let distance, arrival, departure, ramp: Float
    }

    private struct Lane {
        let start, axis: SIMD2<Float>
        let length, speed, phase, period, duration: Float
        let seed: UInt32
        let firstHeight, firstStop, endStop: Int32
        let vehicle: TrafficVehicle
    }

    private var lanes = [Lane]()
    private var stops = [Stop]()
    private var heights = [Float]()

    /// During the street bake, ask only for the profile samples of lanes
    /// that survived scheduling. The temporary linked lists go away with
    /// the survey. An unowned strip never receives a usable sample.
    struct Grades {
        private struct Request {
            let point: SIMD2<Float>
            let next: Int32
        }
        private var heads: [Int32]
        private var requests = [Request]()
        init(_ graph: CitySurvey.Graph) {
            heads = Array(repeating:-1,count:graph.segments.count)
        }
        mutating func request(_ segment:Int,_ p:Point) -> Double {
            requests.append(Request(point:SIMD2<Float>(p),next:heads[segment]))
            heads[segment] = Int32(requests.count-1)
            return .nan
        }
        func fit(_ strip:StreetLighting.Strip, segment:Int, to traffic:inout RoadTraffic) {
            var key = heads[segment]
            while key >= 0 {
                let sample = requests[Int(key)]
                let p = Point(sample.point)
                if abs(simd_dot(p-strip.center,strip.axis)) <= (strip.length-1.3)/2+0.01 {
                    traffic.heights[Int(key)] = Float(strip.height(p))
                }
                key = sample.next
            }
        }
    }

    var storageBytes: Int {
        lanes.count * MemoryLayout<Lane>.stride + stops.count * MemoryLayout<Stop>.stride
            + heights.count * MemoryLayout<Float>.stride
    }

    /// A link points from an arriving end to its outgoing counterpart.
    /// Only join actual, aligned graph neighbours. Avoid conflicting
    /// through movements at an unsignalled, unclassified four-way junction.
    private static func links(_ graph: CitySurvey.Graph, _ widths: [Double],
                              _ junctions: TrafficJunctions) -> (next:[Int], margins:[Int:Double]) {
        var nodes = [Point:[Int]]()
        for (i,e) in graph.segments.enumerated() where !e.footpath && widths[i] >= 5.5 {
            guard simd_distance_squared(e.a,e.b)>0.01 else { continue }
            nodes[ApproachIndex.node(e.a),default:[]].append(2*i)
            nodes[ApproachIndex.node(e.b),default:[]].append(2*i+1)
        }
        var next = [Int](repeating:-1,count:graph.segments.count*2)
        var margins = [Int:Double]()
        func axis(_ key: Int) -> Point {
            let e = graph.segments[key/2]
            return simd_normalize(key%2 == 0 ? e.b-e.a : e.a-e.b)
        }
        for keys in nodes.values where (2...4).contains(keys.count) {
            func control(_ key:Int) -> TrafficApproach? {
                junctions.approach(key/2,atEnd:key%2 == 1)
            }
            let controlled = control(keys[0]) != nil
            var best = -1.0, pair = (-1,-1)
            for i in keys.indices {
                let a = keys[i], u = axis(a)
                for b in keys.dropFirst(i+1) where simd_dot(u,axis(b)) < -0.999999 {
                    let width = min(widths[a/2],widths[b/2])
                    if controlled && next[a] == -1 && next[b] == -1 &&
                       control(a)?.offset == control(b)?.offset {
                        next[a] = b
                        next[b] = a
                    } else if !controlled && width > best {
                        best = width
                        pair = (a,b)
                    }
                }
            }
            if best > 0 {
                next[pair.0] = pair.1
                next[pair.1] = pair.0
            }
            // A truck stopped at an oblique dead end must not project
            // into the through lane. Account for its full half-length.
            for a in keys where next[a] == -1 {
                let u = axis(a)
                for b in keys where a != b {
                    let dot = simd_dot(u,axis(b))
                    if dot <= 0 { continue }
                    let reach = (widths[b/2]+widths[a/2]*dot)/2+0.5
                    let distance = 8+reach/sqrt(max(0.000001,1-dot*dot))
                    if distance > (margins[a] ?? 18) { margins[a] = distance }
                }
            }
        }
        return (next,margins)
    }

    init(graph: CitySurvey.Graph, widths: [Double], junctions: TrafficJunctions,
         origin: Point, ground: (Int,Point)->Double) {
        let (next,margins) = Self.links(graph,widths,junctions)
        func point(_ key: Int) -> Point {
            let e = graph.segments[key/2]
            return key%2 == 0 ? e.a : e.b
        }
        func control(_ key: Int) -> TrafficApproach? {
            junctions.approach(key/2,atEnd:key%2 == 1)
        }
        // Rank by busy streets and real controls first. Break ties by
        // location so a dense tile cannot spend its budget in one corner.
        var starts = [(key:Int, rank:UInt32)]()
        for key in next.indices where next[key] == -1 {
            let edge = graph.segments[key/2]
            if edge.footpath || widths[key/2] < 5.5 { continue }
            let priority: UInt32 = next[key^1] != -1 ? (widths[key/2]>=9.5 ? 0:1):2
            let tie = planKey(point(key)+origin,0x1d38f29c)
            starts.append((key,(priority<<30) | (tie>>2)))
        }
        for start in starts.sorted(by:{ $0.rank < $1.rank }) {
            if storageBytes > 2_800_000 { break }
            let a = point(start.key)
            var end = start.key^1, width = widths[start.key/2]
            var widest = width
            var controls = [Passage]()
            var route = [end]
            while next[end] != -1 {
                if let arm = control(end), let far = control(next[end]) {
                    controls.append(Passage(near:arm,far:far))
                }
                end = next[end]^1
                route.append(end)
                width = min(width,widths[end/2])
                widest = max(widest,widths[end/2])
            }
            let b = point(end)
            guard let (first,final) = StreetNetworkMap.clip(a,b) else { continue }
            let run = simd_distance(first,final)
            guard run > 92 else { continue }
            let u = (final-first)/run
            // Left-hand traffic matches the side of the stop bars in
            // World.metal. Keep the inner lane inside the 3.5 m divider.
            let normal = Point(u.y,-u.x)
            let seed = planKey(a+origin,planKey(b+origin,0x35ca7bf2))
            guard route.allSatisfy({ abs(simd_dot(point($0)-a,normal))<0.08 }) else { continue }
            // Leave room for the longest vehicle and stop bars at the
            // outer ends. Do not launch a car in the off-tile survey apron.
            let margin = max(margins[start.key] ?? 18,(control(start.key)?.stopLine ?? 0)+9)
            let finish = max(margins[end] ?? 18,(control(end)?.stopLine ?? 0)+9)
            let length = run-margin-finish
            guard length > 54 else { continue }
            controls.removeAll { arm in
                let along = simd_dot(arm.near.center-first,u)
                return along<0 || along>run
            }
            // A through lane keeps the narrower envelope on both sides
            // of a taper. An extra lane exists only if it never merges.
            let inner = min(widest>=12.5 ? 1.75:2.2,width*0.25)
            var index = 0
            func sample(_ p:Point) -> Double {
                while index+1 < route.count && simd_dot(p-point(route[index]),u)>0 { index += 1 }
                return ground(route[index]/2,p)
            }
            addLane(first+u*margin+normal*inner,u,length,width,seed,controls,sample)
            if width>=12.5 {
                index = 0
                let outer = (3.5+width/2)*0.5
                addLane(first+u*margin+normal*outer,u,length,width,seed ^ 0xcf17b6b2,controls,sample)
            }
        }
    }

    /// With a constant acceleration ramp of duration 2h, the stopping
    /// distance is v*h. Relative to cruising, braking and pulling away
    /// each cost h seconds. Fit both ramps even on short adjacent blocks.
    private mutating func addLane(_ start:Point,_ axis:Point,_ length:Double,_ width:Double,
                                  _ seed:UInt32,_ controls:[Passage],_ ground:(Point)->Double) {
        let vehicle = TrafficVehicle.pick(seed:seed,heavy:width>=9.5)
        let bound = simd_max(simd_abs(start),simd_abs(start+axis*length))
        guard max(bound.x,bound.y)+hypot(vehicle.width,vehicle.length)/2 < CruiseColumn.width/2 else { return }
        var rng = CitySurvey.Random(state:seed)
        let phase = rng.draw()*TrafficApproach.cycle
        let limit = (width>=12.5 ? 12.7 : width>=9.5 ? 10.6:7.9)*(0.88+0.15*rng.draw())
        let bumper = vehicle.length/2+0.85
        let lines = controls.map { simd_dot($0.near.center-start,axis)-$0.near.stopLine-bumper }
        // A corridor needs room to clear each junction before stopping.
        var gap = length, last = 0.0
        for line in lines {
            gap = min(gap,line-last)
            last = line
        }
        gap = min(gap,length-last)
        guard gap > vehicle.length+6 else { return }
        let speed = min(limit,sqrt(gap*2.7))
        let ramp = speed/5.4
        let first = stops.count
        var delay = ramp
        var period = TrafficApproach.cycle
        for (i,passage) in controls.enumerated() {
            let line = lines[i], arm = passage.near
            let pass = line/speed+delay
            let clear = arm.stopLine+passage.far.stopLine+vehicle.length+1.1
            let nextLine = i+1 < lines.count ? lines[i+1] : length
            // Reserve the entire crossing plus the space occupied by the
            // truck. Even braking into the next red must clear the walk
            // before a conflicting approach can enter.
            let rolling = clear/speed+ramp
            let standing = rolling+ramp
            guard nextLine-line > clear, standing+0.4 < passage.conflict else {
                stops.removeSubrange(first...)
                return
            }
            let entry = phase+pass+0.85/speed
            if !arm.requiresFullStop && arm.mayEnter(at:entry) && arm.mayEnter(at:entry+0.1) &&
               arm.phase(at:entry)+rolling+0.2 < passage.conflict { continue }
            let arrival = pass+ramp
            let ready = phase+arrival+(arm.requiresFullStop ? 1.6:0.65)
            var release = arm.earliest(time:ready)+0.2
            let step = arm.phase(at:release)
            if step+1.2 >= arm.openSeconds || step+standing+0.2 >= passage.conflict {
                release += TrafficApproach.cycle-step+0.2
            }
            let departure = release-phase
            stops.append(Stop(distance:Float(line),arrival:Float(arrival),
                              departure:Float(departure),ramp:Float(ramp)))
            delay = departure+ramp-line/speed
            // Keep at least one whole vehicle plus a following gap, even
            // across the longest red. Skip a launch cycle if necessary.
            if departure-arrival+2*ramp+(vehicle.length+7)/speed > period {
                period = 2*TrafficApproach.cycle
            }
        }
        let duration = delay+length/speed+ramp
        stops.append(Stop(distance:Float(length),arrival:Float(duration),
                          departure:Float(duration),ramp:Float(ramp)))
        let firstHeight = heights.count
        let n = max(1,Int(ceil(Float(length)/14)))
        for i in 0...n {
            heights.append(Float(ground(start+axis*(length*Double(i)/Double(n)))))
        }
        lanes.append(Lane(start:SIMD2<Float>(start),axis:SIMD2<Float>(axis),length:Float(length),
                          speed:Float(speed),phase:Float(phase),period:Float(period),duration:Float(duration),
                          seed:seed,firstHeight:Int32(firstHeight),firstStop:Int32(first),
                          endStop:Int32(stops.count),vehicle:vehicle))
    }

    private func travel(_ lane:Lane, time:Float) -> (distance:Float, braking:Bool) {
        let speed = lane.speed
        var release:Float = 0, from:Float = 0
        for i in Int(lane.firstStop)..<Int(lane.endStop) {
            let stop = stops[i], ramp = stop.ramp
            let elapsed = time-release
            if elapsed < 2*ramp { return (from+speed*elapsed*elapsed/(4*ramp),false) }
            let remaining = stop.arrival-time
            if remaining > 2*ramp { return (from+speed*(elapsed-ramp),false) }
            if remaining > 0 { return (stop.distance-speed*remaining*remaining/(4*ramp),true) }
            if time <= stop.departure { return (stop.distance,true) }
            release = stop.departure
            from = stop.distance
        }
        return (lane.length,true)
    }

    func sample(seconds:Double, eye:SIMD3<Float>, range:Double, density:Double = 1,
                _ emit:(TrafficPose)->Void) {
        guard seconds.isFinite, range > 0, density > 0 else { return }
        let camera = SIMD2(eye.x,eye.z), reach = Float(range*range)
        let cycle = 2*TrafficApproach.cycle
        let wrapped = seconds.truncatingRemainder(dividingBy:cycle)
        let generation = Int(floor(seconds/cycle).truncatingRemainder(dividingBy:65536))
        let clock = wrapped < 0 ? wrapped+cycle : wrapped
        for lane in lanes where Double(lane.seed)/4294967296 < density {
            let nearest = min(lane.length,max(0,simd_dot(camera-lane.start,lane.axis)))
            guard simd_distance_squared(camera,lane.start+lane.axis*nearest) < reach else { continue }
            let relative = Float(clock)-lane.phase
            let launch = floor(relative/lane.period)
            var identity = generation*Int(Float(cycle)/lane.period)+Int(launch)
            var time = relative-launch*lane.period
            while time < lane.duration {
                let pose = travel(lane,time:time)
                let paint = lane.seed &+ UInt32(truncatingIfNeeded:identity) &* 0x9e3779b9
                time += lane.period
                identity -= 1
                let point = lane.start+lane.axis*pose.distance
                let horizontal = simd_distance_squared(point,camera)
                guard horizontal < reach else { continue }
                let n = max(1,Int(ceil(lane.length/14)))
                let x = pose.distance*Float(n)/lane.length
                let i = min(n-1,max(0,Int(x))), index = Int(lane.firstHeight)+i
                let delta = heights[index+1]-heights[index]
                let h = heights[index]+delta*(x-Float(i))
                guard horizontal+(h-eye.y)*(h-eye.y) < reach else { continue }
                let rise = Double(delta*Float(n)/lane.length)*lane.vehicle.length
                emit(TrafficPose(vehicle:lane.vehicle,seed:paint,point:Point(point),
                                 level:Double(h),yaw:-atan2(Double(lane.axis.x),Double(lane.axis.y)),
                                 rise:rise,braking:pose.braking))
            }
        }
    }
}
