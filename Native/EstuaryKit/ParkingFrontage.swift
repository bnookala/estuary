import simd

/// Move a winning car park within its block. Keep its orientation, bay
/// count, street and programme. A long driveway on a splayed block often
/// needs a sideways slide as well as a shorter approach.
enum ParkingFrontage {
    typealias Edge = PublicSpace.Edge

    /// The allowed centres form an interval on the line parallel to the
    /// curb. Erode each parcel half-plane by the support of the entire pad,
    /// including its two leading corners, then choose the least lateral move.
    static func slide(_ pad:PublicSpace, from origin:Point, along u:Point,
                      limits:[Edge], range:ClosedRange<Double>) -> Double? {
        var lo = range.lowerBound, hi = range.upperBound
        for e in limits {
            let v = e.b-e.a
            guard simd_length_squared(v)>0.0004 else { return nil }
            let n = simd_normalize(Point(-v.y,v.x))
            let extent = (abs(simd_dot(n,pad.axis))*pad.width + abs(simd_dot(n,pad.normal))*pad.depth)/2
            let need = extent + e.margin - simd_dot(origin-e.a,n)
            let k = simd_dot(u,n)
            if k>0.000001 { lo = max(lo,need/k) }
            else if k < -0.000001 { hi = min(hi,need/k) }
            else if need>0.00001 { return nil }
            if lo>hi+0.00001 { return nil }
        }
        return max(lo,min(hi,0))
    }

    /// The former grade belongs to the old footprint. Check the new
    /// plane at closer intervals than the initial civic site survey.
    private static func regrade(_ p:PublicSpace, center:Point, edges:[Edge],
                                ground:(Point)->Double, blocked:(Point)->Bool) -> PublicSpace? {
        let dx = p.axis*p.width/2, dz = p.normal*p.depth/2
        let gx = (ground(center+dx)-ground(center-dx))/p.width
        let gz = (ground(center+dz)-ground(center-dz))/p.depth
        guard hypot(gx,gz)<0.042, !blocked(center) else { return nil }
        var low = Double.infinity, high = -Double.infinity
        let nx = Int(ceil(p.width/6)), nz = Int(ceil(p.depth/6))
        for i in 0...nx {
            let x = p.width*(Double(i)/Double(nx)-0.5)
            for j in 0...nz {
                let z = p.depth*(Double(j)/Double(nz)-0.5)
                let q = center+p.axis*x+p.normal*z, h = ground(q)
                guard h>=0.6, !blocked(q) else { return nil }
                let level = h-gx*x-gz*z
                low = min(low,level)
                high = max(high,level)
                if high-low>=1.35 { return nil }
            }
        }
        let exits = [p.axis,-p.axis,p.normal,-p.normal].map { direction in
            edges.compactMap { e -> Double? in
                let v = simd_normalize(e.b-e.a), n = Point(-v.y,v.x)
                let k = -simd_dot(direction,n)
                return k>0.001 ? (simd_dot(center-e.a,n)-e.margin+2.4)/k:nil
            }.min() ?? 0
        }
        return PublicSpace(center:center,axis:p.axis,width:p.width,depth:p.depth,datum:high+0.24,
            gradeX:gx,gradeZ:gz,use:p.use,seed:p.seed,town:p.town,snowy:p.snowy,arid:p.arid,exits:exits)
    }

    static func fit(_ site:FacilitySite, streets:[Edge], perimeter:[Edge],
                    paving:PavementSetbacks, ground:(Point)->Double, blocked:(Point)->Bool,
                    demand:Facility.Demand, eligibleCenter:(Point)->Bool = { _ in true }) -> FacilitySite? {
        let p = site.pad, out = p.normal*site.facing
        let run = simd_dot(site.entrance-p.center,out)-p.depth/2
        guard site.use == .parking, p.town==nil, run>8, perimeter.count>=3 else { return nil }
        for road in streets {
            let line = road.b-road.a, length = simd_length(line)
            guard length>12 else { continue }
            let u = line/length, n = Point(-u.y,u.x)
            let along = simd_dot(site.entrance-road.a,u)
            let lateral = simd_dot(site.entrance-road.a,n)
            guard abs(abs(lateral)-road.margin)<0.01, along>=0, along<=length,
                  lateral*simd_dot(out,n)<0, abs(simd_dot(out,n))>0.78 else { continue }
            // Keep the drive mouth away from intersections. Try shorter
            // advances where a turning head or a change in slope intervenes.
            let range = (6-along)...(length-6-along)
            for fraction in [1.0,0.75,0.5,0.25] {
                let advance = (run-5.5)*fraction
                guard advance>=1 else { continue }
                let origin = p.center+out*advance
                guard let offset = slide(p,from:origin,along:u,limits:perimeter,range:range),
                      abs(offset)<=min(60,p.width) else { continue }
                let center = origin+u*offset
                guard eligibleCenter(center) else { continue }
                let pad = PavementSetbacks.Pad(center:center,width:p.width,depth:p.depth)
                guard let test = paving.fit(pad,along:p.axis), test.width==p.width,test.depth==p.depth,
                      let moved = regrade(p,center:center,edges:perimeter,ground:ground,blocked:blocked)
                    else { continue }
                // Run the same driveway grade, terrain and crossing checks
                // as the original bid, without admitting another programme.
                guard var fitted = FacilitySite.fit(moved,streets:[road],perimeter:perimeter,
                    jobs:demand.jobs,density:demand.density,transit:demand.transit,
                    industry:demand.industrial,ground:ground,blocked:blocked,paving:paving,
                    canInset:false,preference:{ use,_ in use == .parking ? 1:0 }),
                    fitted.use == .parking, fitted.facing==site.facing,
                    fitted.collector==site.collector else { continue }
                fitted.parkingLayoutSeed = planKey(p.center,p.seed ^ 0x73c94f1a)
                return fitted
            }
        }
        return nil
    }
}
