import Foundation
import simd

/// A monument belongs on a traffic island only where the avenues have
/// room to circulate. The approach endpoints are shared exactly with the
/// arc samples so routing, parcel setbacks and the visible road agree.
struct BoulevardCircle {
    let center: Point
    let radius: Double // centreline
    let ring: [RoadEdge]
    var outer: Double { radius+5 }
    var island: Double { radius-5 }

    static func insert(at p: Point, streets: inout [RoadEdge], site: Directory.Stop) -> BoulevardCircle? {
        let arms = streets.indices.filter { streets[$0].a==p || streets[$0].b==p }
        guard arms.count>=4 else { return nil }
        let radius = arms.count>=7 ? 17.5:arms.count>=5 ? 14.5:12.0
        var proposed = streets
        var joins = [(angle:Double, point:Point)]()
        for i in arms {
            let e = streets[i], start = e.a==p
            let v = (start ? e.b:e.a)-p
            guard e.form.tier != .highway, simd_length(v)>radius+30 else { return nil }
            let q = p+simd_normalize(v)*radius
            proposed[i] = RoadEdge(a:start ? q:e.a,b:start ? e.b:q,form:e.form)
            joins.append((atan2(v.y,v.x),q))
        }
        joins.sort { $0.angle < $1.angle }
        var ring = [RoadEdge]()
        for i in joins.indices {
            let next = (i+1)%joins.count
            let angle = joins[i].angle
            let gap = joins[next].angle-angle+(next==0 ? 2 * Double.pi:0)
            guard gap>0.23 else { return nil }
            let n = Int(ceil(gap/(Double.pi/12)))
            var a = joins[i].point
            for j in 1...n {
                let t = angle + gap * Double(j)/Double(n)
                let b = j==n ? joins[next].point:p+Point(cos(t),sin(t))*radius
                ring.append(.init(a:a,b:b,form:.distributor))
                a = b
            }
        }
        proposed.append(contentsOf:ring)
        guard validGeometry(proposed,site:site) else { return nil }
        streets = proposed
        return Self(center:p,radius:radius,ring:ring)
    }
}

extension BoulevardCircle {
    /// A roundabout is a retrofit. Keep the original titles and test their
    /// full oriented footprint against the widened right-of-way.
    func clears(_ p:Point,axis:Point,width:Double,depth:Double) -> Bool {
        let v = p-center
        let x = max(0,abs(simd_dot(v,axis))-width/2)
        let z = max(0,abs(simd_dot(v,Point(-axis.y,axis.x)))-depth/2)
        return x*x+z*z>(outer+1.8)*(outer+1.8)
    }
}
