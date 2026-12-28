import simd

/// The level playing surface is only part of a public lot. Carry its lawn
/// out to the finished sidewalks without enlarging the field or moving paths.
enum ParkVerge {
    static func boundary(_ block: CitySurvey.Block, frontage: HomeFrontage) -> CitySurvey.Polygon {
        let v = block.outline
        var interior = v
        for i in v.indices {
            let a = v[(i+v.count-1)%v.count].p, b = v[i].p
            let run = simd_distance(a,b)
            guard run>0.01 else { return [] }
            let n = Point(a.y-b.y,b.x-a.x)/run
            // The surveyed road may now be a footpath, or have widened at
            // a bridge. Use the most restrictive surviving curb on this side.
            let count = max(3,Int(ceil(run/21)))
            var margin = 0.0
            for j in 0..<count {
                let probe = a+(b-a)*((Double(j)+0.5)/Double(count))+n*18
                if let gap = frontage.gap(v[i].incoming,from:probe,inward:n,width:0.3) {
                    // HomeFrontage carries a 35 cm lap under the sidewalk.
                    margin = max(margin,18.35-gap)
                }
            }
            let inset = margin>0 ? margin:10
            interior = CitySurvey.cut(interior,normal:-n,offset:simd_dot(-n,a)-inset,street:v[i].incoming)
        }
        return interior
    }

    static func emit(_ park: PublicSpace, block: CitySurvey.Block, frontage: HomeFrontage,
                     ground: (Point)->Double, blocked: (Point)->Bool, to batch: inout CivicBatch,
                     tint: Int? = nil, reach: Double? = 36) {
        // Match the first two material choices in PublicSpace.emit.
        var rng = CitySurvey.Random(state:park.seed)
        let grass = park.snowy ? 0xe2e8e9:park.arid ? 0x9c9c56:rng.draw()<0.5 ? 0x719349:0x769f59
        let stone = rng.draw()<0.5 ? 0xb4987b:0xaea99c
        let color = tint ?? (park.use == .square ? stone:grass)
        let lot = boundary(block,frontage:frontage)
        for poly in strips(park,lot:lot,reach:reach) {
            drape(poly,ground:ground,blocked:blocked) { a,b,c,d,h,slope in
                // Material 39 maps the unit quad to four surveyed corners.
                // Rise and bank hold the second coordinates of C and D.
                batch.add("surface",a,h,slope.x,b.x,slope.y,b.y,color,39,
                          rise:c.y,bank:d.y,trim:SIMD2(Float(d.x),Float(c.x)))
            }
        }
    }

    /// Peel four disjoint strips from the lot. Use the original half planes
    /// even at skew intersections and limit landscaping on very deep sites.
    static func strips(_ park: PublicSpace, lot: CitySurvey.Polygon, reach: Double? = 36) -> [CitySurvey.Polygon] {
        var inner = lot, result = [CitySurvey.Polygon]()
        let sides = [park.axis,-park.axis,park.normal,-park.normal].enumerated().map { i,n in
            (n,simd_dot(n,park.center)+(i<2 ? park.width:park.depth)/2)
        }
        // Where the whole remainder of a block is landscaped, use its
        // surveyed curb as the outer edge even on an acute corner.
        if let reach {
            for (n,end) in sides {
                inner = CitySurvey.cut(inner,normal:n,offset:end+reach,street:-1)
            }
        }
        for (n,end) in sides {
            let band = CitySurvey.cut(inner,normal:-n,offset:-end,street:-1)
            if band.count>=3 { result.append(band) }
            inner = CitySurvey.cut(inner,normal:n,offset:end,street:-1)
        }
        return result
    }

    /// Validate as small parcels first. Carry a plane back up only when
    /// every split was accepted and both halves are strictly coplanar.
    static func drape(_ poly: CitySurvey.Polygon, ground: (Point)->Double, blocked: (Point)->Bool,
                      draw: (Point,Point,Point,Point,Double,Point)->Void) {
        typealias Plane = SIMD3<Double> // tile-local gradient and y-intercept
        func paint(_ poly: CitySurvey.Polygon, _ plane: Plane) {
            let base = poly[0].p, slope = Point(plane.x,plane.y)
            let h = plane.z+simd_dot(base,slope)+0.08
            for i in stride(from:1,to:poly.count-1,by:2) {
                draw(base,poly[i].p-base,poly[i+1].p-base,poly[min(i+2,poly.count-1)].p-base,h,slope)
            }
        }
        func visit(_ poly: CitySurvey.Polygon) -> Plane? {
            guard poly.count>=3 else { return nil }
            let base = poly[0].p
            var far = base, center = Point.zero
            for v in poly {
                center += v.p
                if simd_distance_squared(base,v.p)>simd_distance_squared(base,far) { far = v.p }
            }
            center /= Double(poly.count)
            let run = simd_distance(base,far)
            guard run>0.04 else { return nil }
            func split(_ mayMerge:Bool) -> Plane? {
                guard run>3 else { return nil }
                let n = (far-base)/run, mid = simd_dot((base+far)/2,n)
                let left = CitySurvey.cut(poly,normal:-n,offset:-mid,street:-1)
                let right = CitySurvey.cut(poly,normal:n,offset:mid,street:-1)
                let a = visit(left), b = visit(right)
                if mayMerge, let a, let b, simd_distance(a,b)<1e-7 { return a }
                if let a { paint(left,a) }
                if let b { paint(right,b) }
                return nil
            }
            if run>21 { return split(true) }
            let level = ground(center)
            let slope = Point(ground(center+Point(0.5,0))-ground(center-Point(0.5,0)),
                              ground(center+Point(0,0.5))-ground(center-Point(0,0.5)))
            var deviation = 0.0
            func valid(_ p:Point) -> Bool {
                let height = ground(p)
                let d = abs(height-level-simd_dot(p-center,slope))
                deviation = max(deviation,d)
                return height>0.5 && d<0.05 && !blocked(p)
            }
            if simd_length(slope)>0.07 || !valid(center) || !poly.allSatisfy({valid($0.p)}) {
                return split(false)
            }
            let plane = Plane(slope.x,slope.y,level-simd_dot(center,slope))
            if deviation<0.00001 { return plane }
            paint(poly,plane)
            return nil
        }
        if let plane = visit(poly) { paint(poly,plane) }
    }
}
