/// One specification for the entire apartment, independent of the dimensions
/// of any particular wing. Adjacent buildings often share a finish family.
struct SteppedRoof:Equatable {
    enum Surface:Int,CaseIterable {
        case roof, ledge, terrace
    }

    let cover, stone:Int

    init(street:UInt32, parcel:UInt32, neighborhood:Neighborhood) {
        let local = planKey(.zero,parcel ^ 0x7b71d9d1)
        let common = planKey(.zero,street ^ 0xa3b21e65)
        // Separate the decision to refit a roof from its material.
        // Sharing bits would bias all renovations toward a single finish.
        let refitted = (local >> 12) % 8 < 3
        let light = local & 0x100 != 0
        let slateRow = common%3==0
        let inherited:Int
        switch neighborhood {
        case .oldTown, .garden:
            inherited = slateRow ? 0x77716a:(light ? 0xa69886:0x887d70)
            stone = light ? 0xc4b599:0xafa089
        case .waterfront:
            inherited = common%3==0 ? 0x617b74:(light ? 0x85929b:0x667684)
            stone = light ? 0xc0bcb1:0xa5a8a2
        default:
            switch common%4 {
            case 0: inherited = light ? 0x89939a:0x707c86
            case 1: inherited = light ? 0xaba497:0x8a837b
            default: inherited = light ? 0xb4b3ac:0x82817f
            }
            stone = light ? 0xbeb8ab:0xa5a196
        }
        // One age and material per building. Preserve the local stone
        // even on new metal roofs, so neighbouring ledges still line up.
        if refitted {
            let patina = light ? 0x73958a:0x517a6e
            let zinc = light ? 0x879aa8:0x617789
            let bronze = light ? 0xb39a7d:0x90775f
            let variants:[Int]
            switch neighborhood {
            case .waterfront: variants = [patina,zinc,patina,bronze]
            case .oldTown, .garden:
                // On streets with traditional roofs, weather the zinc toward
                // the block's slate or warm stone. Keep the parcel's age.
                let weathered = slateRow ? (light ? 0x7d8184:0x6f7376)
                                         : (light ? 0x9b9891:0x7b7b78)
                variants = [patina,bronze,bronze,weathered]
            default: variants = [patina,zinc,bronze,patina]
            }
            cover = variants[Int((local >> 16)%4)]
        } else {
            cover = inherited
        }
    }

    /// On facade blocks the second skew component is unused. Negative RGB
    /// distinguishes these roofs from the positive wall colour of hip roofs.
    /// The low two blue bits carry the surface type. All 24 bits are exact.
    func trim(_ original:SIMD2<Float>, _ surface:Surface) -> SIMD2<Float> {
        let rgb = surface == .roof ? cover:stone
        return SIMD2(original.x,-Float((rgb & 0xfffffc) | surface.rawValue))
    }
}
