import Foundation
import simd

/// A pair of radial services shares a central transfer. Each outer end
/// has a station and a short overrun. The owning core square contains the
/// entire alignment, so no train can disappear at a streaming boundary.
struct MetroRail {
    struct Node {
        let p: Point
        let ground: Double
        var y: Double
    }
    struct Line {
        let nodes: [Node]
        let spacing: Int
        let interchange: Int
        let color: Int
        var stops: [Int] { Array(stride(from:0,to:nodes.count,by:spacing)) }
        var length: Double { Double(nodes.count-1)*MetroRail.step }
        func axis(_ i:Int) -> Point {
            simd_normalize(nodes[min(i+1,nodes.count-1)].p-nodes[max(0,i-1)].p)
        }
    }
    struct Depot {
        static let start = 3*MetroRail.step
        static let length = 100.0
        let line, stop: Int
        let center, axis: Point
        let seed: UInt32
    }
    static let step = 30.0
    private(set) var lines = [Line]()
    private(set) var depots = [Depot]()
    private var corridor = Clearing()
    private var platforms = Clearing()
    func near(_ p:Point) -> Bool { !lines.isEmpty && corridor.contains(p) }
    func station(_ p:Point) -> Bool { !lines.isEmpty && platforms.contains(p) }

    init(_ tile:CruiseColumn, _ terrain:Landscape, blocked:(Point)->Bool) {
        // An inlet, airport or a steep terrace can split a city centre.
        // Keep the strongest viable network, moving inland before giving up.
        self.init(tile,terrain,attempt:0,blocked:blocked)
        guard tile.metro.urbanWeight==1, EstuaryCruise.index(tile.metro.center)==tile.index else { return }
        // A through corridor can split a peninsula lengthwise. Search
        // farther along the shore before dropping a whole commuter line.
        for attempt in 1...16 {
            if lines.count==2 { break }
            let other = MetroRail(tile,terrain,attempt:attempt,blocked:blocked)
            if other.lines.count>lines.count { self = other }
        }
    }

    private init(_ tile:CruiseColumn, _ terrain:Landscape, attempt:Int, blocked:(Point)->Bool) {
        let metro = tile.metro, focus = metro.center-tile.origin
        guard metro.urbanWeight==1, EstuaryCruise.index(metro.center)==tile.index else { return }
        let hubs = metro.hubs.map { $0.location-tile.origin }
        var rng = CitySurvey.Random(state:planKey(metro.center,terrain.seed ^ 0x87dd2c7d))
        let spread = [43,51,40,41,33,34,41,43,32][metro.profile]
        let maxLegs = [4,4,3,3,6,5,4,4,6][metro.profile]
        func dry(_ p:Point) -> Bool {
            if max(abs(p.x),abs(p.y))>CruiseColumn.width/2-210 || blocked(p) { return false }
            if let field = tile.airport {
                let q = simd_abs(field.local(p))
                if q.x<5900 && q.y<1410 || field.reserves(p,margin:130) { return false }
            }
            return terrain.ground(p)>1.5 && !terrain.isWet(p)
        }
        // Locate the interchange at a buildable job centre. Reject sites
        // with steep approaches or an occupied station throat.
        var best = -Double.infinity, core:Point?
        let angle = 2.39996323*Double(attempt)
        let search = focus+Point(cos(angle),sin(angle))*(860*sqrt(Double(attempt)))
        for i in 0..<96 {
            let a = 2.39996323*Double(i)
            let p = search+Point(cos(a),sin(a))*(105*sqrt(Double(i)))
            guard dry(p) else { continue }
            let h = terrain.ground(p)
            var grade = 0.0, ok = true
            for j in 0..<12 {
                let f = Double(j)*Double.pi/6
                let q = p+Point(cos(f),sin(f))*126
                if !dry(q) { ok = false; break }
                grade = max(grade,abs(terrain.ground(q)-h)/126)
            }
            if !ok || grade>0.037 { continue }
            let field = metro.sample(p+tile.origin,elevation:h,slope:grade)
            let score = field.jobs+field.density*0.7-7*grade-0.00048*simd_distance(p,search)
            if score>best { best = score; core = p }
        }
        guard let hub = core else { return }
        let y = terrain.ground(hub)
        let root = Node(p:hub,ground:y,y:y+10)
        let spine = metro.spine(at:hub+tile.origin)
        let bearing = spine.influence>0.46 ? spine.bearing:metro.angle
        // Bid for each successive station. The approaches stay tangent for
        // platforms. Between them use a gradual bend toward the next centre.
        func arm(_ angle:Double, _ legs:Int) -> ([Node],Double) {
            var path = [root], direction = angle, utility = 0.0
            for i in 0..<legs {
                var choice = [Node](), heading = direction, high = -Double.infinity
                options: for bend in [0.0,-0.17,0.17,-0.37,0.37] {
                    let newAngle = direction+bend
                    if abs(newAngle-angle)>0.59 { continue }
                    var points = [Node](), p = path.last!.p, previous = terrain.ground(p)
                    var penalty = 0.0
                    for j in 1...spread {
                        let theta = direction+bend*fade(4,Double(spread-4),Double(j))
                        let u = Point(cos(theta),sin(theta)), v = Point(-u.y,u.x)
                        p += u*Self.step
                        let width = j>=spread-3 ? 20.0:6.8
                        guard dry(p), dry(p+v*width), dry(p-v*width) else { continue options }
                        let h = terrain.ground(p)
                        let grade = abs(h-previous)/Self.step
                        if grade>0.082 { continue options }
                        let top = max(h,terrain.ground(p+v*width),terrain.ground(p-v*width))
                        points.append(Node(p:p,ground:h,y:top+10))
                        penalty += grade/Double(spread)
                        previous = h
                    }
                    for j in 1...3 {
                        let q = p+Point(cos(newAngle),sin(newAngle))*Double(j)*Self.step
                        if !dry(q) { continue options }
                    }
                    let demand = metro.sample(p+tile.origin,elevation:previous,slope:penalty)
                    guard demand.density>0.17 && abs(previous-path.last!.ground)<Double(spread)*0.68 else { continue }
                    let anchor = hubs.dropFirst().map { simd_distance_squared(p,$0) }.min() ?? 1e15
                    let score = demand.density+0.57*demand.jobs+0.31*demand.corridor+0.33/(1+anchor/4e6)
                        - 7*penalty-0.32*abs(bend)-0.16*abs(newAngle-angle)
                    if score>high { high = score; choice = points; heading = newAngle }
                }
                if choice.isEmpty { break }
                path += choice
                direction = heading
                utility += (high+0.55)/(1+0.11*Double(i))
            }
            return (path,utility)
        }
        // Fit a lower envelope of permitted deck elevations in both directions.
        // Platforms take zero grade. Approaches share a stricter 2.85% budget.
        func fit(_ draft:[Node], _ transfer:Int, _ clearance:Double) -> [Node]? {
            var path = draft
            let end = path.count-1
            for i in 1..<path.count {
                let a = path[i-1].p, b = path[i].p
                let u = simd_normalize(b-a), v = Point(-u.y,u.x)
                for j in 0...5 {
                    let p = a+(b-a)*(Double(j)/5)
                    for k in [-6.0,0,6] {
                        let q = p+v*k
                        if !dry(q) { return nil }
                        let h = terrain.ground(q)+9.5
                        path[i-1].y = max(path[i-1].y,h)
                        path[i].y = max(path[i].y,h)
                    }
                }
            }
            path[transfer].y = max(path[transfer].y,clearance)
            for i in 1...end {
                let t = i%spread
                let rise = t<=3 || t>spread-3 ? 0:0.0285*Self.step
                path[i].y = max(path[i].y,path[i-1].y-rise)
            }
            for i in (1...end).reversed() {
                let t = i%spread
                let rise = t<=3 || t>spread-3 ? 0:0.0285*Self.step
                path[i-1].y = max(path[i-1].y,path[i].y-rise)
            }
            if path.contains(where: { $0.y-$0.ground>33 }) { return nil }
            return path
        }
        let base = bearing+(rng.draw()-0.5)*0.17+0.39*Double(attempt)
        var first = base
        for index in 0..<2 {
            let angle = index==0 ? base:first + Double.pi/2
            var line:Line?, score = -Double.infinity
            let clearance = lines.first.map { $0.nodes[$0.interchange].y+12.5 } ?? root.y
            for shift in [0.0,0.22,-0.22,0.43,-0.43] {
                let theta = angle+shift
                let north = arm(theta,maxLegs), south = arm(theta+Double.pi,maxLegs)
                guard north.0.count>1 && south.0.count>1 else { continue }
                let rating = north.1+south.1-2*abs(shift)
                guard rating>score else { continue }
                let mid = south.0.count-1
                let draft = Array(south.0.dropFirst().reversed())+north.0
                guard let path = fit(draft,mid,clearance) else { continue }
                if index==1 {
                    // The two approaches must diverge after the transfer.
                    var crosses = false
                    for i in path.indices where abs(i-mid)>5 && near(path[i].p) { crosses = true; break }
                    if crosses { continue }
                }
                line = Line(nodes:path,spacing:spread,interchange:mid,color:index==0 ? 0x0c8383:0xd45831)
                score = rating
                if index==0 { first = theta }
            }
            guard let route = line else { continue }
            lines.append(route)
            for (i,s) in route.nodes.enumerated() {
                let atStop = i%spread<=3 || i%spread>=spread-3
                corridor.reserve(s.p,atStop ? 23:16)
                if atStop { platforms.reserve(s.p,29) }
                if i>0 { corridor.reserve((s.p+route.nodes[i-1].p)/2,atStop ? 20:11) }
            }
        }
        // Extend one pair of terminal tails per line after both passenger
        // alignments are fixed. The shop must sit level with the platform.
        for (index,line) in lines.enumerated() {
            endpoints: for i in [line.nodes.count-1,0] {
                let node = line.nodes[i], u = i==0 ? -line.axis(i):line.axis(i)
                let v = Point(-u.y,u.x)
                let end = Depot.start+Depot.length
                for run in stride(from:Depot.start,through:end,by:5) {
                    for side in [-7.0,0,7] {
                        let p = node.p+u*run+v*side
                        guard dry(p), !near(p), (8...33).contains(node.y-terrain.ground(p)) else {
                            continue endpoints
                        }
                    }
                }
                let p = node.p+u*(Depot.start+Depot.length/2)
                depots.append(Depot(line:index,stop:i,center:p,axis:u,seed:planKey(p,terrain.seed)))
                for run in stride(from:Depot.start,through:end,by:10) {
                    let q = node.p+u*run
                    corridor.reserve(q,16)
                    platforms.reserve(q,16)
                }
                break
            }
        }
    }
}

extension MetroRail {
    /// Separate the two directions. Cars use one arc-length clock per
    /// service, with time at the platforms and a reversal at each terminus.
    private func trains(_ line:Line, bytes:inout Data, directory d:inout Directory) {
        let legs = line.stops.count-1, seconds = Double(line.spacing)*Self.step/16+12
        let frames = 2*legs*160
        for sign in [-1.0,1.0] {
            for car in -2...2 {
                var data = [SIMD4<Float>]()
                data.reserveCapacity(frames)
                for f in 0..<frames {
                    let time = Double(f)/160+(sign>0 ? Double(legs):0)
                    let leg = Int(time)%(2*legs)
                    let progress = fade(0.06,0.94,time-floor(time))
                    let position = leg<legs ? Double(leg)+progress:Double(2*legs-leg)-progress
                    let x = position*Double(line.spacing)+Double(car)*20.25/Self.step
                    let i = max(0,min(line.nodes.count-2,Int(floor(x))))
                    let a = line.nodes[i], b = line.nodes[i+1], t = x-Double(i)
                    let u = simd_normalize(b.p-a.p)
                    let p = a.p+(b.p-a.p)*t+Point(u.y,-u.x)*sign*2.38
                    let y = blend(a.y,b.y,t)+0.21
                    data.append(.init(Float(p.x),Float(y),Float(p.y),Float(-atan2(u.x,u.y))))
                }
                d.tracks.append(.init(mesh:"railcar",tint:line.color,offset:bytes.store(data),count:data.count,
                                      w:3.08,h:3.67,d:19.6,period:Float(2*Double(legs)*seconds)))
            }
        }
    }

    func emit(_ roads:Clearing, ground:(Point)->Double, kit:inout CivicBatch,
              bytes:inout Data, directory d:inout Directory) {
        if lines.count==2 {
            // An enclosed mezzanine and four lift cores connect the two
            // platform levels. Leave both track envelopes open underneath.
            let bottom = lines[0], upper = lines[1]
            let a = bottom.nodes[bottom.interchange], b = upper.nodes[upper.interchange]
            let u = bottom.axis(bottom.interchange), v = upper.axis(upper.interchange)
            let yaw = atan2(u.y,u.x)
            kit.add("block",a.p,a.y+6.4,yaw,42,0.9,39,0xe5dcc5)
            kit.add("block",a.p,a.y+7.3,yaw,40,2.93,37,0x74a8ae,40)
            for k in [-1.0,1.0] {
                for j in [-1.0,1.0] {
                    let p = a.p+u*(k*10)+v*(j*10)
                    // Keep the lift shaft clear even at oblique crossings.
                    let c = simd_dot(u,v)
                    let q = a.p+(p-a.p)*(1/sqrt(1-c*c))
                    kit.add("block",q,a.y+1,yaw,3.6,b.y-a.y+3.9,3.6,0x779295,19)
                }
            }
        }
        for (index,line) in lines.enumerated() {
            let nodes = line.nodes
            let deck = 0x8b8b83
            let edge = 0xcac9bb
            let end = nodes.count-1
            let depot = depots.first { $0.line==index }
            func support(_ foot:Point,_ u:Point,_ level:Double,_ width:Double) {
                guard let q = [0.0,5,-5,10,-10].map({ foot+u*$0 }).first(where:{ !roads.contains($0) }) else { return }
                let h = ground(q), yaw = -atan2(u.x,u.y)
                kit.add("block",q,h-0.3,yaw,2.45,level-h-1.55,2.1,0xa4a399)
                kit.add("block",q,level-2.68,yaw,width,1.15,2.4,edge)
            }
            for i in -3..<(end+3) {
                let j = min(end-1,max(0,i))
                let a = nodes[j], b = nodes[j+1]
                let u = simd_normalize(b.p-a.p), normal = Point(u.y,-u.x)
                let yaw = -atan2(u.x,u.y), rise = b.y-a.y
                let p = (a.p+b.p)/2+u*(Double(i-j)*Self.step)
                kit.add("block",p,a.y-1.65,yaw,10.65,1.65,Self.step+0.26,deck,rise:rise)
                for sign in [-1.0,1.0] {
                    let track = p+normal*(sign*2.38)
                    kit.add("surface",track,a.y+0.16,yaw,4.55,1,Self.step+0.15,0x696664,7,rise:rise)
                    kit.add("block",p+normal*(sign*5.18),a.y-0.09,yaw,0.27,0.89,Self.step+0.36,edge,rise:rise)
                }
                // Keep pier foundations out of streets and the lower service.
                if index>0 && abs(i-line.interchange)<=1 { continue }
                let foot = p-u*Self.step/2
                // A planted strip and paved pedestrian access occupy the
                // right of way. Break at at-grade cross streets.
                for z in [-10.0,0,10] {
                    let c = p+u*z
                    guard !roads.contains(c) else { continue }
                    let rise = ground(c+u*5)-ground(c-u*5)
                    let h = ground(c)
                    let stop = abs(i-Int((Double(i)/Double(line.spacing)).rounded())*line.spacing)<=2
                    let w = stop ? 34.0:16.0
                    let bank = ground(c+normal*w/2)-ground(c-normal*w/2)
                    kit.add("surface",c,h+0.135-rise/2,yaw,w,1,10.08,stop ? 0xa79d8b:0x69844a,51,
                            rise:rise,bank:bank)
                    for side in [-1.0,1.0] {
                        let q = c+normal*side*(stop ? 14.8:7.2)
                        if roads.contains(q) || (stop && abs(i)%2==0) { continue }
                        if abs(i-line.interchange)<=2 && lines.count>1 { continue }
                        if z==0 {
                            kit.add("crown",q,ground(q)-0.32,yaw,6.4,8.4,6.4,side<0 ? 0x48703d:0x648544,9)
                        } else if stop {
                            kit.add("bench",q,ground(q)+0.16,yaw+1.57,2.6,1.3,0.9,0x555453,0,1)
                        }
                    }
                }
                if i != -3 || depot?.stop != 0 { support(foot,u,a.y,9.6) }
            }
            for i in line.stops {
                let node = nodes[i], u = line.axis(i), v = Point(-u.y,u.x)
                let yaw = atan2(u.y,u.x)
                let hub = i==line.interchange
                let len = hub ? 146.0:122.0
                let terminus = i==0 || i==end
                // At a terminus the two roofs meet over the reversing
                // trains. At a transfer keep the mezzanine clear above.
                let cover = terminus ? 11.35:7.1
                let roof = SiteModel.platformRoof(length:len-18,depth:cover,
                                                  color:line.color,terminus:terminus)
                for sign in [-1.0,1.0] {
                    let q = node.p+v*(sign*7.95)
                    kit.add("block",q,node.y-1.43,yaw,len,2.49,6.95,edge)
                    kit.add("surface",q-v*(sign*2.96),node.y+1.08,yaw,len,1,0.55,0xf4c450)
                    roof.emit(to:&kit,center:node.p+v*(sign*(11.35-cover/2)),
                              yaw:sign<0 ? yaw:yaw + .pi,datum:node.y+1.06)
                    // Ticket and lift towers. Put entrances on a clear side
                    // of the track where a pedestrian can approach from below.
                    for x in [sign*38,-sign*38,sign*51,-sign*51,sign*25] {
                        let access = q+u*x+v*sign*5.8
                        if roads.contains(access) || (index>0 && abs(x)<27) { continue }
                        let groundY = ground(access)
                        kit.add("surface",access,groundY+0.17,yaw,15.8,1,13.4,0xc4bbaa,45)
                        kit.add("block",access,groundY-0.38,yaw,9,node.y-groundY+5.9,6.2,0x8bafb0,40)
                        kit.add("block",access,node.y+5.48,yaw,10,0.82,7.6,line.color)
                        kit.add("block",access+v*sign*3.8,groundY+3.2,yaw,9,0.38,3.7,edge)
                        break
                    }
                    if terminus && depot?.stop != i {
                        let stop = node.p+u*(i==0 ? -82.0:82.0)+v*sign*2.38
                        kit.add("block",stop,node.y+0.15,yaw,1.4,1.45,3.1,0xc03e2b)
                    }
                }
            }
            if let depot {
                let level = nodes[depot.stop].y, u = depot.axis
                let yaw = -atan2(u.x,u.y)
                let shop = SiteModel.railDepot(length:Depot.length,seed:depot.seed,subway:true,
                                               color:line.color,tracks:true)
                kit.add("block",depot.center,level-1.65,yaw,shop.width,1.65,shop.depth,deck)
                for offset in [-50.0,-20,10,40] {
                    support(depot.center+u*offset,u,level,shop.width-0.8)
                }
                shop.emit(to:&kit,center:depot.center,yaw:yaw,datum:level)
            }
            trains(line,bytes:&bytes,directory:&d)
        }
    }
}
