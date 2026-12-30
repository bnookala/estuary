import Foundation

// Material numbers are shared with World.metal. Resolve them at emission
// so paint, survey, wheel support and lighting retain their original data.
enum AirportGround: Int {
    case concrete = 80, asphalt, taxi, runway, grass, paint, stand, shoulder, verge
}

/// The terrain and the inset grass meshes share one metre grid. Rotate
/// the tile coordinates before subtracting the centre so a change of
/// flight origin cannot move the grain or the mower tracks.
struct AirportTurf {
    static let blend = 20.0...360.0
    var frame = SIMD4<Float>.zero   // rotated centre, runway axis
    var bounds = SIMD4<Float>.zero  // half extents, start and end of blend

    init(_ plan: AirportPlan? = nil) {
        guard let plan, plan.shoreline == nil else { return }
        let c = cos(plan.yaw), s = sin(plan.yaw), p = plan.center
        frame = SIMD4(Float(p.x*c+p.y*s),Float(p.y*c-p.x*s),Float(c),Float(s))
        bounds = SIMD4(Float(plan.halfSize.x),Float(plan.halfSize.y),
                       Float(Self.blend.lowerBound),Float(Self.blend.upperBound))
    }
}

extension SiteModel.Part {
    var airportMaterial: Int {
        if kind == 4 && (mesh == "shoreLeft" || mesh == "shoreRight" || mesh == "surface") {
            return (color == 0x93925c ? AirportGround.verge : .grass).rawValue
        }
        guard mesh == "surface", kind == 6, y < 1 else { return kind }
        let finish: AirportGround
        switch color {
        case 0x999993, 0x959892, 0x959990, 0xa1a29e, 0x999c9b, 0xa3a49d:
            finish = .concrete
        case 0x626564, 0x696e6d, 0x868984, 0x838887:
            finish = .taxi
        case 0x44494a:
            // Crosswind slabs can be cut into pieces at intersections.
            // Only uninterrupted runways have two real thresholds.
            finish = y >= 0.47 && depth >= 45 && yaw == 0 ? .runway : .asphalt
        case 0x707070, 0x898984, 0x858985:
            finish = .shoulder
        case 0xffc548, 0xe4bb62, 0xf2f1e3, 0xb95035, 0xb75946:
            finish = .paint
        default:
            return kind
        }
        return finish.rawValue
    }

    // These survey widths identify the stand class in AirportNetwork.
    // Use an actual stripe width only on the visible copy of the marking.
    var paintWidth: Double {
        if color == 0xffc548 && (depth == 1.3 || depth == 1.31 || depth == 1.32) { return 0.32 }
        if color == 0xf2f1e3 && depth == 1.2 && y == 0.32 { return 0.35 }
        if color == 0xb95035 && depth == 0.68 { return 0.2 }
        return depth
    }

    /// A lead-in can start on the concrete and finish on a higher taxiway.
    /// Split only its rendered copy at changes in support. Keep clipped
    /// trapezoids intact and never pull an occluded line up onto a runway.
    func paintRuns(on pavement: AirportPavement, emit: (Double,Double,Double) -> Void) {
        let u = axis
        func level(_ t: Double) -> Double {
            guard let h = pavement.height(position+u*t), h < y else { return y }
            return min(y,h+(color == 0xf2f1e3 ? 0.004:0.003))
        }
        // Hold bars and painted direction boards have their own dark
        // backing plate. Preserve its original ordering above the line.
        guard y >= 0.30 && y < 0.45 else {
            emit(0,width,y >= 0.56 ? level(0):y)
            return
        }
        guard wall == .zero, width > 6 else {
            emit(0,width,level(0))
            return
        }
        let count = Int(ceil(width/6))
        let step = width/Double(count)
        var start = -width/2, t = start+step/2, h = level(t)
        for _ in 1..<count {
            t += step
            let next = level(t)
            guard next != h else { continue }
            var lo = t-step, hi = t
            for _ in 0..<10 {
                let mid = (lo+hi)/2
                if level(mid) == h { lo = mid } else { hi = mid }
            }
            let end = (lo+hi)/2
            emit((start+end)/2,end-start,h)
            start = end
            h = next
        }
        emit((start+width/2)/2,width/2-start,h)
    }
}

extension Airfield {
    func dressGround(_ network: AirportNetwork, onTerrain: Bool) {
        // Some branch taxiways and remote bays have a cosmetic top coat
        // above the load-bearing surface. Only paint follows that coat.
        if plan.family.isBranch {
            var visible = model
            for p in model.parts where p.mesh == "surface" {
                switch p.color {
                case 0x696e6d, 0xa1a29e, 0x999c9b, 0xa3a49d:
                    visible.part("surface",p.position.x,p.position.y,p.y,p.width,1,p.depth,slab,6,0,p.yaw)
                default: break
                }
            }
            model.airportPavement = AirportPavement(visible)
        } else {
            model.airportPavement = network.pavement
        }
        // Only a standalone model needs a flat lawn. In the world, the
        // terrain carries the grass through the fence and down the bank.
        // Reclaimed fields always use their exact shoreline meshes.
        if !onTerrain && plan.shoreline == nil {
            model.airportLayers.append(.init(mesh:"surface",position:.zero,y:0.035,width:plan.halfSize.x*2,
                height:1,depth:plan.halfSize.y*2,color:0x829453,kind:AirportGround.grass.rawValue,
                level:0,yaw:0,rise:0))
        }
        // One local wear patch per passenger stand. Its axis points aft
        // from the nose stop. Keep every stripe and stop bar on top.
        for stand in network.stands where stand.isContact {
            let length = stand.isHeavy ? 82.0 : 48
            let u = stand.outward
            guard let deck = network.pavement?.height(stand.nose+u*5) else { continue }
            model.airportLayers.append(.init(mesh:"surface",position:stand.nose + u*(length/2-5),
                y:deck+0.001,width:length,height:1,depth:stand.isHeavy ? 48:29,color:slab,
                kind:AirportGround.stand.rawValue,level:1,yaw:atan2(u.y,u.x),rise:0))
        }
    }
}
