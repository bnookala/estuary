import Foundation
import simd

/// Timetables for the trial's curved roads. Every link refers to the same
/// graded centreline as the visible deck. Turn services share lane samples
/// with through traffic up to the exit and again after the merge.
struct TrialTraffic {
    struct Node {
        let p: Point
        let h, time: Double
    }
    struct Path {
        let nodes: [Node]
        let demand: Double
        var duration: Double { nodes.last!.time }

        init(_ points:[Point], _ levels:[Double], cruise:Double, demand:Double,
             start:Double, end:Double) {
            var stops = [(Point,Double)]()
            for (p,y) in zip(points,levels) {
                if let last=stops.last, simd_distance_squared(last.0,p)<0.001 {continue}
                stops.append((p,y))
            }
            let n=stops.count
            var speed=[Double](repeating:cruise,count:n), distance=[Double](repeating:0,count:n)
            for i in 1..<n {
                let step=stops[i].0-stops[i-1].0
                distance[i]=simd_length(step)
                if i+1<n {
                    let ahead=stops[i+1].0-stops[i].0
                    let twiceArea=abs(step.x*ahead.y-step.y*ahead.x)
                    if twiceArea>0.001 {
                        let radius=distance[i]*simd_length(ahead)*simd_length(step+ahead)/(2*twiceArea)
                        speed[i]=min(cruise,max(6,sqrt(radius*2.1)))
                    }
                }
            }
            // Bound acceleration and braking independently on each bend.
            speed[0]=min(speed[0],start)
            speed[n-1]=min(speed[n-1],end)
            for i in 1..<n { speed[i]=min(speed[i],sqrt(speed[i-1]*speed[i-1]+3.2*distance[i])) }
            for i in (1..<n).reversed() { speed[i-1]=min(speed[i-1],sqrt(speed[i]*speed[i]+4.6*distance[i])) }
            var result=[Node](), time=0.0
            for i in stops.indices {
                if i>0 { time += 2*distance[i]/(speed[i]+speed[i-1]) }
                result.append(Node(p:stops[i].0,h:stops[i].1,time:time))
            }
            nodes=result
            self.demand=demand
        }

        func index(_ time:Double)->Int {
            var lo=0, hi=nodes.count-1
            while hi-lo>1 {
                let mid=(hi+lo)/2
                if nodes[mid].time>time {hi=mid} else {lo=mid}
            }
            return lo
        }
    }
    struct Leg {
        let path:Int
        let from, to, scale:Double
        var duration:Double {(to-from)*scale}
    }
    struct Service {
        let legs:[Leg]
        let phase, interval, fill:Double
        let key:UInt32
        let heavy:Bool
        var duration:Double {legs.reduce(0){$0+$1.duration}}
    }
    private struct Join {
        let lane, node:Int
    }
    private struct Turn {
        let line:TrialLine
        let start, end:Join?
    }
    private(set) var paths=[Path]()
    private(set) var services=[Service]()
    private(set) var turns=0, transfers=0
    private(set) var misses=0

    init(_ lines:[TrialLine], market:(Point)->Double) {
        // All directions use left-hand traffic like the street generator.
        // Only outer lanes participate in the ramp timetable.
        var outer=[Int](), phase=[Double]()
        var laneBins=[RegionIndex:[Join]]()
        func cell(_ p:Point)->RegionIndex { RegionIndex(Int(floor(p.x/12)),Int(floor(p.y/12))) }
        func load(_ line:TrialLine)->Double {
            var total=0.0, count=0
            for i in stride(from:0,to:line.points.count,by:max(1,line.points.count/24)) {
                total+=market(line.points[i]); count+=1
            }
            return min(1,max(0,total/Double(count)))
        }
        let gap=3.8
        for line in lines where line.kind != "ramp" && line.points.count>=2 {
            let demand=load(line), main=line.kind=="main"
            for forward in [true,false] {
                var points=line.points, heights=line.heights
                if !forward { points.reverse(); heights.reverse() }
                for k in 0..<line.lanes {
                    let edge=k==line.lanes-1
                    let offset=(main ? 1.7:0)+(Double(k)+0.5)*3.6
                    var lane=[Point]()
                    for i in points.indices {
                        let u=points[min(points.count-1,i+1)]-points[max(0,i-1)]
                        lane.append(points[i]+Point(u.y,-u.x)*(offset/max(0.001,simd_length(u))))
                    }
                    let cruise=main ? 30-10*demand-1.4*Double(k):13.0
                    let path=Path(lane,heights,cruise:cruise,demand:demand,start:12,end:11)
                    guard path.duration>2 else {continue}
                    let id=paths.count, key=planKey(lane.first!,line.seed)
                    let interval=edge ? gap:3.75-demand*1.55
                    let departure=Double(key%10000)*interval/10000
                    paths.append(path)
                    phase.append(departure)
                    let leg=Leg(path:id,from:0,to:path.duration,scale:1)
                    services.append(Service(legs:[leg],phase:departure,interval:interval,
                        fill:0.57+0.43*demand,key:key,heavy:edge))
                    if edge {
                        outer.append(id)
                        for (i,node) in path.nodes.enumerated() {
                            laneBins[cell(node.p),default:[]].append(Join(lane:id,node:i))
                        }
                    }
                }
            }
        }
        func join(_ p:Point,_ y:Double,_ u:Point)->Join? {
            var match:Join?, best=1.75*1.75
            let key=cell(p)
            for x in -1...1 { for z in -1...1 {
                for j in laneBins[key &+ RegionIndex(x,z)] ?? [] {
                    let ns=paths[j.lane].nodes, n=ns[j.node]
                    let d=simd_distance_squared(n.p,p)
                    guard d<best,abs(n.h-y)<0.5 else {continue}
                    let dir=ns[min(ns.count-1,j.node+1)].p-ns[max(0,j.node-1)].p
                    if simd_dot(dir,u)>0.90*simd_length(dir) { match=j; best=d }
                }
            }}
            return match
        }
        var bookings=[Int:Int](), links=[Turn]()
        for line in lines where line.kind=="ramp" && line.points.count>=2 {
            let n=line.points.count-1
            let a=join(line.points[0],line.heights[0],line.direction(0))
            let b=join(line.points[n],line.heights[n],line.direction(n))
            guard a != nil || b != nil else {misses+=1;continue}
            for j in [a,b].compactMap({$0}) {bookings[j.lane,default:0]+=1}
            links.append(Turn(line:line,start:a,end:b))
        }
        // A main lane owns the regular slots. Allocate the midpoints of
        // those gaps to turning services, one use per lane per cycle. Solve
        // two-ended movements first while both sets of gaps are available.
        let slots=max(4,(bookings.values.max() ?? 0)+1)
        let cycle=Double(slots)*gap
        var free=Dictionary(uniqueKeysWithValues:outer.map { ($0,Array(0..<slots)) })
        func node(_ j:Join)->Node { paths[j.lane].nodes[j.node] }
        func clock(_ j:Join,_ slot:Int)->Double { phase[j.lane]+node(j).time+(Double(slot)+0.5)*gap }
        func reserve(_ j:Join,_ slot:Int) { free[j.lane]!.removeAll{$0==slot} }
        for transfer in [true,false] {
            for link in links where (link.start != nil && link.end != nil)==transfer {
                let line=link.line, n=line.points.count-1
                var points=line.points, levels=line.heights
                if let a=link.start { points[0]=node(a).p; levels[0]=node(a).h }
                if let b=link.end { points[n]=node(b).p; levels[n]=node(b).h }
                let demand=load(line)
                let path=Path(points,levels,cruise:transfer ? 21:19,demand:demand,
                              start:link.start==nil ? 8:21,end:link.end==nil ? 5:21)
                // Leave a vehicle length at an unscheduled surface street.
                let start=link.start==nil ? 1.3:0
                let end=path.duration-(link.end==nil ? 1.6:0)
                let duration=end-start
                guard duration>1 else {misses+=1;continue}
                let key=planKey(points[n/2],line.seed)
                var scale=1.0, departure=0.0, legs=[Leg]()
                if let a=link.start, let b=link.end {
                    var best=Double.infinity, first=0, second=0
                    for i in free[a.lane]! { for j in free[b.lane]! {
                        if a.lane==b.lane && i==j {continue}
                        let diff=clock(b,j)-clock(a,i)-duration
                        let adjust=diff-cycle*(diff/cycle).rounded()
                        if abs(adjust)<best {best=abs(adjust);first=i;second=j;scale=1+adjust/duration}
                    }}
                    guard best.isFinite && (0.85...1.15).contains(scale) else {misses+=1;continue}
                    reserve(a,first);reserve(b,second)
                    departure=clock(a,first)-node(a).time
                    transfers+=1
                } else if let j=link.start ?? link.end,let options=free[j.lane], !options.isEmpty {
                    let slot=options[Int(key)%options.count]
                    reserve(j,slot)
                    departure=clock(j,slot)-(link.start==nil ? duration:node(j).time)
                } else {misses+=1;continue}
                if let a=link.start { legs.append(Leg(path:a.lane,from:0,to:node(a).time,scale:1)) }
                legs.append(Leg(path:paths.count,from:start,to:end,scale:scale))
                paths.append(path)
                if let b=link.end {
                    legs.append(Leg(path:b.lane,from:node(b).time,to:paths[b.lane].duration,scale:1))
                }
                services.append(Service(legs:legs,phase:departure,interval:cycle,
                    fill:0.60+0.40*demand,key:key,heavy:transfer))
                turns+=1
            }
        }
    }

    /// No mutable clock or visibility-dependent choices. Jumping back to
    /// the same instant reproduces the same identities on all approaches.
    func sample(seconds:Double, eye:SIMD3<Float>, range:Double, density:Double,
                _ emit:(TrafficPose)->Void) {
        guard seconds.isFinite, range>0, density>0 else {return}
        let camera=Point(Double(eye.x),Double(eye.z)), r2=range*range
        for route in services {
            let period=route.interval
            let relative=seconds-route.phase
            let launch=floor(relative/period)
            var t=relative-launch*period
            var serial=UInt32(truncatingIfNeeded:Int(launch.truncatingRemainder(dividingBy:4294967296)))
            let limit=route.duration
            while t<limit {
                defer {t+=period;serial &-= 1}
                var seed=route.key &+ serial &* 0x9e3779b9
                seed=(seed ^ (seed>>16)) &* 0x7feb352d
                seed=(seed ^ (seed>>15)) &* 0x846ca68b
                seed ^= seed>>16
                guard Double(seed)/4294967296 < route.fill*density else {continue}
                var local=t
                for leg in route.legs {
                    if local>=leg.duration {local-=leg.duration;continue}
                    let path=paths[leg.path], time=leg.from+local/leg.scale
                    let i=path.index(time), a=path.nodes[i], b=path.nodes[i+1]
                    let f=(time-a.time)/(b.time-a.time)
                    let p=a.p+(b.p-a.p)*f
                    if simd_distance_squared(p,camera)>=r2 {break}
                    let y=blend(a.h,b.h,f), dy=y-Double(eye.y)
                    if simd_distance_squared(p,camera)+dy*dy>=r2 {break}
                    let model=TrafficVehicle.pick(seed:seed,heavy:route.heavy)
                    let delta=b.p-a.p
                    let rise=model.length*(b.h-a.h)/simd_length(delta)
                    let brake=i+2<path.nodes.count && (path.nodes[i+2].time-b.time)>0 &&
                        simd_distance(path.nodes[i+2].p,b.p)/(path.nodes[i+2].time-b.time)+0.28 < simd_length(delta)/(b.time-a.time)
                    emit(TrafficPose(vehicle:model,seed:seed,point:p,level:y,yaw:-atan2(delta.x,delta.y),
                                     rise:rise,braking:brake))
                    break
                }
            }
        }
    }
}
