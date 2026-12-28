import simd

extension ApproachIndex {
    struct Crossing {
        let fixed:[Point]
        let moves:[Point:Point]
        let slots:[Int]

        /// Hold the existing building line along the outer part of the
        /// block. Ease the final turn into the new junction over 20 m.
        func approach(_ a:Point,_ b:Point) -> [Point] {
            let p = ApproachIndex.node(a), q = ApproachIndex.node(b)
            guard let tee = moves[p] ?? moves[q] else { return [a,b] }
            if let x = moves[p], let y = moves[q] { return [x,y] }
            let end = moves[p] == nil ? a:b
            let origin = moves[p] == nil ? b:a
            let length = simd_distance(end,origin)
            let axis = (end-origin)/length
            let slip = simd_dot(tee-origin,axis)
            let lateral = tee-origin-axis*slip
            let reach = max(49,simd_length(lateral)*1.65)
            if simd_length_squared(lateral)<4 || length-slip<reach+42 {
                return [moves[p] ?? a,moves[q] ?? b]
            }
            let bend = origin+axis*(slip+reach)
            let x = bend+axis*10, y = bend+simd_normalize(tee-bend)*10
            let points = [end,x,(x+2*bend+y)*0.25,y,tee]
            return moves[p] == nil ? points:Array(points.reversed())
        }
    }

    /// Two local forks on opposite sides of an avenue can put four
    /// junctions inside one another. Keep the avenue on its centreline
    /// and place a single crossing between the two local intersections.
    static func crossing(_ a:Point,_ b:Point,via i:Int,arms:(Point)->[Arm]) -> Crossing? {
        let axis = simd_normalize(b-a), normal = Point(-axis.y,axis.x)
        let center = node((a+b)/2)
        var slots = [Int](), fixed = [Point](), moves = [a:center,b:center]
        var side = 0.0
        for p in [a,b] {
            let exits = arms(p)
            guard exits.count==3,
                  let spine = exits.first(where:{ $0.index != i && $0.width>=9.5 }),
                  simd_dot(simd_normalize(spine.point-p),simd_normalize(p-center))>0.998,
                  let fork = exits.first(where:{ $0.index != i && $0.width<9.5 }),
                  simd_distance(fork.point,p)<32 else { return nil }
            let offset = simd_dot(fork.point-center,normal)
            guard abs(offset)>1, side*offset<=0 else { return nil }
            side = offset
            let outward = offset>0 ? normal:-normal
            let tee = node(center+outward*30)
            let locals = arms(fork.point).filter { $0.index != fork.index }
            guard locals.count==2, locals.allSatisfy({ $0.width<9.5 && simd_distance($0.point,tee)>61 }),
                  locals.allSatisfy({ simd_dot($0.point-tee,outward)>0 }),
                  locals.contains(where:{ abs(simd_dot(axis,simd_normalize($0.point-fork.point)))>0.80 }),
                  simd_dot(simd_normalize(locals[0].point-tee),simd_normalize(locals[1].point-tee)) < 0.1
            else { return nil }
            moves[fork.point] = tee
            slots += [spine.index,fork.index]+locals.map(\.index)
            fixed += [spine.point]+locals.map(\.point)
        }
        guard Set(fixed).count==6, Set(slots).count==8, moves.count==4 else { return nil }
        return Crossing(fixed:fixed,moves:moves,slots:slots)
    }
}
