import Foundation

enum BuildingUse: String, CaseIterable {
    case apartment = "Apartments", townhouse = "Townhouse", house = "Single-family home"
    case shop = "Shop with flats", office = "Office", hotel = "Hotel"
    case school = "School", library = "Library", university = "University"
    case civic = "Civic hall", hospital = "Hospital", fire = "Fire station", police = "Police station"
    case workshop = "Workshop"
}

enum Neighborhood: String, CaseIterable {
    case residential = "Residential", oldTown = "Old town", downtown = "Downtown"
    case waterfront = "Waterfront", industrial = "Industrial", garden = "Garden suburb"

    static func district(industry:Bool, jobs:Double, density:Double, historic:Bool, coastal:Bool) -> Self {
        if industry { return .industrial }
        if historic && jobs<0.64 { return .oldTown }
        if coastal { return .waterfront }
        if jobs>0.52 { return .downtown }
        return density<0.38 ? .garden:.residential
    }

    fileprivate var palette: [FacadeColor] {
        switch self {
        case .residential: return [.cream,.sand,.sage,.clay,.chalk,.honey]
        case .garden: return [.sage,.blue,.chalk,.cream,.honey,.clay]
        case .oldTown: return [.russet,.clay,.sand,.cream,.honey]
        case .downtown: return [.chalk,.graphite,.blue,.sand,.pewter]
        case .waterfront: return [.chalk,.blue,.sage,.cream,.clay]
        case .industrial: return [.russet,.pewter,.graphite,.sand,.blue]
        }
    }
}

// Case order is the compact instance format shared with World.metal.
enum FacadeMaterial: String, CaseIterable {
    case brick = "Brick", stucco = "Stucco", siding = "Clapboard"
    case stone = "Stone", panel = "Metal panels", glass = "Curtain wall"
}
enum WindowStyle: String, CaseIterable {
    case sash = "Sash", paired = "Paired", ribbon = "Ribbon"
    case grid = "Grid", tall = "Tall", punched = "Recessed"
}
enum BalconyStyle: String, CaseIterable {
    case none = "None", juliet = "Juliet", projecting = "Projecting", continuous = "Continuous"
}
enum EntranceStyle: String, CaseIterable {
    case plain = "Simple door", porch = "Porch", canopy = "Canopy"
    case shopfront = "Shopfront", portico = "Portico"
}
enum FacadeAccent: String, CaseIterable {
    case none = "None", shutters = "Shutters", trim = "Window trim", awnings = "Awnings"
}
enum FacadeColor: String, CaseIterable {
    case chalk = "Chalk", cream = "Ivory", sand = "Sand", honey = "Ochre"
    case clay = "Terracotta", russet = "Russet", sage = "Sage", blue = "Harbor blue"
    case pewter = "Pewter", graphite = "Graphite"
    var rgb: Int {
        switch self {
        case .chalk: return 0xe6e6dc
        case .cream: return 0xebdaba
        case .sand: return 0xcdb594
        case .honey: return 0xd49d5b
        case .clay: return 0xbb7356
        case .russet: return 0x974f3e
        case .sage: return 0x8eab95
        case .blue: return 0x668da0
        case .pewter: return 0x97a5a5
        case .graphite: return 0x515f69
        }
    }
}

struct FacadeOverrides: Equatable {
    var material: FacadeMaterial?
    var color: FacadeColor?
    var windows: WindowStyle?
    var balconies: BalconyStyle?
    var entrance: EntranceStyle?
    var accent: FacadeAccent?
    var roof: RoofForm?
}

struct FacadeStyle: Equatable {
    let seed: UInt32
    let material: FacadeMaterial
    let color: FacadeColor
    let windows: WindowStyle
    let balconies: BalconyStyle
    let entrance: EntranceStyle
    let accent: FacadeAccent
    let roof: RoofForm

    var darkTrim: Bool { color != .graphite && color != .russet && (seed & 4 != 0 || material == .glass) }
    var trim: Int { darkTrim ? 0x354853:0xf3e7cf }
    var roofColor: Int {
        switch color {
        case .clay,.russet,.honey: return seed & 1 == 0 ? 0x495e70:0x436f68
        case .blue,.sage,.pewter: return seed & 1 == 0 ? 0x3d5162:0x875644
        default: return [0x587772,0xac553d,0x43566c,0x816353][Int(seed & 3)]
        }
    }

    /// Street identity influences the dominant material and paint, while each
    /// grant has an independent stream. Pinning a component never takes a draw
    /// from the parcel survey, nor changes the other automatic selections.
    static func make(use:BuildingUse, neighborhood n:Neighborhood, seed:UInt32,
                     streetSeed:UInt32? = nil, overrides pin:FacadeOverrides = .init()) -> Self {
        // A saved seed describes one design in each context. Vary the
        // bays and fittings across uses even on the same inherited street.
        let program = UInt32(BuildingUse.allCases.firstIndex(of:use)!)
        let district = UInt32(Neighborhood.allCases.firstIndex(of:n)!)
        let context = seed ^ (program &* 0xd734b941) ^ (district &* 0x97ca58dd)
        let key = planKey(.zero,context ^ 0x153dc0a9)
        let local = planKey(.zero,context ^ 0x914f2781)
        let family = streetSeed.map { planKey(.zero,$0 ^ 0xd8129feb) } ?? key
        let fabric = key%5<3 ? family:key
        let paint = key%7<3 ? family:local
        func pick<T>(_ choices:[T],_ value:UInt32) -> T { choices[Int(value%UInt32(choices.count))] }
        let old = n == .oldTown, coast = n == .waterfront, urban = n == .downtown
        let industrial = n == .industrial
        let material: FacadeMaterial, windows: WindowStyle, entrance: EntranceStyle
        let roof: RoofForm
        var balconies = BalconyStyle.none, accent = FacadeAccent.none
        let glazing = local>>9, access = key>>8, rail = local>>16, finish = key>>16, cap = key>>24
        switch use {
        case .house,.townhouse:
            material = pick(old ? [.brick,.brick,.stone,.stucco] :
                coast || n == .garden ? [.siding,.stucco,.siding,.brick]:[.brick,.siding,.stucco,.brick],fabric)
            windows = pick(old ? [.sash,.tall,.paired]:[.sash,.paired,.punched,.sash],glazing)
            entrance = pick([.porch,.canopy,.porch,.plain,.portico],access)
            if use == .townhouse && rail%3==0 { balconies = old ? .juliet:.projecting }
            accent = pick([.none,.trim,.shutters,.none,.trim],finish)
            roof = pick(old ? [.mansard,.gable,.hip]:[.hip,.gable,.gable],cap)
        case .apartment,.shop,.hotel:
            material = pick(old ? [.brick,.stone,.stucco,.brick] :
                urban ? [.panel,.stone,.glass,.stucco]:
                industrial ? [.brick,.panel,.brick,.panel]:
                coast ? [.stucco,.glass,.panel,.stucco]:[.brick,.stucco,.panel,.brick,.stucco],fabric)
            windows = pick(old ? [.tall,.paired,.sash]:[.paired,.tall,.punched,.ribbon],glazing)
            entrance = use == .shop ? .shopfront:pick([.canopy,.portico,.canopy,.plain],access)
            balconies = pick(old ? [.juliet,.none,.juliet,.projecting] :
                coast || use == .hotel ? [.projecting,.continuous,.continuous,.juliet] :
                [.projecting,.juliet,.continuous,.none,.projecting],rail)
            accent = pick(old ? [.shutters,.trim,.none,.awnings]:[.none,.awnings,.trim,.none],finish)
            roof = pick(old ? [.mansard,.hip,.gable]:
                urban || use == .hotel ? [.solar,.garden,.monitor]:[.solar,.garden,.mansard,.hip],cap)
        case .office,.hospital:
            material = pick(old ? [.stone,.brick,.panel]:
                industrial ? [.panel,.brick,.panel,.glass]:[.glass,.panel,.glass,.stone],fabric)
            windows = pick([.ribbon,.grid,.paired,.ribbon],glazing)
            entrance = use == .hospital || access%4 != 0 ? .canopy:.portico
            accent = finish%3==0 ? .trim:.none
            roof = pick([.solar,.garden,.monitor],cap)
        case .workshop:
            material = pick(old ? [.brick,.brick,.stone]:[.panel,.panel,.brick,.stucco],fabric)
            windows = pick([.grid,.grid,.ribbon,.punched],glazing)
            entrance = access%2==0 ? .plain:.canopy
            roof = pick([.monitor,.sawtooth,.barrel,.gable],cap)
        case .school,.university,.library,.civic,.fire,.police:
            let hall = use == .library || use == .civic || use == .university
            material = pick(urban ? [.stone,.panel,.glass,.brick]:
                old || hall ? [.stone,.brick,.stone,.stucco]:[.brick,.panel,.stone,.brick],fabric)
            windows = pick(hall ? [.tall,.sash,.grid]:[.paired,.grid,.ribbon],glazing)
            entrance = hall && access%3 != 0 ? .portico:.canopy
            accent = pick([.trim,.none,.trim],finish)
            roof = pick(hall ? [.hip,.mansard,.monitor,.gable]:[.solar,.hip,.barrel],cap)
        }
        let color: FacadeColor
        switch material {
        case .brick: color = pick(old || n == .industrial ? [.russet,.clay,.russet,.sand]:[.clay,.sand,.russet,.honey],paint>>4)
        case .stone: color = pick([.sand,.chalk,.cream,.pewter],paint>>4)
        case .glass: color = pick([.blue,.pewter,.graphite],paint>>4)
        default: color = pick(n.palette,paint>>4)
        }
        return Self(seed:seed,material:pin.material ?? material,color:pin.color ?? color,
                    windows:pin.windows ?? windows,balconies:pin.balconies ?? balconies,
                    entrance:pin.entrance ?? entrance,accent:pin.accent ?? accent,roof:pin.roof ?? roof)
    }

    /// Use the otherwise unused two plan-skew lanes of rectangular walls.
    /// The marker and payload are exact integers in a Float. Hip residences
    /// already use tint.rgb for their roof, so carry wall RGB separately.
    func encoded(positiveZ:Bool = false, door:Bool = true, rails:Bool = true,
                 hip:Bool = false, solid:Bool = false, upper:Bool = false) -> SIMD2<Float> {
        func index<T:CaseIterable & Equatable>(_ value:T) -> Int where T.AllCases == [T] {
            T.allCases.firstIndex(of:value)!
        }
        var flags = (1<<20) | index(material) | (index(windows)<<3)
        // A recessed upper volume starts its own first shader row. Keep
        // retail glazing and doors on the actual ground floor only.
        flags |= (index(balconies)<<6) | (index(accent)<<11)
        if !upper { flags |= index(entrance)<<8 }
        if positiveZ { flags |= 1<<13 }
        if door && !upper { flags |= 1<<14 }
        if darkTrim { flags |= 1<<15 }
        if rails { flags |= 1<<16 }
        if solid { flags |= 1<<17 }
        return SIMD2(-Float(flags),hip ? Float(color.rgb):0)
    }
}
