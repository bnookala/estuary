import simd

/// Work from the buildings that survived the terrain, setback and access
/// checks. Leave detached houses, service courts and wide rear gardens alone.
struct StreetCourt {
    struct Lot {
        let center, axis: Point
        let width, depth: Double
        let road: Int
        let seed: UInt32
        let urban: Bool
        var loading = 0.0
        var inward: Point { Point(-axis.y,axis.x) }
    }
    struct Interval {
        let lo, hi: Double
        var width: Double { hi-lo }
    }
    var lots = [Lot]()
    var trees = [Point]()

    /// Split a side passage at its midline. Only the nearest neighbour
    /// can share the space. A lone shop never paves over a house's yard.
    func span(_ a:Lot) -> Interval {
        let x = a.width/2
        var left = Double.infinity, right = left
        for b in lots where a.road==b.road && b.center != a.center {
            let offset = simd_dot(b.center-a.center,a.axis)
            let gap = abs(offset)-x-b.width/2
            if gap>0 && b.urban && gap<=8 {
                if offset<0 { left = min(left,gap/2) }
                else { right = min(right,gap/2) }
            }
        }
        return Interval(lo:-x-(left.isFinite ? left:0),hi:x+(right.isFinite ? right:0))
    }

    /// Parallel rows may share a rear court. Intersect the two frontage
    /// intervals in the same coordinate frame so that a step in one rear
    /// wall cannot run through the next building or into a private garden.
    static func rear(_ a:Lot,_ b:Lot,_ side:Interval,_ other:Interval) -> (Interval,Double)? {
        guard a.urban && b.urban && simd_dot(a.axis,b.axis)<(-0.999999) else { return nil }
        let gap = simd_dot(b.center-a.center,a.inward)-(a.depth+b.depth)/2
        guard gap>0, gap<=26 else { return nil }
        let along = simd_dot(b.center-a.center,a.axis)
        let common = Interval(lo:max(side.lo,along-other.hi),hi:min(side.hi,along-other.lo))
        return common.width>0.5 ? (common,gap):nil
    }

    func emit(edges:[BlockFrontage.Wall],frontage:HomeFrontage,paving:PavementSetbacks,
              ground:(Point)->Double,blocked:(Point)->Bool,to batch:inout CivicBatch) {
        guard lots.count>=2 else { return }
        guard lots.filter(\.urban).count>=2 else { return }
        var walls = [Lot](), gaps = [Double]()
        for a in lots where a.urban {
            let door = a.center-a.inward*a.depth/2
            if let gap = frontage.gap(a.road,from:door,inward:a.inward,width:min(4,a.width)),gap<12 {
                walls.append(a)
                gaps.append(gap)
            }
        }
        guard walls.count>=2, walls.count*2>=lots.count else { return }
        let spans = walls.map(StreetCourt(lots:walls).span)
        var beds = Set<Point>()
        for (i,a) in walls.enumerated() {
            let u = a.axis, v = a.inward, theta = atan2(u.y,u.x)
            let x = a.width/2, z = a.depth/2
            let side = spans[i], gap = gaps[i]
            let stone = [0xb2a893,0xa8a298,0xaba191,0xa69986][Int(a.seed%4)]

            // Terrain panels sit under the sidewalk, private walks and
            // loading bays. Split creases instead of raising the whole lot.
            func panel(_ x0:Double,_ x1:Double,_ z0:Double,_ z1:Double,_ tint:Int,
                       _ kind:Int = 52, _ budget:Int = 2) {
                let w = x1-x0, d = z1-z0
                guard w>0.1,d>0.1 else { return }
                let p = a.center+u*((x0+x1)/2)+v*((z0+z1)/2)
                let dx = u*w/2, dz = v*d/2
                let corners = [p-dx-dz,p+dx-dz,p+dx+dz,p-dx+dz]
                // A small lap under the original curb is harmless. Stop
                // before any new through street that crosses a rear title.
                func safe(_ q:Point) -> Bool {
                    !blocked(q) && edges.allSatisfy { simd_dot(q-$0.a,$0.inward)>=$0.margin-1.12 } &&
                        (z0 < -z || !paving.contains(q))
                }
                let y = corners.map(ground)
                let avg = (y[0]+y[1]+y[2]+y[3])*0.25
                let rise = (y[2]+y[3]-y[0]-y[1])/2, bank = (y[1]+y[2]-y[0]-y[3])/2
                let flat = abs(avg-ground(p))<0.046 && abs(y[0]-avg+(rise+bank)/2)<0.045 &&
                           hypot(rise/d,bank/w)<=0.07
                if flat && safe(p) && corners.allSatisfy(safe) {
                    batch.add("surface",p,avg+0.083-rise/2,theta,w,1,d,tint,kind,1,rise:rise,bank:bank)
                } else if budget>0 {
                    if w>d {
                        let m = (x0+x1)*0.5
                        panel(x0,m,z0,z1,tint,kind,budget-1)
                        panel(m,x1,z0,z1,tint,kind,budget-1)
                    } else {
                        let m = (z0+z1)*0.5
                        panel(x0,x1,z0,m,tint,kind,budget-1)
                        panel(x0,x1,m,z1,tint,kind,budget-1)
                    }
                }
            }
            panel(side.lo,side.hi,-z-gap,-z,stone)
            panel(side.lo,-x,-z,z,0x948f83)
            panel(x,side.hi,-z,z,0x948f83)
            for j in walls.indices where j>i {
                guard let (range,distance) = Self.rear(a,walls[j],side,spans[j]) else { continue }
                // Short alleys are paved. Larger courts get a planted
                // centre, with a narrow walk along each building.
                if distance<=12 {
                    panel(range.lo,range.hi,z,z+distance,0x9e978b)
                } else {
                    panel(range.lo,range.hi,z,z+1.8,0xaba598)
                    panel(range.lo,range.hi,z+1.8,z+distance-1.8,0x789353,4)
                    panel(range.lo,range.hi,z+distance-1.8,z+distance,0xaba598)
                }
            }
            for t in trees where abs(simd_dot(t-a.center,u))<x-2 {
                let behind = simd_dot(t-a.center,v)-z
                guard behind>2, behind<6, !blocked(t), !paving.contains(t),
                      walls.indices.contains(where:{ j in
                          guard let (r,d) = Self.rear(a,walls[j],side,spans[j]) else { return false }
                          let offset = simd_dot(t-a.center,u)
                          return d<=12 && d>=behind+2 && offset>r.lo+1.6 && offset<r.hi-1.6
                      }) else { continue }
                let dx = u*1.6, dz = v*1.6
                guard !beds.contains(t), [t-dx-dz,t+dx-dz,t+dx+dz,t-dx+dz].allSatisfy({ p in
                    !blocked(p) && !paving.contains(p) && abs(ground(t)-ground(p))<0.12
                }) else { continue }
                beds.insert(t)
                batch.add("block",t,ground(t)-0.16,theta,3.2,0.4,3.2,0xbdb19f,0,1)
                batch.add("block",t,ground(t)+0.236,theta,2.85,0.12,2.85,0x657e43,4,1)
            }
        }
    }
}
