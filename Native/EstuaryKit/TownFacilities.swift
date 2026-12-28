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
