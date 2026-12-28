import simd

/// Where a short cross street cuts the last title at an angle, keep the
/// remaining wedge as a planted strip between the side walls and the curb.
enum CornerGarden {
    static func band(_ lot:CitySurvey.Polygon, row:[StreetCourt.Lot], outward:Point) -> CitySurvey.Polygon {
        // Reserve private side gardens all the way to their title line.
        // Houses across the court measure frontage in the opposite direction.
        guard let end = row.map({ house -> Double in
            let center = simd_dot(house.center,outward)
            let half = house.width/2
            guard !house.urban, let title = house.title else { return center+half }
            let edge = simd_dot(house.axis,outward)>0 ? title.hi : -title.lo
            return center+max(half,edge)
        }).max() else { return [] }
        let beyond = CitySurvey.cut(lot,normal:-outward,offset:-end,street:-1)
        guard beyond.count>=3, let span = beyond.map({simd_dot($0.p,outward)-end}).max(),
              span>=3, span<=36 else { return [] }
        return beyond
    }

    /// A tapered block sometimes has room for just one row. Follow the
    /// stepped backs of the individual houses to the opposite sidewalk.
    /// The side limits come from the same party lines as the passages.
    static func rearBand(_ lot:CitySurvey.Polygon, house:StreetCourt.Lot,
                         span:StreetCourt.Interval) -> CitySurvey.Polygon {
        let u = house.axis, v = house.inward
        let x = simd_dot(house.center,u), back = simd_dot(house.center,v)+house.depth/2+house.loading
        var band = CitySurvey.cut(lot,normal:-v,offset:-back,street:-1)
        band = CitySurvey.cut(band,normal:u,offset:x+span.hi,street:-1)
        band = CitySurvey.cut(band,normal:-u,offset:-x-span.lo,street:-1)
        guard band.count>=3, let reach = band.map({simd_dot($0.p,v)-back}).max(),
              reach>=3, reach<=38 else { return [] }
        return band
    }

    static func emit(_ court:StreetCourt, block:CitySurvey.Block, frontage:HomeFrontage,
                     paving:PavementSetbacks,ground:(Point)->Double,blocked:(Point)->Bool,
                     lawnBlocked:(Point)->Bool,
                     to batch:inout CivicBatch) {
        guard court.lots.count>=2, let row = court.lots.first,
              court.lots.allSatisfy({abs(simd_dot($0.axis,row.axis))>0.999999}),
              court.lots.filter(\.urban).count*2>=court.lots.count else { return }
        var boundary:CitySurvey.Polygon?
        if court.lots.allSatisfy({$0.road==row.road}) {
            let lot = ParkVerge.boundary(block,frontage:frontage)
            boundary = lot
            for a in court.lots where a.urban {
                let rear = rearBand(lot,house:a,span:court.span(a))
                guard rear.count>=3 else { continue }
                let mid = rear.reduce(Point.zero){$0+$1.p}/Double(rear.count)
                let out = a.inward
                guard block.outline.contains(where:{
                    $0.incoming != a.road && frontage.gap($0.incoming,from:mid,inward:-out,width:1.5) != nil
                }) else { continue }
                ParkVerge.drape(rear,ground:ground,blocked:lawnBlocked) { a,b,c,d,h,slope in
                    batch.add("surface",a,h,slope.x,b.x,slope.y,b.y,0x7a9356,39,1,
                              rise:c.y,bank:d.y,trim:SIMD2(Float(d.x),Float(c.x)))
                }
                let tree = mid+a.axis*(Double(a.seed%7)-3)
                guard !blocked(tree), !paving.contains(tree), !court.trees.contains(where:{
                    simd_distance_squared(tree,$0)<50
                }), rear.indices.allSatisfy({ k in
                    let start = rear[k].p, e = rear[(k+1)%rear.count].p-start
                    return simd_dot(tree-start,Point(-e.y,e.x))>=3.6*simd_length(e)
                }) else { continue }
                batch.add("crown",tree,ground(tree)-0.15,Double(a.seed%53),6.8,9.7,6.8,
                          a.seed & 1 == 0 ? 0x51773a:0x658947,9,1)
            }
        }
        for out in [row.axis,-row.axis] {
            let side = Point(-out.y,out.x)
            guard let last = court.lots.max(by:{
                simd_dot($0.center,out)+$0.width/2 < simd_dot($1.center,out)+$1.width/2
            }), last.urban else { continue }
            let wall = last.center+out*last.width/2
            // Confirm an actual cross street within reach of the end wall.
            guard block.outline.contains(where:{ vertex in
                if vertex.incoming==last.road { return false }
                return frontage.gap(vertex.incoming,from:wall,inward:-out,width:1) != nil
            }) else { continue }
            if boundary==nil { boundary = ParkVerge.boundary(block,frontage:frontage) }
            guard let lot = boundary else { continue }
            let strip = band(lot,row:court.lots,outward:out)
            guard strip.count>=3 else { continue }
            let lawn = last.seed & 1 == 0 ? 0x799657:0x749052
            ParkVerge.drape(strip,ground:ground,blocked:lawnBlocked) { a,b,c,d,h,slope in
                batch.add("surface",a,h,slope.x,b.x,slope.y,b.y,lawn,39,1,
                          rise:c.y,bank:d.y,trim:SIMD2(Float(d.x),Float(c.x)))
            }
            let along = strip.map { simd_dot($0.p-wall,side) }
            guard let lo = along.min(), let hi = along.max(), hi-lo>=8 else { continue }
            // Measure the tree setback from the clipped edge as well.
            let setback = strip.map { simd_dot($0.p-wall,out) }.min() ?? 0
            let count = max(1,Int((hi-lo)/11))
            for i in 0..<count {
                let at = lo+(hi-lo)*(Double(i)+0.5)/Double(count)
                let p = wall+side*at+out*(max(0,setback)+4.3)
                guard strip.indices.allSatisfy({ k in
                    let a = strip[k].p, v = strip[(k+1)%strip.count].p-a
                    return simd_dot(p-a,Point(-v.y,v.x))>=3.2*simd_length(v)
                }), !court.trees.contains(where:{simd_distance_squared(p,$0)<36}),
                    [p,p+out*2.8,p-out*2.8,p+side*2.8,p-side*2.8].allSatisfy({
                        !paving.contains($0) && !blocked($0) && ground($0)>0.6 && abs(ground($0)-ground(p))<0.19
                    }) else { continue }
                let seed = planKey(p,last.seed)
                let size = 4.3+Double(seed%16)*0.1
                batch.add("crown",p,ground(p)-0.15,Double(seed%62)*0.1,size,size*1.4,size,
                          seed & 1 == 0 ? 0x4e713b:0x678646,9,1)
            }
        }
    }
}
