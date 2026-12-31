import Foundation
import simd
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

/// A working shoreline in the trial build. Local x runs along the quay,
/// local z inland. The camera target and truck gate are in tile metres.
struct TrialPort {
    let gate, center: Point
    let yaw, level: Double
    private let axis, inland: Point
    private let span, depth, gateX, gateLevel: Double
    private let seed: UInt32
    let freightPath: [RouteSample]
    private let approach: Clearing

    // The physical port and the wider land-use reservation serve different
    // purposes. Size the latter from frontage and the length of the handling
    // yard. It also protects the first blocks beyond the gate and truck link.
    private var belt: Double { 127 + span*0.16 + depth*0.24 }
    private func distanceToYard(_ p: Point) -> Double {
        let q = p-center
        return hypot(max(0,abs(simd_dot(q,axis))-span/2),max(0,abs(simd_dot(q,inland))-depth/2))
    }
    func excludesHousing(_ p: Point) -> Bool {
        if approach.contains(p) { return true }
        let q = p-center, reach = max(span,depth)/2 + belt
        if max(abs(q.x),abs(q.y))>reach*1.45 { return false }
        return distanceToYard(p)<belt || simd_distance_squared(p,gate)<belt*belt*0.82
    }


    func reserves(_ p: Point) -> Bool {
        let offset = p-center
        let x = simd_dot(offset,axis), z = simd_dot(offset,inland)-depth/2
        if abs(x)<span/2+14 && z > -depth-48 && z<11 { return true }
        return abs(x-gateX)<15 && z>0 && z<52
    }

    init?(_ tile: CruiseColumn, _ map: Landscape, roads: [RoadEdge], directory d: Directory) {
        guard tile.procedural, tile.metro.urbanWeight>=0.4 else { return nil }
        let core = tile.metro.center-tile.origin
        let sea = Alignment.sea
        var blocked = Clearing()
        var markets = [core] + tile.townCenters
        for e in roads {
            let n = max(1,Int(ceil(simd_distance(e.a,e.b)/22)))
            for j in 0...n {
                blocked.reserve(e.a+(e.b-e.a)*(Double(j)/Double(n)),e.form.width/2+16)
            }
            if e.form.tier != .local { markets.append(e.a) }
        }
        func available(_ q: Point) -> Bool {
            !blocked.contains(q) && d.regionalRail?.near(q) != true &&
            d.metroRail?.near(q) != true && tile.airport?.reserves(q,margin:110) != true
        }

        struct Offer {
            let price: Double
            let edge, u, v: Point
            let width, depth, level, x, truckLevel: Double
        }
        var bids = [Offer]()
        let distributors = roads.filter { $0.form.tier == .arterial || $0.form == .avenue || $0.form == .distributor }
        guard !distributors.isEmpty else { return nil }
        // Survey coast normals in every direction. Starting inland makes a
        // successful road landing part of the bid, even on a shallow bank.
        for i in -123...123 {
            for j in -123...123 {
                let p = Point(Double(i*128),Double(j*128))
                let h = map.ground(p)-sea
                if h<0.7 || h>14 || map.isWet(p) || !available(p) { continue }
                let gradient = Point(map.ground(p+Point(128,0))-map.ground(p-Point(128,0)),
                                     map.ground(p+Point(0,128))-map.ground(p-Point(0,128)))
                if simd_length(gradient)<2 { continue }
                let direction = atan2(gradient.y,gradient.x)
                for turn in [0.0,-0.21,0.21] {
                    let v = Point(cos(direction+turn),sin(direction+turn))
                    let u = Point(v.y,-v.x)
                    guard let back = stride(from:136.0,through:292,by:12).first(where:{
                        map.ground(p-v*$0)<sea-3.6
                    }) else { continue }
                    let edge = p-v*back
                    guard map.oceanShore(edge-v*30), map.oceanShore(edge-v*156) else { continue }
                    let demand = tile.metro.sample(p+tile.origin,elevation:max(0,h)).jobs
                    let limit = 162+floor(7*tile.metro.urbanWeight+6*demand)*14
                    // Extend each end only as far as the water, existing uses
                    // and the usable inland shoulder allow.
                    var high = sea+4.0
                    func slice(_ x: Double) -> Bool {
                        let front = edge+u*x
                        for z in [0.0,8,20,29,62,106,154] {
                            let q = front-v*z
                            if map.ground(q)>sea-2.8 || !available(q) { return false }
                        }
                        let rear = front+v*back
                        guard !map.isWet(rear), map.ground(rear)>sea+0.45 else { return false }
                        var top = high
                        for z in stride(from:back,through:0,by:-12) {
                            let q = front+v*z
                            top = max(top,map.ground(q)+0.44)
                            if top>sea+10 || !available(q) { return false }
                        }
                        high = top
                        return true
                    }
                    guard slice(0) else { continue }
                    var lo = 0.0, hi = 0.0
                    while lo-10 >= -limit && slice(lo-10) { lo -= 10 }
                    while hi+10 <= limit && slice(hi+10) { hi += 10 }
                    let width = hi-lo
                    guard width >= 170 else { continue }
                    let midpoint = (lo+hi)/2
                    let face = edge+u*midpoint
                    let half = width/2
                    for x in stride(from:-half+28,through:half-28,by:24) {
                        let q = face+u*x+v*(back+72)
                        let roof = map.ground(q)+0.17
                        if abs(roof-high)>4.6 || map.isWet(q) { continue }
                        let valid = stride(from:0.0,through:72,by:6).allSatisfy { r in
                            let sample = q-v*r
                            return available(sample) && !map.isWet(sample) &&
                                map.ground(sample) <= blend(roof,high,r/72)
                        }
                        if !valid { continue }
                        let approach = markets.reduce(Double.infinity) { min($0,simd_distance_squared(q,$1)) }
                        let cost = sqrt(approach)+simd_distance(core,q)*0.21+abs(roof-high)*64
                        let benefit = width*2.8+demand*420
                        let price = cost+max(0,back-178)*3-benefit
                        bids.append(Offer(price:price,edge:face,u:u,v:v,width:width,depth:back,
                                          level:high,x:x,truckLevel:roof))
                    }
                }
            }
        }
        // A port needs an independent, graded public connection before
        // residential streets exist. Never send it down a private lane.
        let planner = RoutePlanner(limit:CruiseColumn.width/2-28,waterLevel:map.waterLevel,ground:map.ground)
        var selected: (Offer,[RouteSample])?
        survey: for offer in bids.sorted(by:{ $0.price < $1.price }).prefix(56) {
            let pad = offer.edge+offer.v*(offer.depth/2)
            let start = offer.edge+offer.u*offer.x+offer.v*(offer.depth+72)
            // The town bake predates this survey. Keep clear of those
            // homes, which the later metropolitan pass cannot displace.
            if map.activeSites.contains(where:{ site in
                let q = simd_abs(pad-site.center)
                return q.x<site.w+550 && q.y<site.d+550
            }) { continue }
            var landings = [(run: Double, q: Point, normal: Point, level: Double)]()
            for e in distributors {
                let edge = e.b-e.a
                let f = max(0,min(1,simd_dot(start-e.a,edge)/max(1,simd_length_squared(edge))))
                let q = e.a+edge*f, run = simd_distance(q,start)
                if run<24 || run>5600 || simd_dot(q-start,offer.v)<(-0.08*run) || map.isWet(q) { continue }
                let n = simd_normalize(Point(-edge.y,edge.x))
                let level = e.levels.map{blend($0.x,$0.y,f)} ?? map.ground(q)+0.22
                if abs(level-map.ground(q))>2.2 { continue }
                landings.append((run,q,simd_dot(q-start,n)>0 ? n:-n,level))
            }
            for end in landings.sorted(by: { $0.run < $1.run }).prefix(6) {
                let steps = Int(ceil(end.run/8))
                let reach = min(125,end.run*0.32)
                let c = start+offer.v*reach, f = end.q-end.normal*reach
                var curve = [Point]()
                for j in 0...steps {
                    let t = Double(j)/Double(steps), s = 1-t
                    let q = start*(s*s*s)+c*(3*s*s*t)
                    let p = q+f*(3*s*t*t)+end.q*(t*t*t)
                    if map.isWet(p) || map.airport?.reserves(p,margin:80)==true ||
                        d.regionalRail?.near(p)==true || (simd_distance(p,end.q)>52 && blocked.contains(p)) { break }
                    curve.append(p)
                }
                guard curve.count==steps+1,
                    let route = planner.profile(curve,start:offer.truckLevel+0.10,end:end.level+0.06),
                    route.waterLength()==0,
                    route.samples.allSatisfy({ $0.level>$0.ground+0.04 && $0.level<$0.ground+4 }) else { continue }
                selected = (offer,route.samples)
                break survey
            }
        }
        guard let (b,path) = selected else { return nil }
        freightPath = path
        var protected = Clearing()
        for station in path { protected.reserve(station.point,92) }
        approach = protected
        axis = b.u
        inland = b.v
        center = b.edge+b.v*(b.depth/2)
        gate = b.edge+b.u*b.x+b.v*(b.depth+72)
        gateX = b.x
        gateLevel = b.truckLevel
        yaw = atan2(b.u.y,b.u.x)
        level = b.level
        span = b.width
        depth = b.depth
        seed = planKey(center,tile.seed)
    }

    func emit(to bytes: inout Data, directory d: inout Directory) {
        var batch = CivicBatch()
        let half = span/2
        let colors = [0xa94734,0x416074,0x35808b,0xba8b3f,0xbebba8,0x823d33,0x507461]
        func at(_ x: Double, _ z: Double) -> Point { center+axis*x+inland*(z-depth/2) }
        func box(_ x: Double, _ z: Double, _ y: Double, _ w: Double, _ h: Double,
                 _ b: Double, _ tint: Int, _ material: Int = 0) {
            batch.add("block",at(x,z),level+y,yaw,w,h,b,tint,material)
        }
        func stack(_ x: Double, _ z: Double, _ base: Double, _ minimum: Int, _ range: Int) {
            let key = planKey(at(x,z),seed)
            let count = minimum+Int(key)%range
            for layer in 0..<count {
                let paint = colors[(Int(key/7)+layer)%colors.count]
                batch.add("container",at(x,z),base+Double(layer)*2.61,yaw,12.16,2.59,2.44,paint)
            }
        }
        let foundation = level-Alignment.sea+14
        box(0,depth/2,-foundation,span,foundation,depth,0x989488,6)
        for z in [8.0,21] { box(0,z,0,span-4,0.1,0.44,0x525453) }
        for x in stride(from:-half+6,through:half-4,by:14) {
            box(x,-0.21,-4,1.7,4.3,0.62,0x39444a)
            box(x,1.13,0,1.2,0.65,0.72,0xe8af3c)
        }
        // Each service envelope includes the full 129 m ship and clearance
        // at both ends. Load the hold grid and place cranes above it.
        let berths = max(1,Int(span/156))
        let lane = span/Double(berths)
        let crane = SiteModel.quayCrane(large:false,outreach:15)
        for i in 0..<berths {
            let mid = -half+lane*(Double(i)+0.5)
            batch.add("coaster",at(mid,-15),Alignment.sea,yaw - .pi/2,1,1,1,0xab4d33)
            for hold in 0..<6 {
                let x = mid+27-Double(hold)*12.78
                for j in -3...3 {
                    stack(x,-15+Double(j)*2.58,Alignment.sea+8.02,1,3)
                }
            }
            for dx in [-24.12,14.22] {
                crane.emit(to:&batch,center:at(mid+dx,0),yaw:yaw,datum:level)
            }
        }
        // Carrier aisles between stack blocks, a clear perimeter drive and
        // a truck lane that runs from the surveyed road gate to the apron.
        let back = depth-40
        for z in [31.0,back] { box(0,z,0,span-9,0.08,10,0x5c5c57) }
        for x in [-half+9,gateX,half-9] {
            box(x,(back+31)/2,0,9,0.09,back-30,0x5c5c57)
        }
        for x in stride(from:-half+22,through:half-21,by:13.1) where abs(x-gateX)>13 {
            for z in stride(from:41.0,through:back-9,by:3.3) {
                if Int((z-41)/3.3)%10<7 { stack(x,z,level+0.04,0,5) }
            }
        }
        let rear = depth-16
        for (lo,hi) in [(-half+6,gateX-14),(gateX+14,half-6)] {
            if hi-lo<30 { continue }
            let bays = Int((hi-lo)/11)
            let w = Double(bays)*11-1
            let x = (hi+lo)/2
            let height = 8+Double(planKey(at(x,rear),seed)%6)
            box(x,rear,0,w,height,22,0x7d8886,19)
            box(x,rear,height,w+1,0.62,23,0xc2c0b7)
            for i in 0..<bays {
                let u = x+11*(Double(i)-Double(bays-1)/2)
                box(u,rear-11,0,4.4,4.8,0.48,0x464a47)
                box(u,rear,height+0.62,3.6,0.48,18,0xa6b1b3)
                if i%3==1 { batch.add("van",at(u,rear-14.4),level,yaw,2.3,2.7,6,0xd9d5c4,0,1) }
            }
        }
        box(gateX,depth-21,0,12,0.1,42,0x5c5c57)
        box(gateX+8,depth-9,0,5,3.9,8,0x5c767d,40)
        box(gateX+8,depth-9,3.9,6,0.42,9,0xcccaba)
        for sign in [-1.0,1] { box(gateX+sign*5.1,depth-16,0,0.5,6,0.5,0x60655f) }
        box(gateX,depth-16,6,12,0.71,4.4,0xc0b69b)
        let grade = gateLevel-level
        batch.add("block",at(gateX,depth+36),level-10,yaw,12,10,72,0x87847c,6,rise:grade)
        batch.add("surface",at(gateX,depth+36),level+0.1,yaw,12,1,72,0x5c5c57,30,rise:grade)
        batch.write(to:&bytes,directory:&d)
    }
}

extension TrialPort {
    /// Extend the working district onto buildable land. The handling yard is
    /// the noisy side. A line of sheds, a service drive and planted land face
    /// the city. Neither the approach nor the sheds consume existing streets.
    func emitFreight(_ map: Landscape, roads: [[Point]], clear: inout Clearing,
                     to bytes: inout Data, directory d: inout Directory) {
        var batch = CivicBatch()
        var excluded = Clearing()
        for line in roads {
            for p in line where simd_distance_squared(p,center)<1200*1200 { excluded.reserve(p,26) }
        }
        for e in d.streetNetwork?.edges ?? [] {
            let delta = e.b-e.a
            let t = max(0,min(1,simd_dot(center-e.a,delta)/max(1,simd_length_squared(delta))))
            if simd_distance_squared(e.a+delta*t,center)>1000*1000 { continue }
            let n = max(1,Int(ceil(simd_length(delta)/12)))
            for k in 0...n { excluded.reserve(e.a+delta*(Double(k)/Double(n)),17) }
        }
        // Grade the crossroad and street separately. Follow each road sample
        // with short slabs that shear vertically toward the next station.
        func road(_ p: Point, _ q: Point, _ h: Double, _ z: Double, _ width: Double, _ j: Int) {
            let len = simd_distance(p,q)
            if len < 0.15 { return }
            let u = (q-p)/len, side = Point(u.y,-u.x)
            let a = atan2(-u.x,u.y), middle = (p+q)/2
            let rise = z-h
            batch.add("block",middle,h-4.06,a,width+1.2,4,len+0.62,0x85847c,6,rise:rise)
            batch.add("surface",middle,h,a,width,1,len+0.32,0x4f5556,29,rise:rise)
            for sign in [-1.0,1] {
                let line = middle+side*((width/2-0.6)*sign)
                batch.add("surface",line,h+0.046,a,0.19,1,len+0.18,0xd7d3bd,rise:rise)
            }
            if j%2==0 {
                batch.add("surface",middle,h+rise*0.26+0.05,a,0.2,1,len*0.48,0xe3c16f,rise:rise*0.48)
            }
            clear.reserve(middle,width)
        }
        for (j,pair) in zip(freightPath,freightPath.dropFirst()).enumerated() {
            let (a,b) = pair
            road(a.point,b.point,a.level,b.level,12,j)
            if a.distance>18 { excluded.reserve(a.point,13) }
        }

        let rear = center+inland*(depth/2)
        func place(_ x: Double, _ z: Double) -> Point { rear+axis*x+inland*z }
        func land(_ p: Point) -> Bool {
            max(abs(p.x),abs(p.y)) < CruiseColumn.width/2-26 &&
                !excluded.contains(p) && !map.isWet(p) && map.airport?.reserves(p,margin:88) != true &&
                d.regionalRail?.near(p) != true && d.metroRail?.near(p) != true
        }
        // Start just inside the gate and extend each end until the grade,
        // water or another commitment interrupts the service road.
        let roadZ = 56.0
        let base = blend(level,gateLevel,roadZ/72)+0.14
        var built = Clearing()
        for sign in [-1.0,1] {
            let end = span/2 + 35 - sign*gateX
            var last = place(gateX,roadZ), high = base, run = 0.0
            var stations = [(distance:Double,y:Double)]()
            while run+9<end {
                let next = place(gateX+sign*(run+9),roadZ)
                if !land(next) || !land(next+inland*6) || !land(next-inland*6) { break }
                let y = map.ground(next)+0.4
                let target = blend(high,y,min(1,0.58/max(0.001,abs(y-high))))
                if target<y-0.21 || target>y+2.8 { break }
                stations.append((run+9,target))
                run += 9
                high = target
            }
            if run<64 { continue }
            high = base
            for (j,s) in stations.enumerated() {
                let next = place(gateX+sign*s.distance,roadZ)
                road(last,next,high,s.y,11,j)
                built.reserve(next,11)
                high = s.y
                last = next
            }
            // Flat cargo floors sit above sloping loading courts. Trial
            // widths shrink in whole vehicle bays until the plot fits.
            for side in [1.0,-1] {
                var start = 21.0
                while start+37 < run {
                    let key = planKey(place(gateX+sign*start,roadZ+side*22),seed)
                    let maxBays = min(Int((run-start)/11),4+Int(key%6))
                    var accepted = false
                    for bays in stride(from:maxBays,through:3,by:-1) {
                        let w = Double(bays)*11, mid = start+w*0.5
                        let x = gateX+sign*mid
                        let forecourt = side>0 ? 30.0:20.0
                        let b = side>0 ? 29+Double((key>>6)%25) : 17+Double((key>>6)%7)
                        let face = forecourt+5, endZ = face+b+2
                        func at(_ delta:Double, _ z:Double) -> Point {
                            place(x+delta,roadZ+side*z)
                        }
                        var lo = Double.infinity, hi = -Double.infinity, ok = true
                        samples: for k in -bays...bays {
                            for j in 0...10 {
                                let q = at(Double(k)*5.5,5+(endZ-5)*Double(j)/10)
                                if !land(q) { ok = false; break samples }
                                lo = min(lo,map.ground(q))
                                hi = max(hi,map.ground(q))
                            }
                        }
                        let i = min(stations.count-1,max(0,Int((mid/9).rounded())-1))
                        let curb = stations[i].y
                        let floor = hi+0.19
                        if !ok || hi-lo>2.65 || abs(floor-curb)>forecourt*0.068 { continue }
                        let facing = yaw+(side<0 ? Double.pi:0)
                        let tone = [0xa6a192,0x8c9797,0xa4a79f,0xa48e7c,0x708185][Int(key>>9)%5]
                        let roof = [0xc8c9c3,0x95a7ae,0x929d99,0xbdbaaa][Int(key>>16)%4]
                        let height = 7.8+Double((key>>11)%7)+(side>0 ? 2.2:0)
                        func box(_ x:Double, _ z:Double, _ y:Double, _ w:Double, _ h:Double,
                                 _ depth:Double, _ color:Int, _ kind:Int = 0) {
                            batch.add("block",at(x,z),floor+y,facing,w,h,depth,color,kind)
                        }
                        let court = at(0,5+forecourt/2)
                        batch.add("block",court,curb-3.82,facing,w+0.3,3.82,forecourt+0.2,0x89877e,6,rise:floor-curb)
                        let z = face+b/2
                        box(0,z,-3.7,w+1,3.7,b,0x87867f,6)
                        box(0,z,0,w-1.6,height,b, tone,19)
                        box(0,z,height,w-0.32,0.68,b+1.1,roof)
                        box(0,face-0.44,5.5,w-2,0.58,3.8,0x525f62)
                        let light = key&1==0 ? 0xd1d1c1:0x798f99
                        for door in 0..<bays {
                            let dx = Double(door)*11+5.5-w/2
                            box(dx,face,0.1,4.8,4.9,0.74,0x414c50)
                            box(dx,z,height+0.68,2.7,0.31,b-6,light)
                            if door%3==0 {
                                box(dx+3.2,face+b-4,height+0.68,2.75,1.4,4.6,0x737d7e)
                            }
                            if (Int(key>>3)+door)%3==0 {
                                let y = curb+(floor-curb)*(forecourt-4.4)/forecourt
                                batch.add("van",at(dx,face-4.4),y+0.06,facing,2.5,2.88,6.4,0xe1e0d6)
                            } else if (Int(key>>5)+door)%4==0 {
                                let paint = [0xbd5539,0x34586a,0xc9b991][(Int(key)+door)%3]
                                box(dx,face-7.5,0,2.6,1.2,12.4,0x474b4c)
                                batch.add("container",at(dx,face-7.5),floor+1.2,yaw + .pi/2,12.18,2.59,2.44,paint)
                            }
                        }
                        for k in -bays...bays {
                            for j in stride(from:4.0,through:endZ+4,by:8) {
                                let q = at(Double(k)*5.5,j)
                                built.reserve(q,6)
                                clear.reserve(q,7)
                            }
                        }
                        start += w+7+Double((key>>13)%11)
                        accepted = true
                        break
                    }
                    if !accepted { start+=10 }
                }
            }
        }
        // Use a variable-width woodland on dry, unclaimed land around the
        // apron. Retain clear sight lines at the gate and truck junction.
        var rng = CitySurvey.Random(state:seed ^ 0xd88ac7b1)
        let palette = [0x475f33,0x5f7441,0x4c6836,0x71854b,0x3c5b3e]
        let radius = span/2+belt
        for i in stride(from:-radius,through:radius,by:9) {
            for j in stride(from:-depth-45,through:belt+30,by:9) {
                let p = place(i+6*rng.draw(),j+6*rng.draw())
                let dist = distanceToYard(p)
                if dist<24 || dist>belt-24 || reserves(p) || !land(p) || built.contains(p) { continue }
                if simd_distance(p,gate)<34 || simd_distance(p,freightPath.last!.point)<42 { continue }
                let exposure = map.noise(p.x/56,p.y/65)
                if rng.draw() > min(0.91,0.29+0.46*fade(48,133,dist)+exposure*0.31) { continue }
                let w = 5+7*rng.draw()
                let h = w*(1.22+0.46*rng.draw())
                let tint = palette[Int(rng.draw()*Double(palette.count))]
                batch.add("crown",p,map.ground(p)-0.38,rng.draw()*6.28,w,h,w,tint,9)
                clear.reserve(p,5)
            }
        }
        // Repeat the planting survey along long independent truck approaches.
        for (i,s) in freightPath.enumerated() where i>3 && i+5<freightPath.count {
            if distanceToYard(s.point)<belt { continue }
            let delta = simd_normalize(freightPath[i+1].point-freightPath[i-1].point)
            for sign in [-1.0,1] {
                let p = s.point + Point(-delta.y,delta.x)*(sign*(27+20*rng.draw()))
                if land(p) && rng.draw()<0.78 {
                    let w = 6+5*rng.draw()
                    batch.add("crown",p,map.ground(p)-0.5,rng.draw()*6.28,w,w*1.42,w,0x537038,9)
                    clear.reserve(p,5)
                }
            }
        }
        batch.write(to:&bytes,directory:&d)
    }
}
