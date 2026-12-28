import simd

/// Towns and metropolitan districts use the same kit, but a university
/// draws from a much wider area than a primary school or a corner library.
struct CivicDistricts {
    struct Bid {
        let block: Int
        let site: FacilitySite
        let score: Double
    }
    typealias Cell = SIMD2<Int>
    private static func cell(_ p:Point) -> Cell {
        Cell(Int(floor(p.x/500)),Int(floor(p.y/500)))
    }

    /// Sites compete first for the scarce regional programmes. Neighbouring
    /// blocks can then offer complementary uses along the same streets.
    var frontage = CivicFrontage()
    private var sites = [Cell:[FacilitySite]]()
    private var centres = [Facility:[Point]]()
    private(set) var blocks = [Int:FacilitySite]()

    /// Scale the existing physical eligibility weights. A large level plot
    /// alone cannot sustain a campus or a stadium in the outer subdivisions.
    static func weight(_ use:Facility, _ area:Facility.Demand, corridor:Double, nearPark:Bool) -> Double {
        let walk = area.transit, busy = max(walk,area.jobs), density = area.density
        let central = max(busy,corridor*density)
        let families = max(0,density-0.75*area.jobs)
        switch use {
        case .university:
            return density>0.45 && central>0.30 && (area.collector || walk>0.45) ? 0.7+walk:0
        case .hospital:
            return area.collector && density>0.36 && central>0.16 ? 2.5+central:0
        case .hotel:
            return (area.collector || busy>0.42) ? 2.6+3*walk+area.jobs:0
        case .stadium: return area.collector && central>0.39 ? 0.19+walk*0.3:0
        case .high: return families>0.24 && (area.collector || nearPark) ? 0.55:0
        case .middle: return families>0.21 ? 0.76:0
        case .elementary: return families>0.16 ? (nearPark ? 3.2:1.85):0
        case .playground,.pool: return nearPark ? 0.6:1.65
        case .library: return nearPark ? 2.5:1.25
        case .cemetery: return 0.15
        case .powerPlant: return 0.22
        case .dataCenter: return 0.55
        case .police,.fire: return area.collector ? 1.65:0.65
        case .parking,.garage: return 0.68
        default: return 1
        }
    }

    static func spacing(_ use:Facility) -> Double {
        switch use {
        case .university: return 5600
        case .powerPlant: return 6400
        case .stadium: return 4700
        case .hospital: return 2240
        case .cemetery,.dataCenter,.busDepot: return 2500
        case .high,.police: return 1920
        case .middle,.fire,.taxiDepot: return 1390
        case .library,.baseball: return 1120
        case .elementary: return 1030
        case .pool: return 930
        case .hotel: return 465
        default: return 410
        }
    }

    private static func priority(_ use:Facility) -> Int {
        switch use {
        case .hospital,.university,.stadium,.powerPlant: return 2
        case .high,.middle,.elementary,.hotel,.police,.fire: return 1
        default: return 0
        }
    }

    init(_ candidates:[Bid], existing:[FacilitySite] = []) {
        for site in existing { insert(site) }
        // Stable physical tie breaks avoid depending on dictionary order.
        let ranked = candidates.sorted { a,b in
            let x = Self.priority(a.site.use), y = Self.priority(b.site.use)
            if x != y { return x>y }
            if a.score != b.score { return a.score>b.score }
            let p = a.site.pad.center, q = b.site.pad.center
            return p.x != q.x ? p.x<q.x:p.y<q.y
        }
        for bid in ranked {
            let site = bid.site, p = site.pad.center, use = site.use
            let spacing = Self.spacing(use)
            if centres[use]?.contains(where:{ simd_distance_squared(p,$0)<spacing*spacing }) == true { continue }
            let key = Self.cell(p)
            var open = true
            for x in -1...1 { for y in -1...1 {
                guard let near = sites[key &+ Cell(x,y)] else { continue }
                for other in near {
                    let d = simd_distance_squared(p,other.pad.center)
                    // Leave room for ordinary buildings between public sites.
                    // Some neighbours share a catchment across one block.
                    let gap:Double
                    switch (use,other.use) {
                    case (.library,.university),(.garage,.hospital),(.hotel,.hospital),
                         (.hotel,.university),(.parking,.stadium),(.pool,.high),(.baseball,.high):
                        gap = 160
                    case (.elementary,.middle),(.elementary,.high),(.middle,.elementary),
                         (.middle,.high),(.high,.elementary),(.high,.middle):
                        gap = 460
                    default:
                        gap = Self.priority(use)==2 ? 480:325
                    }
                    if d<gap*gap { open = false; break }
                }
            } }
            guard open else { continue }
            insert(site)
            blocks[bid.block] = site
        }
    }

    /// The replacement must also preserve the spacing of the final
    /// neighbours, including other car parks repositioned earlier.
    mutating func moveParking(in id:Int,to moved:FacilitySite) {
        guard let old = blocks[id],old.use == .parking,moved.use == .parking else { return }
        let p = moved.pad.center, key = Self.cell(p)
        for x in -1...1 { for y in -1...1 {
            for other in sites[key &+ Cell(x,y)] ?? [] where other.pad.center != old.pad.center {
                let gap = other.use == .parking ? Self.spacing(.parking):other.use == .stadium ? 160:325
                if simd_distance_squared(p,other.pad.center)<gap*gap { return }
            }
        } }
        sites[Self.cell(old.pad.center)]?.removeAll { $0.use == .parking && $0.pad.center==old.pad.center }
        centres[.parking]?.removeAll { $0==old.pad.center }
        insert(moved)
        blocks[id] = moved
    }

    private mutating func insert(_ site:FacilitySite) {
        let p = site.pad.center
        centres[site.use,default:[]].append(p)
        sites[Self.cell(p),default:[]].append(site)
    }

    /// Apply only to adjacent occupied blocks. School streets attract
    /// family housing. A campus or hospital sustains flats and local shops.
    func influence(_ p:Point) -> (homes:Double,services:Double) {
        var homes = 0.0, services = 0.0
        let key = Self.cell(p)
        for x in -1...1 { for y in -1...1 {
            guard let near = sites[key &+ Cell(x,y)] else { continue }
            for site in near {
                let distance = simd_distance(p,site.pad.center)
                switch site.use {
                case .university,.hospital:
                    services = max(services,(site.lowRise ? 0.52:1)*fade(495,100,distance))
                case .hotel,.library:
                    services = max(services,(site.lowRise ? 0.19:0.55)*fade(300,60,distance))
                case .elementary,.middle,.high:
                    homes = max(homes,fade(385,85,distance))
                default: break
                }
            }
        } }
        return (homes,services)
    }
}
