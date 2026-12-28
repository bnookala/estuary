import simd

extension ApproachIndex {
    struct Triangle {
        let corner, tee, outer, feeder:Point
        let redundant, incoming, local:Int
    }

    /// Two broad roads may have been drawn to the same property line
    /// before the local subdivision was surveyed. A short triangular
    /// extension beyond the last distributor can then duplicate both
    /// sides of the block and leave two intersections inside one another.
    static func triangle(_ p:Point,_ q:Point,via i:Int,arms:(Point)->[Arm]) -> Triangle? {
        let a = arms(p), b = arms(q)
        guard a.count==3, b.count==3,
              let approach = a.first(where:{ $0.index==i }), approach.width>=10,
              let end = a.first(where:{ $0.index != i && $0.width>=10 &&
                  simd_dot(simd_normalize($0.point-p),simd_normalize(p-q))>0.995 }),
              let feeder = a.first(where:{ $0.index != i && $0.index != end.index }),
              feeder.width>=10 else { return nil }
        let terminal = arms(end.point)
        guard terminal.count==3,
              terminal.allSatisfy({ $0.index==end.index || $0.width<9.5 }),
              let local = b.first(where:{ $0.width<9.5 }),
              terminal.contains(where:{ $0.point==local.point }),
              let continuation = b.first(where:{ $0.index != i && $0.index != local.index }),
              continuation.width>=10, simd_distance(q,continuation.point)>23 else { return nil }
        let detour = simd_distance(q,local.point)+simd_distance(local.point,end.point)
        let reach = simd_distance(q,end.point)
        guard reach<165, detour<reach*1.8, detour<210, simd_distance(q,feeder.point)>23 else { return nil }
        // The feeder and local must continue through the new tee. Do
        // not exchange one acute fork for another or make a new hairpin.
        let along = simd_normalize(feeder.point-q), side = simd_normalize(continuation.point-q)
        let out = simd_normalize(local.point-q)
        guard simd_dot(along,out) < -0.78, max(simd_dot(along,side),simd_dot(out,side))<0.64 else { return nil }
        return Triangle(corner:p,tee:q,outer:end.point,feeder:feeder.point,
                        redundant:end.index,incoming:feeder.index,local:local.index)
    }
}
