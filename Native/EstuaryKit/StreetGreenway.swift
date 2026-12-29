import simd

extension ApproachIndex {
    /// The narrow land between two roads can be empty while the other
    /// side of the local street serves a full row. Houses and civic sites
    /// are planned later, so use buildable titles to estimate demand.
    static func servesRow(_ block:CitySurvey.Block,side:Int,from a:Point,to b:Point,
                          roads:[CitySurvey.Road]) -> Bool {
        let poly = block.outline, v = poly[side]
        let start = poly[(side+poly.count-1)%poly.count].p
        let span = simd_distance(start,v.p)
        guard span>0.01 else { return false }
        let axis = (v.p-start)/span, normal = Point(-axis.y,axis.x)
        let x = simd_dot(a-start,axis), y = simd_dot(b-start,axis)
        var lo = max(0,min(x,y)), hi = min(span,max(x,y))
        // A single loading bay needs its street, even on a short side.
        if block.industry { return hi-lo>0.001 }
        let row = 3.0*24 // three standard residential grants
        guard !block.park, hi-lo>=row, abs(simd_dot(axis,block.direction))>0.999999 else { return false }

        // Clip frontage from the survey line to the back of an 8 m
        // building, using the 2 m margin and minimum 1.35 m front yard.
        let depth = roads[v.incoming].width/2+2+1.35+8
        for j in poly.indices where j != side {
            let p = poly[(j+poly.count-1)%poly.count].p
            let edge = simd_normalize(poly[j].p-p), inward = Point(-edge.y,edge.x)
            let setback = roads[poly[j].incoming].width/2+2
            let room = simd_dot(start-p,inward)-setback + depth*min(0,simd_dot(normal,inward))
            let k = simd_dot(axis,inward)
            if k>0.000001 { lo = max(lo,-room/k) }
            else if k < -0.000001 { hi = min(hi,-room/k) }
            else if room<0 { return false }
            if hi-lo<row { return false }
        }
        return true
    }

    /// A local and a collector can enclose a sliver with no usable frontage
    /// between them. Keep the through route and give the short local leg to
    /// pedestrians only when cars can already get around the same block.
    static func greenway(from a:Point,to b:Point,via i:Int,
                         exits:(Point)->[Arm]) -> [Int]? {
        let run = simd_distance(a,b)
        guard (54...110).contains(run) else { return nil }
        let mouth = exits(a), far = exits(b), axis = (b-a)/run
        guard mouth.count==3, far.count>=3,
              let local = mouth.first(where:{ $0.index==i }), local.width<9,
              let continuation = far.first(where:{
                  $0.index != i && simd_dot(simd_normalize($0.point-b),axis)>0.98
              }) else { return nil }

        // Leave a continuous cross street at the former tee. The other end
        // must retain its own local continuation and a side street.
        for link in mouth where link.index != i {
            let neck = simd_distance(a,link.point)
            guard neck>1, neck<30,
                  let other = mouth.first(where:{ $0.index != link.index && $0.index != i }),
                  simd_dot(simd_normalize(other.point-a),(link.point-a)/neck) < -0.98,
                  abs(simd_dot(axis,(link.point-a)/neck))<0.70 else { continue }
            for trunk in exits(link.point) where trunk.width>=9.5 {
                let delta = trunk.point-link.point, span = simd_length(delta)
                guard span>=run*0.85, simd_dot(delta/span,axis)>0.98 else { continue }
                let normal = Point(-delta.y,delta.x)/span
                let first = simd_dot(a-link.point,normal), last = simd_dot(b-link.point,normal)
                // Both ends of a straight walk must clear the collector,
                // even after a possible arterial upgrade. Reserve its outer
                // sidewalk, half the 2.7 m path and a 30 cm verge.
                let clear = max(12.6,trunk.width)/2 + 2.3 + 1.35 + 0.30
                guard min(abs(first),abs(last))>=clear else { continue }
                // Leave buildable land on the wider end alone.
                let occupied = (local.width+trunk.width)/2+3.3
                guard first*last>0, max(abs(first),abs(last))-occupied<14 else { continue }

                // A direct return, or one extra leg where the two grids
                // are staggered. Measure actual links, not straight-line gaps.
                if let back = far.first(where:{ $0.point==trunk.point }) {
                    let length = simd_distance(trunk.point,b)
                    if length<38 && neck+span+length<=run*2.1 {
                        return [link.index,trunk.index,back.index]
                    }
                }
                let leg = simd_distance(continuation.point,b)
                for back in exits(continuation.point) where back.point==trunk.point {
                    let end = simd_distance(back.point,continuation.point)
                    guard end<48, neck+span+leg+end<=min(310,run*3.8) else { continue }
                    return [link.index,trunk.index,back.index,continuation.index]
                }
            }
        }
        return nil
    }
}
