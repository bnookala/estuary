import simd

/// Tie a secondary approach to a known walk or aisle in the site model.
/// Offsets use the model frame (+X right, entrance at -Z). The survey
/// rotates them into the pad frame before checking the finished street.
struct CivicSideGate {
    let side, fromFront, inset, lift: Double
    var width = 2.2

    static func options(_ site:FacilitySite, model:SiteModel? = nil) -> [CivicSideGate] {
        let w = site.pad.width, d = site.pad.depth
        switch site.use {
        case .parking:
            // Match a real transverse aisle to the side street. Deriving
            // this from the finished markings accounts for the depth of
            // the planted strip taken from the front of the lot.
            let lot = model ?? site.buildingPlan()
            guard lot.parts.contains(where:{ $0.mesh=="surface" && $0.kind==52 &&
                abs($0.width-1.6)<0.001 && abs($0.depth-d)<0.001 }) else { return [] }
            let rows = lot.parts.filter { $0.kind==53 && $0.position.x>0 }
                .sorted { $0.position.y<$1.position.y }
            var aisles = [Double]()
            for (a,b) in zip(rows,rows.dropFirst()) {
                let lo = a.position.y+a.depth/2, hi = b.position.y-b.depth/2
                if hi-lo>=5.99 { aisles.append((lo+hi)/2) }
            }
            return aisles.sorted { abs($0)<abs($1) }.flatMap { z in
                [-1.0,1].map { Self(side:$0,fromFront:d/2+z,inset:1.61,lift:0.12) }
            }
        case .hospital:
            return hospitalAisles(model ?? site.buildingPlan())
        case .elementary, .middle, .high:
            // The SchoolModel forecourt runs to within two metres of the
            // side boundary, between the bus loop and the fenced play yard.
            // Facility.model replaces the ends of wider sites with wings.
            let strip = (w-120)/2
            if strip<9 {
                let entry = (w>=58 && d>=52) ? 17.0:7.5
                return [-1.0,1].map { Self(side:$0,fromFront:entry-1.6,inset:2.1,lift:0.13) }
            }
            // Enter the first transverse visitor aisle, clear of parked
            // vehicles, the six-metre driveway and the rear planting bed.
            guard strip>=18 else { return [] }
            let length = min(32,d-9)
            let band = length/Double(max(1,Int(length/16)))
            let lift = strip-4>=30 && length>=18 ? 0.12:0.07
            return [Self(side:1,fromFront:7+band/2,inset:2.3,lift:lift)]
        case .university:
            // Follow the public crosswalk at the ends of the teaching
            // ranges. Only extend the residence side, away from the drive.
            guard site.streetFloors>0 else { return [] }
            let key = planKey(site.pad.center,site.pad.seed ^ 0x73c94f1a)
            let side = key & 8 == 0 ? 1.0:-1.0
            let spare = w/2-min(w*0.25,33)-min(16,w*0.14)-5
            let inset = spare>=18 ? 2+spare/2:spare+3
            return [Self(side:side,fromFront:1.4,inset:inset+0.1,lift:0.11)]
        default: return []
        }
    }

    /// Intersect the visitor lot from its central lane to the outer edge.
    /// The assembled model already knows whether a parking deck fits below
    /// the local roof line. Its columns replace the rows of surface bays.
    private static func hospitalAisles(_ model:SiteModel) -> [Self] {
        let edge = model.width/2-3
        guard let lot = model.parts.first(where: {
            $0.mesh=="surface" && $0.kind==6 && $0.depth>=16 &&
            abs($0.position.x+$0.width/2-edge)<0.01
        }) else { return [] }
        let center = lot.position.y, end = center+lot.depth/2
        var start = center-lot.depth/2, lift = lot.y+0.01
        var blocked = [(Double,Double)]()
        for p in model.parts where p.y<2.4 && p.position.x+p.extent.x>lot.position.x {
            if p.mesh=="surface" && p.kind != 53 {
                if p.kind==52 && abs(p.position.x+p.extent.x-edge)<0.01 { lift = p.y+0.01 }
                continue
            }
            blocked.append((p.position.y-p.extent.y,p.position.y+p.extent.y))
        }
        blocked.sort { $0.0<$1.0 }
        var gates = [Self]()
        for (lo,hi) in blocked+[(end,end)] {
            let stop = min(lo,end)
            if stop-start>=3.0 {
                gates.append(Self(side:1,fromFront:model.depth/2+(start+stop)/2,
                                  inset:3.1,lift:lift,width:2.6))
            }
            start = max(start,hi)
            if start>=end { break }
        }
        return gates.sorted {
            abs($0.fromFront-model.depth/2-center)<abs($1.fromFront-model.depth/2-center)
        }
    }
}
