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
        let family = local%4 == 0 ? local:common
        let light = local & 0x100 != 0
        switch neighborhood {
        case .oldTown, .garden:
            cover = family%3==0 ? 0x77716a:(light ? 0xa69886:0x887d70)
            stone = light ? 0xc4b599:0xafa089
        case .waterfront:
            cover = family%3==0 ? 0x617b74:(light ? 0x85929b:0x667684)
            stone = light ? 0xc0bcb1:0xa5a8a2
        default:
            switch family%4 {
            case 0: cover = light ? 0x89939a:0x707c86
            case 1: cover = light ? 0xaba497:0x8a837b
            default: cover = light ? 0xb4b3ac:0x82817f
            }
            stone = light ? 0xbeb8ab:0xa5a196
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
