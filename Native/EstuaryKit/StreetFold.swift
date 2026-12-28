import simd

extension ApproachIndex {
    struct Fold {
        let local, cross:Arm
        let path:[Point]
    }

    /// A collector can overshoot its last tee, run across the end of
    /// a subdivision, then immediately return along a residential street.
    /// Continue the opposing local through the tee instead. Both discarded
    /// corners must be short, unbranched and behind the new building line.
    static func fold(_ tee:Point,_ end:Point,via i:Int,arms:(Point)->[Arm]) -> Fold? {
        let next = arms(end)
        guard next.count==2, let cross = next.first(where:{ $0.index != i }),
              cross.width>=9.5, (12...32).contains(simd_distance(end,cross.point)) else { return nil }
        let bend = arms(cross.point)
        guard bend.count==2, let local = bend.first(where:{ $0.index != cross.index }),
              local.width<9.5, simd_distance(local.point,cross.point)>85 else { return nil }
        let exits = arms(tee)
        let spine = simd_normalize(tee-end), incoming = simd_normalize(cross.point-local.point)
        guard exits.count==3,
              exits.contains(where:{ $0.width>=9.5 && simd_dot(simd_normalize($0.point-tee),spine)>0.99 }),
              let opposite = exits.first(where:{ $0.width<9.5 }),
              simd_distance(tee,opposite.point)>22, simd_dot(incoming,spine) < -0.72 else { return nil }
        let heading = simd_normalize(opposite.point-tee)
        guard abs(simd_dot(spine,heading))<0.57,
              (0.43...0.97).contains(simd_dot(incoming,heading)),
              let (t,_) = StreetNetworkMap.intersection(tee,tee-heading*66,cross.point,local.point)
        else { return nil }
        let pivot = tee-heading*(t*66)
        let reach = simd_distance(pivot,cross.point)
        guard t*66>30, reach<65, simd_distance(pivot,local.point)>reach+25,
              reach+simd_distance(tee,end)+simd_distance(end,cross.point)>t*66+16 else { return nil }
        // Retain the long stretch of frontage, easing only the last
        // turn between the original line and the opposite curb.
        let a = pivot-incoming*16, b = pivot+heading*16
        let path = [local.point,a,(a*4+pivot*4+b)/9,(a+pivot*4+b*4)/9,b,tee]
        return Fold(local:local,cross:cross,path:path)
    }
}
