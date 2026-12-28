import simd

extension ApproachIndex {
    struct Fan {
        let tip, fork, tee:Point
        let outside, middle, trunk:Arm
        let crossStreet:Int
    }

    /// A short dead-end collector with a side street just before the
    /// end can fold both streets back along its own alignment. The next
    /// intersections already have facing cross streets. Join those and
    /// stop the middle street at the new crossing instead of the tip.
    static func fan(_ tip:Point,_ fork:Point,via i:Int,arms:(Point)->[Arm]) -> Fan? {
        let mouth = arms(tip), split = arms(fork)
        guard mouth.count==2, split.count==3,
              let outside = mouth.first(where:{ $0.index != i }), outside.width<9.5,
              let trunk = split.first(where:{ $0.index != i && $0.width>=9.5 }),
              let middle = split.first(where:{ $0.index != i && $0.width<9.5 }) else { return nil }
        let direction = simd_normalize(fork-tip)
        let outer = simd_normalize(outside.point-tip)
        let inner = simd_normalize(middle.point-fork)
        guard simd_dot(direction,simd_normalize(trunk.point-fork))>0.99,
              simd_dot(direction,outer)>0.78, simd_dot(direction,inner)>0.86,
              simd_dot(outer,inner)>0.86 else { return nil }

        let a = trunk.point, b = outside.point, width = simd_distance(a,b)
        guard (42...160).contains(width),
              let (t,_) = StreetNetworkMap.intersection(a,b,fork,middle.point),
              min(t,1-t)*width>=20 else { return nil }
        let axis = (b-a)/width
        let tee = node(a+axis*(t*width))
        guard abs(simd_dot(inner,axis))<0.55, abs(simd_dot(outer,axis))<0.63,
              simd_distance(tee,middle.point)>50, simd_distance(tee,fork)>width,
              simd_distance(b,tip)>width else { return nil }

        func facing(_ p:Point,_ out:Point) -> Arm? {
            let exits = arms(p)
            guard exits.count==3 else { return nil }
            return exits.first { simd_dot(simd_normalize($0.point-p),out)>0.88 }
        }
        guard let left = facing(a,-axis), let right = facing(b,axis) else { return nil }
        return Fan(tip:tip,fork:fork,tee:tee,outside:outside,middle:middle,trunk:trunk,
                   crossStreet:left.width>=right.width ? left.index:right.index)
    }
}
