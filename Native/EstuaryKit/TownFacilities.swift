import simd

extension SettlementProfile {
    /// A busy village crossroads can score like a city centre in the
    /// local jobs field. Use population to distinguish the two before
    /// letting large institutions compete for the town's scarce lots.
    func townWeight(_ use:Facility,_ area:Facility.Demand,nearPark:Bool) -> Double {
        let local = CivicDistricts.weight(use,area,corridor:0,nearPark:nearPark)
        switch use {
        case .university,.stadium:
            return scale == .city || scale == .metropolis ? local:0
        case .hospital:
            return population>=15000 ? local:0
        case .hotel:
            return scale == .village || area.jobs<0.48 ? 0:local
        case .garage,.taxiDepot:
            return population>=15000 ? local:0
        case .middle,.high:
            return scale == .village ? 0:local
        case .elementary:
            return local*(2.1-mass)
        case .library,.fire:
            return local*(2.4-mass)
        case .police:
            return scale == .village ? 0:local
        case .parking:
            return local*intensity
        default: return local
        }
    }
}

/// Estimate adjoining lots before private grants are drawn. A block on
/// the opposite bank or across an expressway cannot supply local frontage.
struct TownFrontages {
    struct Context {
        var homes = 0.0, shops = 0.0

        func lowRise(_ use:Facility,_ profile:SettlementProfile,activity:Double) -> Bool {
            switch use {
            case .hotel: return profile.limit<16 || activity<0.67 || shops<105
            case .hospital: return profile.limit<10 || activity<0.48 || shops<70
            default: return false
            }
        }
    }

    private struct Side {
        let face:Int
        let homes, shops:Double
    }
    private var sides = [Int:[Side]]()

    init(_ faces:[StreetFace], parks:Set<Int>, yard:Point?,
         demand:(Int,Point)->(cover:Double,activity:Double)) {
        for (i,face) in faces.enumerated() where !parks.contains(i) && face.area>700 {
            if let yard, simd_distance_squared(face.center,yard)<153*153 { continue }
            let (cover,activity) = demand(i,face.center)
            guard cover>0.20 else { continue }
            for (id,e) in zip(face.indices,face.sides) where e.form.tier.frontage {
                let run = min(140,simd_distance(e.a,e.b))-18
                guard run>=9 else { continue }
                let shop = fade(0.24,0.75,activity)*(e.form.tier == .collector ? 1:0.65)
                sides[id,default:[]].append(Side(face:i,homes:run*cover*(1-shop),shops:run*cover*shop))
            }
        }
    }

    func context(_ face:StreetFace,index:Int) -> Context {
        var result = Context()
        for edge in face.indices {
            for side in sides[edge] ?? [] where side.face != index {
                result.homes += side.homes
                result.shops += side.shops
            }
        }
        return result
    }
}
