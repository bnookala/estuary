import Foundation
import simd
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

extension TrialPlan {
    /// Depart on the outside in left-hand traffic. A long movement leaves
    /// first, climbs clear of the direct exit, then turns across both
    /// carriageways. Opposite turns run through opposite quadrants.
    mutating func stack(_ a:TrialLine,_ i:Int,_ b:TrialLine,_ j:Int,_ map:Landscape) {
        struct Arm {
            var points = [Point]()
            var heights = [Double]()
            let road:Int
            var shared = 0
        }
        struct Floor {
            let p:Point, h:Double, extent:Double, road:Int
        }
        let main = [a,b], center = [i,j]
        // Sample both approaches as well as the crossing. A pocket of
        // vacant land under a dense city should not buy a rural footprint.
        guard let tile = map.cruise else { return }
        func occupation(_ p:Point) -> Double {
            let sample = tile.metro.sample(tile.origin+p,elevation:map.ground(p))
            return min(1,sample.density*0.76+sample.jobs*0.42)
        }
        let focus = occupation(a.points[i])
        var floors = [RegionIndex:[Floor]]()
        func key(_ p:Point) -> RegionIndex { .init(Int(floor(p.x/32)),Int(floor(p.y/32))) }
        func protect(_ line:TrialLine,_ road:Int = -1) {
            let w = line.kind=="main" ? Double(line.lanes)*3.6+4.4:3.65
            for (p,h) in zip(line.points,line.heights) where simd_distance_squared(p,a.points[i])<1500*1500 {
                floors[key(p),default:[]].append(Floor(p:p,h:h,extent:w+6.0,road:road))
            }
        }
        protect(a,0)
        protect(b,1)
        func arm(_ road:Int,_ direction:Double,_ inbound:Bool,_ fly:Bool,_ extra:Double) -> Arm {
            let line = main[road], k = center[road]
            let toward = inbound ? -direction:direction
            let approach = line.points[line.advance(k,toward*390)]
            let space = 1-fade(0.28,0.96,0.5*(focus+occupation(approach)))
            let turn = fly ? 222+94*space:136+84*space
            let start = turn+(fly ? 345+80*space:145+35*space)+extra
            let outer = line.advance(k,toward*start)
            let inner = line.advance(k,toward*turn)
            let first = Double(line.lanes)*3.6-0.1
            var arm = Arm(road:road), distance = 0.0
            let step = toward>0 ? -1:1
            for n in stride(from:outer,through:inner,by:step) {
                let ahead = line.points[min(n+4,line.points.count-1)]
                let behind = line.points[max(0,n-4)]
                let u = simd_normalize(ahead-behind)*direction
                if n != outer { distance += simd_distance(line.points[n-step],line.points[n]) }
                let exit = fade(0,fly ? 145+35*space:126+33*space,distance)
                let x = first+exit*(fly ? 21+9*space:17+5*space)
                arm.points.append(line.points[n]+Point(u.y,-u.x)*x)
                arm.heights.append(line.heights[n]+0.055)
                if x < first+11.4 { arm.shared = arm.points.count-1 }
            }
            return arm
        }
        func connect(_ from:Arm,_ to:Arm,_ fly:Bool) -> (TrialLine,Double,Double) {
            let p = from.points.last!, q = to.points.last!
            let u = simd_normalize(p-from.points[from.points.count-2])
            let v = simd_normalize(q-to.points[to.points.count-2])
            let scale = simd_distance(p,q)*(fly ? 0.407:0.39)
            let c = p+u*scale, d = q+v*scale
            let intervals = max(2,Int(ceil(simd_distance(p,q)/5)))
            var path = from.points
            for n in 1..<intervals {
                let t = Double(n)/Double(intervals), s = 1-t
                let left = p*(s*s*s)+c*(3*s*s*t)
                let right = d*(3*s*t*t)+q*(t*t*t)
                path.append(left+right)
            }
            path.append(contentsOf:to.points.reversed())
            // Large offsets on a short change of tangent can fold the
            // inside edge of the curve. Fair the path before profiling.
            for _ in 0..<(fly ? 18:10) {
                let prior = path
                for n in 1..<path.count-1 {
                    path[n] = prior[n]*0.5+(prior[n-1]+prior[n+1])*0.25
                }
            }
            // Lock the two merge sections to their parent decks. Every
            // projected crossing past the split contributes a height bound.
            let lo = from.shared, hi = path.count-1-to.shared
            var levels = [Double](repeating:0,count:path.count)
            var run = [0.0]
            for k in 1..<path.count {run.append(run.last!+simd_distance(path[k],path[k-1]))}
            for k in 0...lo { levels[k] = from.heights[k] }
            for k in 0...to.shared {levels[path.count-1-k] = to.heights[k]}
            var enter = 0.041, leave = 0.041
            for n in (lo+1)..<hi {
                let p = path[n], cell = key(p)
                let distances = min(run[n]-run[lo],run[hi]-run[n])
                let ground = max(map.ground(p),map.waterLevel(p) ?? -Double.infinity)
                var floor = ground+8.4
                if map.isWet(p) || map.isWet(p+Point(0,12)) || map.isWet(p-Point(0,12)) ||
                   map.isWet(p+Point(12,0)) || map.isWet(p-Point(12,0)) { floor = max(floor,Alignment.deck+5.1) }
                for x in -1...1 {for z in -1...1 {
                    for other in floors[cell &+ RegionIndex(x,z)] ?? [] {
                        if simd_distance_squared(p,other.p)<other.extent*other.extent {
                            floor = max(floor,other.h+8.75)
                        }
                    }
                }}
                let end = n<path.count/2 ? levels[lo]:levels[hi]
                levels[n] = blend(end,floor,fade(0,60,distances))
                enter = max(enter,(levels[n]-levels[lo])/(run[n]-run[lo]))
                leave = max(leave,(levels[n]-levels[hi])/(run[hi]-run[n]))
            }
            let grade = max(enter,leave)
            // Two slope-limited passes extend each high point into its
            // approaches. Round short vertical kinks with a local average.
            for n in (lo+1)..<hi {
                levels[n] = max(levels[n],levels[n-1]-grade*(run[n]-run[n-1]))
            }
            for n in ((lo+1)..<hi).reversed() {
                levels[n] = max(levels[n],levels[n+1]-grade*(run[n+1]-run[n]))
            }
            for _ in 0..<8 {
                let previous = levels
                for n in (lo+1)..<hi {
                    let t = (run[n]-run[n-1])/(run[n+1]-run[n-1])
                    levels[n] = (previous[n]+blend(previous[n-1],previous[n+1],t))*0.5
                }
            }
            let line = TrialLine(points:path,heights:levels,kind:"ramp",lanes:1,seed:planKey(path[0],map.seed))
            return (line,enter,leave)
        }
        // Verify after smoothing. Only the actual merge against its own
        // parent may share pavement. A failed turn disqualifies the stack.
        func fits(_ line:TrialLine,_ from:Arm,_ to:Arm,_ fly:Bool) -> Bool {
            let p = line.points, h = line.heights
            for k in p.indices {
                if k>0 && k<p.count-1 {
                    let x = p[k]-p[k-1], y = p[k+1]-p[k]
                    let twiceArea = abs(x.x*y.y-x.y*y.x)
                    let scale = simd_length(x)*simd_length(y)*simd_length(x+y)
                    if scale<2*twiceArea*(fly ? 100.0:72.0) {return false}
                }
                if map.isWet(p[k]) && h[k]<Alignment.deck+4.5 {return false}
                let cell = key(p[k])
                for x in -1...1 {for z in -1...1 {
                    for other in floors[cell &+ RegionIndex(x,z)] ?? [] {
                        guard simd_distance_squared(p[k],other.p)<other.extent*other.extent else {continue}
                        if other.road==from.road && k<=from.shared+2 {continue}
                        if other.road==to.road && k>=p.count-3-to.shared {continue}
                        if h[k]-other.h<7.9 {return false}
                    }
                }}
            }
            return true
        }

        // Longer approaches only earn their extra land when a grade
        // constraint binds. The two ends are free to move independently.
        func solve(_ first:Int,_ sign:Double,_ fly:Bool) -> (TrialLine,Double)? {
            let second = 1-first
            let forward = main[first].direction(center[first])*sign
            let dot = simd_dot(Point(-forward.y,forward.x),main[second].direction(center[second]))
            let turn = (dot>0)==fly ? 1.0:-1.0
            var pre = 0.0, post = 0.0
            var best:TrialLine?, cost = Double.infinity
            for _ in 0..<8 {
                let entry = arm(first,sign,true,fly,pre)
                let exit = arm(second,turn,false,fly,post)
                guard min(entry.points.count,exit.points.count)>2 else { break }
                let (ramp,enter,leave) = connect(entry,exit,fly)
                var climb = 0.0, drop = 0.0
                for n in 1..<ramp.points.count {
                    let length = simd_distance(ramp.points[n-1],ramp.points[n])
                    let grade = (ramp.heights[n]-ramp.heights[n-1])/length
                    climb = max(climb,grade)
                    drop = max(drop,-grade)
                }
                let steep = max(climb,drop)
                let value = ramp.length + max(0,steep-0.060)*38000
                if steep<=0.065 && value<cost && fits(ramp,entry,exit,fly) {
                    cost = value
                    best = ramp
                }
                if steep<=0.060 && best != nil { break }
                let step = fly ? 90.0:29.0
                if enter>0.060 || leave<=0.060 {pre += step}
                if leave>0.060 || enter<=0.060 {post += step}
            }
            guard let best else { return nil }
            return (best,cost)
        }
        var direct = [TrialLine]()
        for first in 0...1 {
            for sign in [-1.0,1] {
                guard let (ramp,_) = solve(first,sign,false) else { return }
                protect(ramp)
                direct.append(ramp)
            }
        }
        // The lower of the two flyover pairs needs less climbing room.
        // Price both orders against the actual elevation of all four arms.
        let low = floors
        var flyovers = [TrialLine](), best = Double.infinity
        for start in 0...1 {
            floors = low
            var ramps = [TrialLine](), cost = 0.0
            order: for first in [start,1-start] {
                for sign in [-1.0,1] {
                    guard let (ramp,value) = solve(first,sign,true) else { break order }
                    protect(ramp)
                    ramps.append(ramp)
                    cost += value
                }
            }
            if ramps.count==4 && cost<best {best = cost; flyovers = ramps}
        }
        if flyovers.count==4 {lines += direct + flyovers}
    }
}
