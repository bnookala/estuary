import Foundation
import simd

/// A convex survey block inherits street lines from more than one era.
/// Work in frontage coordinates so a taper can run to either end.
enum BlockFrontage {
    struct Wall {
        let a,axis,inward:Point
        let length,margin:Double
        let age:Int
    }
    static let singleDepth = 55.0
    static func urban(density:Double,jobs:Double,walk:Double,fringe:Double) -> Bool {
        density>=0.59 && fringe<0.42 && (jobs>=0.21 || walk>=0.55 || density>=0.74)
    }

    /// A non-parallel street may claim the land left beyond a single
    /// historic row. Its foundations, service yard and garden must all
    /// lie beyond the old title boundary. Leave a two metre separation.
    static func secondStreet(_ edges:[Wall],primary:Int) -> (side:Int,limit:Wall)? {
        guard edges.count>=4 else { return nil }
        let main = edges[primary]
        let limit = Wall(a:main.a,axis:main.axis,inward:main.inward,length:main.length,
                         margin:singleDepth+2,age:main.age)
        var best = 25.0
        var index:Int?
        for i in edges.indices where i != primary {
            let wall = edges[i]
            let alignment = -simd_dot(wall.axis,main.axis)
            guard alignment>0.78, wall.length>best, wall.margin<8 else { continue }
            // Require room for two narrow titles and their entrances.
            let v = wall.a-main.a+wall.inward*(wall.margin+15)
            let a = simd_dot(v,main.inward)-limit.margin
            let b = a+simd_dot(wall.axis,main.inward)*wall.length
            guard max(a,b)>0 else { continue }
            let fraction = min(a,b)>=0 ? 1:max(a,b)/abs(a-b)
            let useful = fraction*wall.length
            if useful>best { index=i; best=useful }
        }
        return index.map { ($0,limit) }
    }

    /// A short end street sometimes owns a whole triangle. If no house
    /// fit there, a longer side street can take over the vacant block.
    /// The finished road and the actual doorway still have to coincide.
    static func vacantSide(_ edges:[Wall],primary:Int) -> Int? {
        let minLength = max(39,edges[primary].length*1.75)
        return edges.indices.filter {
            $0 != primary && edges[$0].length>minLength && edges[$0].margin<8
        }.max { edges[$0].length<edges[$1].length }
    }

    /// Narrow infill follows its street's ordinary building line. A
    /// large-site height bonus on a small wedge reads as a lone tower.
    static func roofLimit(width:Double,depth:Double,storeys:Double,jobs:Double) -> Double {
        let tight = min(width,depth)<13 || width*depth<235
        let bonus = tight ? 1.0:2.0
        let maximum = (tight ? 4.0:6.0)+floor(4*fade(0.44,0.87,jobs))
        return 0.5+3.25*min(maximum,max(3,storeys+bonus))
    }

    /// A wide rectangle may miss an acute corner entirely. Intersect the
    /// original grant with the half-planes at both ends of a short shop
    /// or house. Hold its street line and keep the ordinary setbacks.
    static func corner(_ edges:[Wall],start:Point,axis:Point,normal:Point,
                       width:Double,setback:Double,limit:Double) -> (Point,Double,Double)? {
        guard width>=9, limit-setback>=11 else { return nil }
        for run in [min(limit-setback,18),11] {
            var left = -width/2, right = width/2
            for wall in edges {
                let k = simd_dot(axis,wall.inward)
                let along = simd_dot(normal,wall.inward)
                let distance = simd_dot(start-wall.a,wall.inward)-wall.margin+min(0,along)*(run+setback)
                if k>0.000001 { left=max(left,(-distance+0.02)/k) }
                else if k < -0.000001 { right=min(right,(-distance+0.02)/k) }
                else if distance<0 { right=left; break }
            }
            if right-left>=7.5 {
                return (start+axis*((left+right)*0.5),right-left,run)
            }
        }
        return nil
    }
}
