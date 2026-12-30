import simd

/// Follow the actual curb where two private paving panels would otherwise
/// leave a wedge of bare ground. The old rectangles remain the fallback
/// on a bend, beside a crossing, or where the terrain stops fitting.
enum CourtEdge {
    static func survey(_ plots:inout [EntrancePlot], front:Point, axis:Point, half:Double,
                       ground:(Point)->Double, blocked:(Point)->Bool, paved:(Point)->Bool) {
        guard plots.count==2, abs(plots[0].depth-plots[1].depth)>0.35 else { return }
        let inward = Point(-axis.y,axis.x)
        let reach = min(plots[0].depth,plots[1].depth)
        // Query both outer corners and the joint beneath the walking line.
        // All three rays must find pavement within a short curb return.
        func hit(_ x:Double) -> Double? {
            let origin = front+axis*x-inward*reach
            var low = 0.0, high = 0.15
            guard !paved(origin) else { return nil }
            while high<=1.81 {
                if paved(origin-inward*high) {
                    for _ in 0..<5 {
                        let mid = (low+high)/2
                        if paved(origin-inward*mid) { high = mid } else { low = mid }
                    }
                    // PavementSetbacks allows 5 cm under the verge.
                    return max(0,low-0.06)
                }
                low = high
                high += 0.15
            }
            return nil
        }
        guard let a = hit(-half), let b = hit(0), let c = hit(half),
              abs(b-(a+c)/2)<0.08 else { return }
        // Only extend over unobstructed ground on the same plane. Check
        // intermediate points down the full strip, including the seam.
        let spans = [Point(a,b),Point(b,c)]
        for j in 0...1 {
            let p = plots[j], edge = spans[j]
            let n = max(1,Int(ceil(p.width/0.5)))
            for i in 0...n {
                let u = Double(i)/Double(n)
                let far = reach+blend(edge.x,edge.y,u)
                let steps = max(1,Int(ceil((far-reach)/0.35)))
                for k in 0...steps {
                    let d = blend(reach,far,Double(k)/Double(steps))
                    let q = p.center+axis*(p.width*(u-0.5))+inward*(p.depth/2-d)
                    let y = p.start-0.065+p.bank*(u-0.5)+p.rise*(1-d/p.depth)
                    let h = ground(q)
                    guard h>0.65, abs(h-y)<0.028, !blocked(q), !paved(q) else { return }
                }
            }
        }
        for j in 0...1 { plots[j].curb = spans[j] }
    }
}
