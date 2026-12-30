import Foundation

// Material numbers are shared with World.metal. Resolve them at emission
// so paint, survey, wheel support and lighting retain their original data.
enum AirportGround: Int {
    case concrete = 80, asphalt, taxi, runway, grass, paint, stand, shoulder, verge
}

extension SiteModel.Part {
    var airportMaterial: Int {
        if kind == 4 && (mesh == "shoreLeft" || mesh == "shoreRight" || mesh == "surface") {
            return (color == 0x93925c ? AirportGround.verge : .grass).rawValue
        }
        guard mesh == "surface", kind == 6, y < 1 else { return kind }
        let finish: AirportGround
        switch color {
        case 0x999993, 0x959892, 0x959990, 0xa1a19b, 0x939691, 0xa1a29e, 0x999c9b, 0xa3a49d:
            finish = .concrete
        case 0x626564, 0x696e6d, 0x868984, 0x838887:
            finish = .taxi
        case 0x44494a:
            // Crosswind slabs can be cut into pieces at intersections.
            // Only uninterrupted runways have two real thresholds.
            finish = y >= 0.47 && depth >= 45 && yaw == 0 ? .runway : .asphalt
        case 0x707070, 0x898984, 0x858985:
            finish = .shoulder
        case 0xffc548, 0xe4bb62, 0xf2f1e3, 0xb95035:
            finish = .paint
        default:
            return kind
        }
        return finish.rawValue
    }
}

extension Airfield {
    func dressGround(_ network: AirportNetwork) {
        model.airfield = true
        // One local wear patch per passenger stand. Its axis points aft
        // from the nose stop. Keep every stripe and stop bar on top.
        for stand in network.stands where stand.isContact {
            let length = stand.isHeavy ? 82.0 : 48
            let u = stand.outward
            pad(stand.nose + u*(length/2-5),length,stand.isHeavy ? 48:29,slab,
                0.265,atan2(u.y,u.x),AirportGround.stand.rawValue,1)
        }
    }
}
