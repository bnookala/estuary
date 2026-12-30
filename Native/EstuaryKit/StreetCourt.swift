import simd

/// Work from the buildings that survived the terrain, setback and access
/// checks. Pair the rear grants without crossing a loading apron or private fence.
struct StreetCourt {
    struct Lot {
        let center, axis: Point
        let width, depth: Double
        let road: Int
        let seed: UInt32
        let urban: Bool
        var loading = 0.0
        // Paired rows keep their actual lot edges relative to the
        // finished building, which can shift when the street is clipped.
        var title: Interval? = nil
        // Remaining depth behind the finished wall, including any loading
        // apron. A service lot or an unpaired row has no usable rear grant.
        var rearDepth: Double? = nil
        var detached = false
        var inward: Point { Point(-axis.y,axis.x) }

        // A long title may extend well beyond the last fitted lawn.
        // Record only grass that actually reached the rear margin.
        private(set) var rearTurf: Interval? = nil
        mutating func recordTurf(_ pad:PavementSetbacks.Pad) {
            guard let title, let rearDepth else { return }
            let delta = pad.center-center
            let end = simd_dot(delta,inward)+(pad.depth-depth)/2
            guard abs(end-(rearDepth-0.30))<0.001 else { return }
            let x = simd_dot(delta,axis)
            let span = Interval(lo:max(title.lo,x-pad.width/2),hi:min(title.hi,x+pad.width/2))
            if span.width>=0.6 { rearTurf = span }
        }
    }
    struct Interval {
        let lo, hi: Double
        var width: Double { hi-lo }
    }
    var lots = [Lot]()
    var trees = [Point]()
    var entries = [(lot:Point,walk:EntryWalk)]()

    /// Only a narrow passage between two urban neighbours gets paving.
    /// Plant the remaining width within the surveyed title, including
    /// beside a private house. Leave the ends of the row to CornerGarden.
    func bands(_ a:Lot) -> (paved:Interval,garden:Interval) {
        let x = a.width/2
        var left = (gap:Double.infinity,urban:false), right = left
        for b in lots where a.road==b.road && b.center != a.center {
            let offset = simd_dot(b.center-a.center,a.axis)
            let gap = abs(offset)-x-b.width/2
            if offset<0 && gap<left.gap { left = (gap,b.urban) }
            if offset>0 && gap<right.gap { right = (gap,b.urban) }
        }
        func reach(_ next:(gap:Double,urban:Bool),_ edge:Double?) -> (paved:Double,garden:Double) {
            guard a.urban, next.gap.isFinite, next.gap>0 else { return (x,x) }
            let limit = edge.map { max(x,min($0,x+next.gap)) }
            let paved = next.urban && next.gap<=8 ? (limit ?? x+next.gap/2):x
            return (paved,min(limit ?? paved,x+12))
        }
        let l = reach(left,a.title.map { -$0.lo }), r = reach(right,a.title?.hi)
        return (Interval(lo:-l.paved,hi:r.paved),Interval(lo:-l.garden,hi:r.garden))
    }

    func span(_ a:Lot) -> Interval { bands(a).paved }

    /// Parallel rows may share a rear court. Intersect the two frontage
    /// intervals in the same coordinate frame so that a step in one rear
    /// wall cannot run through the next building or into a private garden.
    static func rear(_ a:Lot,_ b:Lot,_ side:Interval,_ other:Interval,
                     limit:Double = 26) -> (Interval,Double)? {
        guard a.urban && b.urban && simd_dot(a.axis,b.axis)<(-0.999999) else { return nil }
        let gap = simd_dot(b.center-a.center,a.inward)-(a.depth+b.depth)/2
        guard gap>0, gap<=limit else { return nil }
        let along = simd_dot(b.center-a.center,a.axis)
        let common = Interval(lo:max(side.lo,along-other.hi),hi:min(side.hi,along-other.lo))
        return common.width>0.5 ? (common,gap):nil
    }

    /// Where a row of apartments backs onto houses, carry soft ground
    /// to the private boundary. Work in survey coordinates, since the
    /// midpoint between two clipped walls isn't the property line.
    static func mixedGarden(_ a:Lot,_ house:Lot,span:Interval) -> (Interval,Double)? {
        guard a.urban, !house.urban, house.detached, a.road != house.road,
              let own = a.title, let other = house.title,
              let spare = a.rearDepth, let yard = house.rearDepth,
              simd_dot(a.axis,house.axis)<(-0.999999), yard>=0 else { return nil }
        let delta = house.center-a.center
        let x = simd_dot(delta,a.axis)
        let common = Interval(lo:max(span.lo,own.lo,x-other.hi),
                              hi:min(span.hi,own.hi,x-other.lo))
        guard common.width>=0.6 else { return nil }
        let gap = simd_dot(delta,a.inward)-(a.depth+house.depth)/2
        // Paired streets reserve a metre on each side of the back line.
        // Turf can cross this seam, never the private yard or a larger void.
        let end = gap-yard<=spare+2.001 ? gap-yard:spare
        guard end-a.loading>=2, end<=46 else { return nil }
        return (common,end)
    }

    /// Two enclosed gardens each leave 30 cm behind the hedge, in addition
    /// to the metre reserved by each street survey. Join only that narrow
    /// common margin. A clipped title can leave a larger, unrelated void.
    static func backLine(_ a:Lot,_ b:Lot) -> (Interval,Double,Double)? {
        guard a.detached, b.detached, a.road != b.road,
              a.title != nil, b.title != nil,
              let first = a.rearTurf, let second = b.rearTurf,
              let da = a.rearDepth, let db = b.rearDepth,
              da>=0.30, db>=0.30, a.loading==0, b.loading==0,
              simd_dot(a.axis,b.axis)<(-0.999999) else { return nil }
        let delta = b.center-a.center
        let gap = simd_dot(delta,a.inward)-(a.depth+b.depth)/2
        let seam = gap-da-db
        guard seam >= -0.001, seam <= 2.001 else { return nil }
        let x = simd_dot(delta,a.axis)
        let overlap = Interval(lo:max(first.lo,x-second.hi),hi:min(first.hi,x-second.lo))
        guard overlap.width>=0.6 else { return nil }
        return (overlap,da-0.30,gap-db+0.30)
    }

    func emit(edges:[BlockFrontage.Wall],frontage:HomeFrontage,paving:PavementSetbacks,
              ground:(Point)->Double,blocked:(Point)->Bool,to batch:inout CivicBatch) {
        // The door landing is already in place. Keep its private walk
        // unless accepted forecourt panels cover the entire route.
        var uncovered = entries.map { $0.walk.width*$0.walk.depth }
        var forecourts = Set<Int>()
        defer {
            for i in entries.indices where uncovered[i]>0.0001 {
                var walk = entries[i].walk
                let planted = !forecourts.contains(i)
                if planted { walk.alignCourt(inward:Point(-sin(walk.yaw),cos(walk.yaw))) }
                walk.emit(to:&batch,planted:planted)
            }
        }
        guard lots.count>=2 else { return }
        guard lots.contains(where:{ $0.urban }) else { return }
        let houses = lots.filter { $0.detached && $0.rearDepth != nil }
        var walls = [Lot](), gaps = [Double]()
        for a in lots where a.urban {
            let door = a.center-a.inward*a.depth/2
            if let gap = frontage.gap(a.road,from:door,inward:a.inward,width:min(4,a.width)),gap<12 {
                walls.append(a)
                gaps.append(gap)
            }
        }
        let shared = walls.count>=2 && walls.count*2>=lots.count
        guard shared || !houses.isEmpty else { return }
        let spans = walls.map(bands)
        var beds = Set<Point>()
        for i in 0..<(walls.count+houses.count) {
            let a = i<walls.count ? walls[i] : houses[i-walls.count]
            let u = a.axis, v = a.inward, theta = atan2(u.y,u.x)
            let x = a.width/2, z = a.depth/2
            let stone = [0xb2a893,0xa8a298,0xaba191,0xa69986][Int(a.seed%4)]

            // Terrain panels sit under the sidewalk, private walks and
            // loading bays. Split creases instead of raising the whole lot.
            func panel(_ x0:Double,_ x1:Double,_ z0:Double,_ z1:Double,_ tint:Int,
                       _ kind:Int = 52, _ budget:Int = 2, shade:Bool = false, entry:Int? = nil) {
                let w = x1-x0, d = z1-z0
                guard w>0.1,d>0.1 else { return }
                let p = a.center+u*((x0+x1)/2)+v*((z0+z1)/2)
                let dx = u*w/2, dz = v*d/2
                let corners = [p-dx-dz,p+dx-dz,p+dx+dz,p-dx+dz]
                // A small lap under the original curb is harmless. Stop
                // before any new through street that crosses a rear title.
                func safe(_ q:Point) -> Bool {
                    !blocked(q) && edges.allSatisfy { simd_dot(q-$0.a,$0.inward)>=$0.margin-1.12 } &&
                        (z0 < -z ? (kind != 4 || !paving.paved(q)):!paving.contains(q))
                }
                let y = corners.map(ground)
                let avg = (y[0]+y[1]+y[2]+y[3])*0.25
                let rise = (y[2]+y[3]-y[0]-y[1])/2, bank = (y[1]+y[2]-y[0]-y[3])/2
                let flat = abs(avg-ground(p))<0.046 && abs(y[0]-avg+(rise+bank)/2)<0.045 &&
                           hypot(rise/d,bank/w)<=0.07
                if flat && safe(p) && corners.allSatisfy(safe) {
                    batch.add("surface",p,avg+0.083-rise/2,theta,w,1,d,tint,kind,1,rise:rise,bank:bank)
                    if let entry {
                        // Even a partial apron can reach into a planting pocket.
                        forecourts.insert(entry)
                        // Both rectangles share the lot axes. Recursive
                        // panels have disjoint interiors, so only count
                        // each emitted piece inside the walk footprint.
                        let walk = entries[entry].walk
                        let offset = simd_dot(walk.center-a.center,v)
                        let across = min(x1,walk.width/2)-max(x0,-walk.width/2)
                        let along = min(z1,offset+walk.depth/2)-max(z0,offset-walk.depth/2)
                        uncovered[entry] -= max(0,across)*max(0,along)
                    }
                    // Use only a fully accepted plane. A split panel may have
                    // lost part of its lawn to a crossing or a terrain crease.
                    guard shade, w>=8.5, d>=13, hypot(rise/d,bank/w)<=0.042 else { return }
                    var rng = CitySurvey.Random(state:planKey(p,a.seed ^ 0xc93d8e51))
                    let side = rng.draw()<0.5 ? -1.0:1.0
                    let spread = 4.3+1.3*rng.draw()
                    let along = min(d/2-5,1.5+2*rng.draw())
                    let tree = p+u*(side*(w/2-3.7))+v*along
                    guard !trees.contains(where:{ simd_distance_squared($0,tree)<64 }),
                          safe(tree), [u,-u,v,-v].allSatisfy({ safe(tree+$0*3) }) else { return }
                    batch.add("crown",tree,ground(tree)-0.12,theta,spread,spread*1.4,spread,
                              rng.draw()<0.5 ? 0x557844:0x70904c,9,1)

                    // Keep the middle open for play. On broader lawns a short
                    // hedge backs an inward-facing seat beside the shade tree.
                    guard w>=10, d>=15 else { return }
                    let length = min(7,d*0.35), offset = along-4
                    let x = side*(w/2-1), screen = p+u*x+v*offset
                    let seat = screen-u*(side*1.12)
                    let top = avg+0.083+bank*x/w+rise*offset/d
                    let grade = rise*length/d
                    guard safe(seat), safe(screen), safe(screen+v*(length/2)), safe(screen-v*(length/2)),
                          !trees.contains(where:{ simd_distance_squared($0,seat)<36 ||
                              simd_distance_squared($0,screen)<49 }) else { return }
                    batch.add("block",screen,top-0.15-grade/2,theta,0.7,1.32,length,0x537442,0,1,
                              rise:grade,bank:bank*0.7/w)
                    batch.add("bench",seat,top-side*1.12*bank/w,theta+side * .pi/2,
                              2.35,1,0.8,0x825a3e,0,1,bank:side*rise*2.35/d)
                } else if budget>0 {
                    if w>d {
                        let m = (x0+x1)*0.5
                        panel(x0,m,z0,z1,tint,kind,budget-1,entry:entry)
                        panel(m,x1,z0,z1,tint,kind,budget-1,entry:entry)
                    } else {
                        let m = (z0+z1)*0.5
                        panel(x0,x1,z0,m,tint,kind,budget-1,entry:entry)
                        panel(x0,x1,m,z1,tint,kind,budget-1,entry:entry)
                    }
                }
            }
            func lawn(_ r:Interval, _ start:Double, _ end:Double) {
                let d = end-start
                let center = a.center+u*((r.lo+r.hi)/2)+v*((start+end)/2)
                guard let pad = paving.fit(.init(center:center,width:r.width,depth:d),along:u),
                      pad.width==r.width, pad.depth==d else { return }
                let nx = max(2,Int(ceil(r.width/5))), nz = max(2,Int(ceil(d/5)))
                for ix in 0...nx {
                    let line = a.center+u*(r.lo+r.width*Double(ix)/Double(nx))
                    for iz in 0...nz {
                        let q = line+v*(start+d*Double(iz)/Double(nz))
                        if blocked(q) || ground(q)<0.65 ||
                            edges.contains(where:{simd_dot(q-$0.a,$0.inward)<$0.margin}) {
                            return
                        }
                    }
                }
                panel(r.lo,r.hi,start,end,0x789353,4,shade:a.urban)
            }
            if i>=walls.count {
                for j in houses.indices where j>i-walls.count {
                    if let (r,lo,hi) = Self.backLine(a,houses[j]) { lawn(r,z+lo,z+hi) }
                }
                continue
            }
            let side = spans[i].paved, garden = spans[i].garden, gap = gaps[i]
            // A private row can outnumber the shops across the block.
            // Keep the public court density test separate from these lawns.
            for house in houses {
                guard let (r,limit) = Self.mixedGarden(a,house,span:garden) else { continue }
                // The private grass ends 30 cm before the surveyed boundary.
                let gap = simd_dot(house.center-a.center,v)-z-house.depth/2
                let yard = house.rearDepth ?? 0
                let margin = abs(gap-limit-yard)<0.001 ? min(0.30,yard):0
                lawn(r,z+a.loading,z+limit+margin)
            }
            // A single shop among houses still needs a public approach.
            guard shared || a.title != nil && a.rearDepth != nil else { continue }
            let entry = entries.firstIndex { $0.lot==a.center }
            panel(side.lo,side.hi,-z-gap,-z,stone,entry:entry)
            panel(side.lo,-x,-z,z,0x948f83)
            panel(x,side.hi,-z,z,0x948f83)
            // The strip alongside a building can meet the sidewalk. Check
            // its full length for newer streets before extending to the curb.
            func flank(_ lo:Double,_ hi:Double) {
                // Test the entire flank except for the final metre of
                // foundation reserve behind this sidewalk.
                let front = max(0,gap-0.35-1.2)
                let w = hi-lo, d = front+a.depth+a.loading
                guard w>=0.6 else { return }
                let c = a.center+u*((lo+hi)/2)+v*((a.loading-front)/2)
                guard let pad = paving.fit(.init(center:c,width:w,depth:d),along:u),
                      pad.width==w, pad.depth==d else { return }
                panel(lo,hi,-z-gap+0.35,z+a.loading,0x789353,4)
            }
            flank(garden.lo,side.lo)
            flank(side.hi,garden.hi)
            // Two facing apartment lots still need grass when most of the
            // block is houses. Only the denser rows receive alleys or walks.
            if !shared {
                for j in walls.indices where j>i {
                    let b = walls[j]
                    guard let da = a.rearDepth, let db = b.rearDepth,
                          let (range,distance) = Self.rear(a,b,garden,spans[j].garden,limit:72),
                          distance>=da+db-0.001, distance<=da+db+2.001,
                          distance-a.loading-b.loading>=2 else { continue }
                    lawn(range,z+a.loading,z+distance-b.loading)
                }
                continue
            }
            for j in walls.indices where j>i {
                let b = walls[j]
                guard let (range,distance) = Self.rear(a,b,garden,spans[j].garden,limit:72) else { continue }
                let start = z+a.loading, end = z+distance-b.loading
                let run = end-start
                // A short alley keeps its old paved width and never covers
                // the service aprons. Only gardens may share the wider title.
                if distance<=12 || run<9 {
                    if distance<=26, run>0,
                       let (alley,_) = Self.rear(a,b,side,spans[j].paved) {
                        let c = a.center+u*((alley.lo+alley.hi)/2)+v*((start+end)/2)
                        let strip = PavementSetbacks.Pad(center:c,width:alley.width,depth:run)
                        if let pad = paving.fit(strip,along:u), pad.width==strip.width, pad.depth==run {
                            panel(alley.lo,alley.hi,start,end,0x9e978b)
                        }
                    }
                    continue
                }
                let mid = (range.lo+range.hi)/2
                let center = a.center+u*mid+v*((start+end)/2)
                guard let pad = paving.fit(.init(center:center,width:range.width,depth:run),along:u),
                      pad.width==range.width, pad.depth==run else { continue }
                if distance>26 {
                    let nx = max(2,Int(ceil(range.width/6))), nz = Int(ceil(run/6))
                    var clear = true
                    survey: for ix in 0...nx {
                        let base = a.center+u*(range.lo+range.width*Double(ix)/Double(nx))
                        for iz in 0...nz {
                            let q = base+v*(start+run*Double(iz)/Double(nz))
                            if blocked(q) || ground(q)<0.6 { clear = false; break survey }
                        }
                    }
                    guard clear else { continue }
                }
                panel(range.lo,range.hi,start,start+1.8,0xaba598)
                panel(range.lo,range.hi,start+1.8,end-1.8,0x789353,4)
                panel(range.lo,range.hi,end-1.8,end,0xaba598)
                if distance>26 {
                    // Vary the planting along the court. Each tree stays
                    // inside its strip, clear of both walks and older trees.
                    guard range.width>=7.5, run>=15 else { continue }
                    var rng = CitySurvey.Random(state:a.seed ^ b.seed)
                    let count = run>=38 && range.width>=10 ? 2:1
                    for k in 0..<count {
                        let offset = (range.width-7.5)*(rng.draw()-0.5)
                        let t = (Double(k)+0.26+0.48*rng.draw())/Double(count)
                        let tree = center+u*offset+v*((run-11)*(t-0.5))
                        let size = 4.8+rng.draw()*1.9, angle = rng.draw()*6.28
                        let color = rng.draw()<0.5 ? 0x527741:0x698747
                        guard !trees.contains(where:{ simd_distance_squared($0,tree)<64 }),
                              !blocked(tree), ground(tree)>0.6,
                              [u,-u,v,-v].allSatisfy({ axis in
                                  let p = tree+axis*3.5
                                  return !blocked(p) && abs(ground(p)-ground(tree))<0.24
                              }) else { continue }
                        batch.add("crown",tree,ground(tree)-0.14,angle,size,size*1.36,size,color,9,1)
                    }
                }
            }
            for t in trees where abs(simd_dot(t-a.center,u))<x-2 {
                let behind = simd_dot(t-a.center,v)-z
                guard behind>a.loading+2, behind<6, !blocked(t), !paving.contains(t),
                      walls.indices.contains(where:{ j in
                          guard let (r,d) = Self.rear(a,walls[j],side,spans[j].paved) else { return false }
                          let offset = simd_dot(t-a.center,u)
                          return d<=12 && d-walls[j].loading>=behind+2 && offset>r.lo+1.6 && offset<r.hi-1.6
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
