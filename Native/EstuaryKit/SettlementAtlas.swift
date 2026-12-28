import Foundation
import simd

/// A survey in world metres. A region owns candidates, not a guaranteed city.
/// All decisions are local to a bounded neighbourhood. A flight can start anywhere,
/// discard tiles and return in a different order without rerolling the settlements.
struct SettlementAtlas {
    struct Town: Equatable {
        let template: Int
        let location: Point
        let elevation: Double
        let name: String
        let population: Int
    }

    let center, airport: Point
    let hasAirport: Bool
    let reclamation: AirportReclamation?
    let profile: Int
    let angle, airportAngle, urbanWeight: Double
    let hints: [Point]
    let viableSites: Int
    private let seed: UInt32

    // Independent streams for regional bids, industry, aerodromes and individual
    // tiles. Consuming an extra random number for a village cannot alter its neighbours.
    private struct Stream {
        var state: UInt64

        init(_ seed: UInt32, _ p: Point, _ salt: UInt64) {
            state = UInt64(seed) ^ salt
            state ^= UInt64(bitPattern: Int64(p.x)) &* 0xd6e8_feb8_6659_fd93
            state ^= UInt64(bitPattern: Int64(p.y)) &* 0xa076_1d64_78bd_642f
        }

        mutating func unit() -> Double {
            state &+= 0x9e37_79b9_7f4a_7c15
            var z = state
            z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
            z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
            z ^= z >> 31
            return Double(z >> 11) / 9_007_199_254_740_992
        }

        mutating func offset(_ half: Double) -> Point {
            Point(unit() - 0.5, unit() - 0.5) * (2 * half)
        }
    }

    private static func origin(_ p: Point, _ span: Double) -> Point {
        Point(floor(p.x / span + 0.5), floor(p.y / span + 0.5)) * span
    }

    private static func extent(_ p: Point) -> Double { max(abs(p.x), abs(p.y)) }

    private struct Site {
        let p: Point
        let land: WorldGeography.Sample
        let score, slope, axis: Double

        init?(_ p: Point, _ world: WorldGeography, radius: Double, ceiling: Double, chance: Double) {
            let land = world.sample(p)
            guard land.level >= 5, land.level < ceiling else { return nil }
            let e = Point(radius, 0)
            let s = Point(0, radius)
            let a = world.height(p + e)
            let b = world.height(p - e)
            let c = world.height(p + s)
            let d = world.height(p - s)
            let low = min(a, b, c, d)
            let high = max(a, b, c, d)
            let grade = max(high - land.level, land.level - low) / radius
            guard low > 0, grade < 0.07 else { return nil }
            self.p = p
            self.land = land
            slope = grade
            // The long axis runs along a contour. A plain has no preferred direction.
            axis = grade > 0.005 ? atan2(a - b, d - c) : chance * 2 * .pi
            let trade = max(land.waterAccess, land.river)
            let resources = max(land.fertility, land.minerals * 0.82)
            score =
                0.43 * land.suitability + 0.17 * trade + 0.17 * resources
                + 0.13 * (1 - grade / 0.07) + 0.10 * chance
        }
    }

    private struct Bid {
        let site: Site
        let rank: Double
        let count: Int
    }

    private static func bid(_ seed: UInt32, _ origin: Point, _ world: WorldGeography) -> Bid? {
        var rng = Stream(seed, origin, 0x8ec2_a2fe_475c_62d8)
        var best: Site?
        var count = 0
        for _ in 0..<40 {
            let p = origin + rng.offset(47_000)
            guard let site = Site(p, world, radius: 420, ceiling: 355, chance: rng.unit()) else { continue }
            count += 1
            if site.score > (best?.score ?? 0) { best = site }
        }
        guard let best else { return nil }
        // A rich hinterland can support more people than a single shelf of land.
        // Historical fortune lets two similar river basins develop differently.
        let capacity = min(1, Double(count) / 23)
        let rank = 0.43 * best.score + 0.15 * capacity + 0.42 * rng.unit()
        return Bid(site: best, rank: rank, count: count)
    }

    init(seed: UInt32, around position: Point) {
        self.seed = seed
        let base = Self.origin(position, MetroScale.span)
        let world = WorldGeography(seed: seed)
        var rng = Stream(seed, base, 0xc15a_5b40_49fe_3129)
        let bid = Self.bid(seed, base, world)
        viableSites = bid?.count ?? 0
        let core = bid?.site.p ?? (base + rng.offset(47_000))
        center = core
        let axis = (bid?.site.axis ?? 0) + (rng.unit() - 0.5) * 0.45
        angle = axis
        var demand = bid?.rank ?? 0
        // Thin rival capitals using their original bids. Never recursively ask
        // for another atlas, so results agree across a cold tile boundary.
        if let bid, demand >= 0.49 {
            for j in -1...1 {
                for i in -1...1 where i != 0 || j != 0 {
                    let other = base + Point(Double(i), Double(j)) * MetroScale.span
                    if Self.extent(other - core) > 189_000 { continue }
                    guard let rival = Self.bid(seed, other, world), rival.rank > bid.rank else { continue }
                    let distance = simd_distance(rival.site.p, core)
                    demand -= 0.29 * fade(142_000, 82_000, distance)
                }
            }
        }
        let weight = demand < 0.49 ? 0.0 : demand < 0.60 ? 0.12 : demand < 0.74 ? 0.40 : 1.0
        urbanWeight = weight

        // Density and aspect priors only. Never copy a reference city's node positions.
        let options: [Int]
        if let site = bid?.site, site.land.coast > 0.3 {
            options = site.slope > 0.015 ? [2, 3, 6] : [2, 3, 4, 5, 6, 7, 8]
        } else if let site = bid?.site, site.land.arid > 0.45 {
            options = [1, 1, 7]
        } else if let site = bid?.site, site.land.waterAccess > 0.45 {
            options = [0, 3, 4, 5, 7, 8]
        } else {
            options = [0, 1, 3, 5, 7]
        }
        profile = options[Int(rng.unit() * Double(options.count))]
        let field = weight >= 0.4 ? Self.airfield(seed, world, base, core, axis, weight) : nil
        hasAirport = field != nil
        airport = field?.p ?? Point(repeating: 1e15)
        airportAngle = field?.axis ?? axis
        reclamation = field?.reclamation
        hints = Self.centers(seed, world, base, core, airport, weight)
    }

    private static func airfield(
        _ seed: UInt32, _ world: WorldGeography, _ base: Point, _ core: Point, _ axis: Double,
        _ demand: Double
    ) -> (p: Point, axis: Double, reclamation: AirportReclamation?)? {
        var rng = Stream(seed, base, 0x5534_8dd1_daaf_2d6d)
        var best = Double.infinity
        var choice: (Point, Double)?
        var available = 0
        for _ in 0..<54 {
            let theta = rng.unit() * 2 * Double.pi
            let distance = 8500 + rng.unit() * 17_000
            let p = core + Point(cos(theta), sin(theta)) * distance
            guard extent(p - base) < 68_000,
                extent(p - origin(p, CruiseColumn.width)) < 12_500
            else { continue }
            let h = world.height(p)
            guard h > 5, h < 310 else { continue }
            let yaw = axis + (rng.unit() - 0.5) * .pi
            let along = Point(cos(yaw), sin(yaw)) * 2260
            let across = Point(-sin(yaw), cos(yaw)) * 1170
            var relief = 0.0
            for offset in [
                along, -along, across, -across, along + across, along - across, across - along,
                -along - across,
            ] {
                let z = world.height(p + offset)
                if z < 1 {
                    relief = .infinity
                    break
                }
                relief = max(relief, abs(z - h))
            }
            let cost = relief + distance / 1400
            if relief < 42 { available += 1 }
            if relief < 42 && cost < best {
                best = cost
                choice = (p, yaw)
            }
        }
        // A constrained valley and a heavily developed metropolitan shore
        // both raise the opportunity cost of a large, level parcel.
        let pressure = (demand == 1 ? 12.0 : 0) + 10 * fade(10, 0, Double(available))
        if best + pressure > 23,
           let island = AirportReclamation.survey(world, core: core, base: base, axis: axis,
                                                  budget: best + pressure) {
            return (island.center, island.angle, island.project)
        }
        return choice.map { ($0.0, $0.1, nil) }
    }

    private static func centers(
        _ seed: UInt32, _ world: WorldGeography, _ base: Point, _ core: Point, _ airport: Point,
        _ weight: Double
    ) -> [Point] {
        guard weight > 0 else { return [] }
        var rng = Stream(seed, base, 0x8f48_6cea_5036_9119)
        let count = weight == 1 ? 6 + Int(6 * rng.unit()) : weight > 0.2 ? 4 : 2
        let reach = weight == 1 ? 48_000.0 : weight > 0.2 ? 24_000.0 : 9600.0
        var result = [Point]()
        for i in 0..<count {
            var best = -Double.infinity
            var choice: Point?
            for _ in 0..<12 {
                let theta = rng.unit() * 2 * Double.pi
                let distance = 3750 + reach * (0.25 + 0.75 * Double(i) / Double(count)) * rng.unit()
                let p = core + Point(cos(theta), sin(theta)) * distance
                guard extent(p - base) < 67_000, simd_distance(p, airport) > 4900,
                    !result.contains(where: { simd_distance($0, p) < 4300 }),
                    let site = Site(p, world, radius: 300, ceiling: 355, chance: rng.unit())
                else { continue }
                let attraction =
                    i < 2 ? site.land.waterAccess : i < 4 ? site.land.minerals : distance / reach
                let score = site.score + 0.26 * attraction
                if score > best {
                    best = score
                    choice = p
                }
            }
            if let choice { result.append(choice) }
        }
        return result
    }

    func towns(around position: Point, revision: Int = 0, basins: Hydrology? = nil) -> [Town] {
        guard revision >= 0 && revision < 3 else { return [] }
        let tile = Self.origin(position, CruiseColumn.width)
        let world = WorldGeography(seed: seed)
        var rng = Stream(seed, tile, 0x126e_5cfd_0053_19a2)
        let roll = rng.unit()
        let second = rng.unit()
        rng.state &+= UInt64(revision) &* 0x3b9a_2ace_5638_8357
        var sites = [Site]()
        func survey(_ count: Int,avoiding pools: Hydrology? = nil) {
            for _ in 0..<count {
                let p = tile + rng.offset(10_500)
                guard simd_distance(p, airport) > 7700,
                    urbanWeight == 0 || simd_distance(p, center) > 6800,
                    !hints.contains(where: { simd_distance(p, $0) < 3200 }),
                    let site = Site(p, world, radius: 850, ceiling: 760, chance: rng.unit()),
                    pools?.canSettle(p,world:world) != false
                else { continue }
                sites.append(site)
            }
            sites.sort { $0.score > $1.score }
        }
        survey(24)
        guard let best = sites.first else { return [] }
        let market = urbanWeight * fade(78_000, 10_000, simd_distance(center, best.p))
        let chance =
            (0.27 + 0.69 * best.score + 0.25 * market)
            * (urbanWeight == 0 ? 0.28 : 1.0) * min(1, Double(sites.count) / 8)
        guard roll < chance else { return [] }
        let count = revision < 2 && second < 0.55 * chance ? 2 : 1
        // Keep the original demand roll and border commitments. If the
        // drainage survey flooded a proposed site, rank the remaining
        // dry ground and extend the search only when the shortlist runs out.
        if let basins {
            sites.removeAll { !basins.canSettle($0.p,world:world) }
            if sites.count<count { survey(64,avoiding:basins) }
        }
        var towns = [Town]()
        for site in sites {
            if let first = towns.first,
                abs(first.location.x - site.p.x) < 5400 || simd_distance(first.location, site.p) < 9600
            {
                continue
            }
            let families = Self.families(site)
            guard let template = families.first(where: { $0 != towns.first?.template }) else { continue }
            let population = Int(500 * pow(43, rng.unit()) * (0.52 + site.score + market))
            let name = Self.name(template, &rng)
            towns.append(
                Town(
                    template: template, location: site.p, elevation: site.land.level,
                    name: name, population: population))
            if towns.count == count { break }
        }
        return towns.sorted { $0.location.x < $1.location.x }
    }

    // Indices identify a street and building grammar in the asset directory.
    // Neither authored position, elevation nor population is carried over.
    private static func families(_ site: Site) -> [Int] {
        let land = site.land
        if land.snow > 0.55 { return [4, 6] }
        if land.coast > 0.35 {
            if land.wetland > 0.38 || land.river > 0.25 { return [9, 8] }
            return site.slope < 0.014 ? [10, 9] : [12, 6]
        }
        if land.arid > 0.45 { return [3, 2] }
        if land.wetland > 0.42 { return [8, 7] }
        if land.level > 310 { return [5, 6] }
        if land.river > 0.3 { return [7, 2] }
        if site.slope > 0.024 || land.hills > 0.42 { return [6, 2] }
        return land.waterAccess > 0.35 ? [2, 7] : [1, 2]
    }

    private static func name(_ template: Int, _ rng: inout Stream) -> String {
        let roots = [
            "Alder", "Bell", "Bram", "Crow", "Dun", "Elm", "Fair", "Fen", "Fox",
            "Glen", "Hart", "High", "Kings", "Lark", "Long", "Mar", "Mill", "New",
            "North", "Oak", "Otter", "Red", "Rose", "South", "Stone", "West", "White", "Wood",
        ]
        let suffixes = [
            "", "field", "mere", " Wells", " Peak", " Pass", "hill",
            "ford", " Marsh", "mouth", " Sands", "", " Head",
        ]
        let root = roots[Int(rng.unit() * Double(roots.count))]
        return root + suffixes[template]
    }
}
