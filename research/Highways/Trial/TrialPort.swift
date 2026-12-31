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
        var best: Offer?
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
                        if price < best?.price ?? .infinity {
                            best = Offer(price:price,edge:face,u:u,v:v,width:width,depth:back,
                                         level:high,x:x,truckLevel:roof)
                        }
                    }
                }
            }
        }
        guard let b = best else { return nil }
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
