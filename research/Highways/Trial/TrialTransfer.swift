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
            var shared = 0
        }
        struct Floor {
            let p:Point, h:Double, extent:Double
        }
        let main = [a,b], center = [i,j]
        var floors = [RegionIndex:[Floor]]()
        func key(_ p:Point) -> RegionIndex { .init(Int(floor(p.x/32)),Int(floor(p.y/32))) }
        func protect(_ line:TrialLine) {
            let w = line.kind=="main" ? Double(line.lanes)*3.6+4.4:3.65
            for (p,h) in zip(line.points,line.heights) where simd_distance_squared(p,a.points[i])<1500*1500 {
                floors[key(p),default:[]].append(Floor(p:p,h:h,extent:w+6.0))
            }
        }
        protect(a)
        protect(b)
        func arm(_ road:Int,_ direction:Double,_ inbound:Bool,_ fly:Bool) -> Arm {
            let line = main[road], k = center[road]
            let toward = inbound ? -direction:direction
            let outer = line.advance(k,toward*(fly ? 1180:510))
            let inner = line.advance(k,toward*(fly ? 465:290))
            let first = Double(line.lanes)*3.6-0.1
            var arm = Arm(), distance = 0.0
            let step = toward>0 ? -1:1
            for n in stride(from:outer,through:inner,by:step) {
                let u = line.direction(n)*direction
                if n != outer { distance += simd_distance(line.points[n-step],line.points[n]) }
                let exit = fade(0,fly ? 355:218,distance)
                let x = blend(first,fly ? 68:41,exit)
                arm.points.append(line.points[n]+Point(u.y,-u.x)*x)
                arm.heights.append(line.heights[n]+0.055)
                if x < first+15.5 { arm.shared = arm.points.count-1 }
            }
            return arm
        }
        func connect(_ from:Arm,_ to:Arm,_ fly:Bool) -> TrialLine {
            let p = from.points.last!, q = to.points.last!
            let u = simd_normalize(p-from.points[from.points.count-2])
            let v = simd_normalize(q-to.points[to.points.count-2])
            let scale = simd_distance(p,q)*(fly ? 0.44:0.39)
            let c = p+u*scale, d = q+v*scale
            let intervals = Int(ceil(simd_distance(p,q)/5))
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
            for _ in 0..<24 {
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
            var grade = 0.041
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
                            floor = max(floor,other.h+9.8)
                        }
                    }
                }}
                let end = n<path.count/2 ? levels[lo]:levels[hi]
                levels[n] = blend(end,floor,fade(0,60,distances))
                grade = max(grade,(levels[n]-levels[lo])/(run[n]-run[lo]),
                            (levels[n]-levels[hi])/(run[hi]-run[n]))
            }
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
            return TrialLine(points:path,heights:levels,kind:"ramp",lanes:1,seed:planKey(path[0],map.seed))
        }
        // Survey the low quadrants first. Subsequent flyovers account for
        // decks already accepted, including other ramps on their way up.
        for fly in [false,true] {
            for first in 0...1 {
                let second = 1-first
                for sign in [-1.0,1] {
                    let forward = main[first].direction(center[first])*sign
                    let dot = simd_dot(Point(-forward.y,forward.x),main[second].direction(center[second]))
                    let turn = (dot>0)==fly ? 1.0:-1.0
                    let entry = arm(first,sign,true,fly), exit = arm(second,turn,false,fly)
                    guard min(entry.points.count,exit.points.count)>2 else { continue }
                    let ramp = connect(entry,exit,fly)
                    protect(ramp)
                    lines.append(ramp)
                }
            }
        }
    }
}
