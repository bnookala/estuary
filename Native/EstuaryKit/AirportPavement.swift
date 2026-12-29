import Foundation
import simd

extension SiteModel.Part {
    /// Subtract the actual finite asphalt rectangles from another surface.
    /// Work in its local coordinates so a slanted cut on a stripe or a
    /// straight taxiway is still a single trapezoid at either end.
    func trim(against strips: [AirportPlan.Runway], setback: Double, into result: inout [Self]) {
        guard mesh == "surface" else { result.append(self); return }
        let u = axis, v = Point(-u.y,u.x)
        let ex = width/2, ez = depth/2
        var pieces = [[Point]]()
        for strip in strips {
            let d = Point(strip.x,strip.z)-position
            let a = Point(simd_dot(u,strip.axis),simd_dot(v,strip.axis))
            let b = Point(-a.y,a.x)
            let half = strip.length/2+setback, side = strip.width/2+setback
            let center = Point(simd_dot(d,u),simd_dot(d,v))
            guard abs(center.x) < ex+abs(a.x)*half+abs(b.x)*side,
                  abs(center.y) < ez+abs(a.y)*half+abs(b.y)*side,
                  abs(simd_dot(center,b)) < side+abs(b.x)*ex+abs(b.y)*ez,
                  abs(simd_dot(center,a)) < half+abs(a.x)*ex+abs(a.y)*ez else { continue }
            if pieces.isEmpty {
                pieces = [[Point(-ex,-ez),Point(ex,-ez),Point(ex,ez),Point(-ex,ez)]]
            }
            // Split off the area outside each plane. What remains inside
            // all four planes belongs to the crossing runway.
            var outside = [[Point]]()
            for polygon in pieces {
                var inner = polygon
                for (n,limit) in [(b,side),(-b,side),(a,half),(-a,half)] {
                    guard var p = inner.last else { break }
                    var remainder = [Point](), keep = [Point]()
                    var h = simd_dot(p-center,n)-limit
                    for q in inner {
                        let k = simd_dot(q-center,n)-limit
                        if (h>0) != (k>0) {
                            let split = p+(q-p)*(h/(h-k))
                            keep.append(split)
                            remainder.append(split)
                        }
                        if k>0 { keep.append(q) } else { remainder.append(q) }
                        p = q
                        h = k
                    }
                    if keep.count >= 3 { outside.append(keep) }
                    inner = remainder
                }
            }
            if outside.isEmpty { return }
            pieces = outside
        }
        if pieces.isEmpty { result.append(self); return }
        for polygon in pieces { fillConvex(polygon,into:&result) }
    }

    /// Cut a convex outline into horizontal strips sharing exact vertices.
    func fillConvex(_ polygon:[Point],into result:inout [Self]) {
        let u = axis, v = Point(-u.y,u.x)
        let levels = polygon.map { $0.y }.sorted()
        for (low, high) in zip(levels, levels.dropFirst()) where high-low > 0.001 {
            // A convex slice has one left and one right edge. The
            // surface mesh accepts independent offsets at the far edge.
            var left = Point(repeating:Double.infinity), right = -left
            var a = polygon.last!
            for b in polygon {
                if (a.y >= high) != (b.y >= high) {
                    let x = a.x+(Point(low,high)-a.y)*((b.x-a.x)/(b.y-a.y))
                    left = simd_min(left,x)
                    right = simd_max(right,x)
                }
                a = b
            }
            let span = right-left
            guard max(span.x,span.y) > 0.001 else { continue }
            // Face a triangular remnant from its wide end.
            let flip = span.x < 0.001
            let x = flip ? (left.y+right.y)/2 : (left.x+right.x)/2
            let offset = Point(left.y-left.x,right.y-right.x)
            var part = Self(mesh:mesh,position:position+u*x+v*((low+high)/2),y:y,
                            width:flip ? span.y:span.x,height:height,depth:high-low,
                            color:color,kind:kind,level:level,yaw:yaw+(flip ? .pi:0),rise:0)
            part.wall = SIMD2<Float>(flip ? Point(offset.y,offset.x):offset)
            result.append(part)
        }
    }
}
