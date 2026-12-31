import simd

/// Join a 4.5 m path to the back of the timber walk. Cut the first
/// course along the quay, then return to square sections at the next joint.
struct QuayLanding {
    let start,step:Point
    let count:Int
    let level:Double
    let trim:SIMD2<Float>

    init?(center:Point,axis:Point,grade:Double,deck:Double,length:Double,destination:Point) {
        let inward = Point(-axis.y,axis.x)
        let delta = destination-center
        guard simd_length(delta)>12 else { return nil }
        let direction = simd_normalize(delta)
        let cosine = simd_dot(direction,inward)
        guard cosine>=0.85 else { return nil }
        let offset = direction*(5.26/cosine)
        let station = simd_dot(offset,axis)
        guard abs(station)+2.25/cosine<=length/2 else { return nil }
        start = center+offset
        level = deck+grade*station+0.006
        let rest = destination-start
        count = Int(ceil(simd_length(rest)/9))
        step = rest/Double(count)
        let right = Point(direction.y,-direction.x)
        trim = SIMD2<Float>(Float(-4.5*simd_dot(right,inward)/cosine),Float(4.5*grade/cosine))
    }

    func accepts(_ end:Double) -> Bool {
        for side in [-0.5,0,0.5] {
            let run = simd_length(step)-side*Double(trim.x)
            let rise = end-level-side*Double(trim.y)
            if run<=0 || abs(rise)>0.065*run { return false }
        }
        return true
    }
}
