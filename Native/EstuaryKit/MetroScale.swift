import Foundation
import simd

/// Continuous development potential in world metres. A planning region owns
/// 5 × 5 cruise tiles. No sampling result depends on the currently loaded tile.
struct MetroScale {
    static let span = 163_840.0

    struct Sample: Equatable {
        let density: Double  // occupied land
        let jobs: Double  // demand for vertical growth
        let bearing: Double  // local streets, radians east toward south
        let corridor: Double  // proximity to a metropolitan connection
        static let rural = Sample(density: 0, jobs: 0, bearing: 0, corridor: 0)
    }

    /// Areas and densities come from a common built-up land definition.
    /// Shape, axes and nodes are design controls for fictional regions.
    private struct Model {
        let name: String
        let km2, peoplePerKm2, aspect, irregularity, scale: Double
        let offset: Point
        let nodes: [Point]

        init(
            _ name: String, _ area: Double, _ density: Double, _ aspect: Double,
            _ irregularity: Double, _ scale: Double, _ offset: Point, _ nodes: [Point]
        ) {
            self.name = name
            km2 = area
            peoplePerKm2 = density
            self.aspect = aspect
            self.irregularity = irregularity
            self.scale = scale
            self.offset = offset
            self.nodes = nodes
        }
    }

    // Node offsets are kilometres in a rotated frame. The order is important:
    // each later subcentre connects to one of the earlier employment sites.
    private static let models = [
        Model(
            "Chicago", 6532, 1371, 0.81, 0.16, 1.153, Point(-17, 0),
            [
                Point(-22, -7), Point(-27, 19), Point(-6, -26), Point(-14, 33), Point(-43, 4),
                Point(-32, -31),
            ]),
        Model(
            "Los Angeles", 6918, 2253, 1.62, 0.37, 1.086, Point(7, 0),
            [
                Point(-13, -6), Point(17, 9), Point(-24, -16), Point(36, 17), Point(9, 27), Point(51, -2),
                Point(6, -16),
            ]),
        Model(
            "San Francisco Bay", 3634, 1883, 0.72, 0.57, 1.202, Point(9, 5),
            [Point(20, -3), Point(4, 23), Point(11, 36), Point(25, 18), Point(-4, -25), Point(31, -18)]),
        Model(
            "Seattle", 3131, 1278, 0.48, 0.62, 1.196, Point(4, 1),
            [Point(12, -2), Point(5, 20), Point(2, -30), Point(0, 37), Point(18, 12), Point(14, -24)]),
        Model(
            "Tokyo", 8775, 4306, 1.16, 0.69, 1.049, Point(-2, -7),
            [
                Point(-6, 0), Point(4, -7), Point(-14, 21), Point(-24, -4), Point(25, 5), Point(0, -24),
                Point(20, -19), Point(-41, -12), Point(-26, -32), Point(39, -5), Point(-8, 36),
            ]),
        Model(
            "Osaka", 3020, 4939, 1.36, 0.51, 1.037, Point(1, -5),
            [Point(5, -10), Point(-25, -6), Point(21, -18), Point(16, 9), Point(4, 17), Point(-37, -2)]),
        Model(
            "Sydney", 2194, 2204, 1.14, 0.77, 1.109, Point(-9, 1),
            [Point(-15, 1), Point(-23, -10), Point(-28, 9), Point(-3, 17), Point(-3, -15)]),
        Model(
            "Melbourne", 2880, 1635, 1.26, 0.41, 1.09, Point(3, -1),
            [Point(13, 5), Point(23, 19), Point(-17, -5), Point(-4, -20), Point(23, -7), Point(-23, 11)]),
        Model(
            "New York", 11344, 1886, 1.26, 0.49, 1.124, Point(-3, -5),
            [
                Point(2, -5), Point(-15, 2), Point(12, 4), Point(8, -23), Point(-28, -11), Point(29, 1),
                Point(-34, 23), Point(40, -23), Point(-9, -39), Point(55, 7),
            ]),
    ]

    struct Spine {
        let point: Point
        let bearing, influence: Double
        let generation: Int
    }
    struct Link {
        let source, delta: Point
        let inverseLengthSquared, bearing, width2: Double
        let generation: Int
    }
    struct Hub {
        let location: Point
        let generation: Int
        let jobs, reach2, draw: Double
    }
    let atlas: SettlementAtlas?
    private let geography: WorldGeography
    private let regionOrigin: Point
    let profile: Int
    let reference: String
    let targetArea, radius: Double
    let center, airport, axes: Point
    private(set) var centers = [Point]()
    private(set) var hubs = [Hub]()
    let urbanWeight: Double
    let airportAngle, angle: Double
    private let e, s, envelopeOffset: Point
    private let phase, intensity, irregularity: Double
    private(set) var links = [Link]()

    init(seed: UInt32, around position: Point, profile override: Int? = nil, procedural: Bool = false) {
        let ix = Int(floor(position.x / Self.span + 0.5))
        let iz = Int(floor(position.y / Self.span + 0.5))
        let home = ix == 0 && iz == 0
        let origin = Point(Double(ix), Double(iz)) * Self.span
        var state = Self.regionSeed(seed, ix, iz)
        func random() -> Double { Self.next(&state) }
        regionOrigin = origin
        geography = WorldGeography(seed: seed)
        atlas = procedural ? SettlementAtlas(seed: seed, around: origin) : nil
        if let atlas {
            // In a wild world the model contributes only area, aspect ratio
            // and density. The watershed supplies every position and axis.
            let model = Self.models[atlas.profile]
            profile = atlas.profile
            reference = model.name
            targetArea = model.km2
            radius = sqrt(model.km2 / Double.pi) * 1000
            let a = sqrt(model.aspect)
            axes = Point(radius * a, radius / a) * model.scale
            angle = atlas.angle
            e = Point(cos(angle), sin(angle))
            s = Point(-e.y, e.x)
            center = atlas.center
            airport = atlas.airport
            airportAngle = atlas.airportAngle
            urbanWeight = atlas.urbanWeight
            intensity = sqrt(model.peoplePerKm2 / 5000)
            irregularity = model.irregularity
            envelopeOffset = .zero
            phase = random() * 2 * .pi
            if urbanWeight > 0 {
                let growth = RegionalGrowth(metro: self, seed: seed, hints: atlas.hints)
                hubs = growth.hubs
                centers = hubs.map { $0.location }
                links = growth.links
            }
            return
        }
        let index = override ?? (home ? 4 : Int(random() * Double(Self.models.count)))
        let model = Self.models[index]
        let phi = home ? 0 : (random() - 0.5) * 2 * Double.pi
        let u = Point(cos(phi), sin(phi))
        let v = Point(-u.y, u.x)
        let core = home ? origin : origin + Point(random() - 0.5, random() - 0.5) * 10_000
        var airportSite =
            home
            ? Point(-8250, 9250)
            : origin
                + Point((random() - 0.5) * 22000, (random() < 0.5 ? 1 : -1) * (6700 + 4100 * random()))
        if simd_distance(core, airportSite) < 6800 {
            airportSite.y = 2 * origin.y - airportSite.y
        }
        let r = sqrt(model.km2 / Double.pi) * 1000
        let a = sqrt(model.aspect)
        profile = index
        reference = model.name
        targetArea = model.km2
        radius = r
        axes = Point(r * a, r / a) * model.scale
        angle = phi
        e = u
        s = v
        center = core
        airportAngle = home ? -0.27 : phi + (random() - 0.5) * 0.76
        intensity = sqrt(model.peoplePerKm2 / 5000)
        irregularity = model.irregularity
        envelopeOffset = model.offset * 1000
        let coastPhase = random() * 2 * Double.pi
        phase = coastPhase
        // Prefer existing dry terrain over reclaiming a disc in a bay.
        // Keep the central site's alignment stable for the host's first flight.
        func clearance(_ site: Point) -> Double {
            let q = (site - core) * 0.001
            guard simd_length(q) > 6.8 else { return -.infinity }
            return Self.shoreDistance(simd_dot(q, u), simd_dot(q, v), coastPhase, index)
        }
        var dry = clearance(airportSite)
        if dry < 4.8 && !(home && index == 4) {
            for i in 0..<18 {
                let alternate = origin + Point(2500 * Double(i / 2 - 4), i % 2 == 0 ? -9800 : 9800)
                let d = clearance(alternate)
                if d > dry {
                    dry = d
                    airportSite = alternate
                }
                if dry > 5.4 { break }
            }
        }
        airport = airportSite
        urbanWeight = override != nil || home ? 1 : Self.catchment(seed, ix, iz, index)
        let scale = urbanWeight == 1 ? 1 : urbanWeight > 0.2 ? 0.43 : 0.19
        let hints = model.nodes.map { hint in
            let q = (hint + Point(random() - 0.5, random() - 0.5) * 3.2) * scale
            return core + (u * q.x + v * q.y) * 1000
        }
        let growth = RegionalGrowth(metro: self, seed: seed, hints: hints)
        hubs = growth.hubs
        centers = hubs.map { $0.location }
        links = growth.links
    }

    // The first draw selects a region's profile. Neighbours can reproduce
    // that draw without building one another's growth routes.
    private static func regionSeed(_ seed: UInt32, _ x: Int, _ z: Int) -> UInt64 {
        UInt64(seed) ^ (UInt64(bitPattern: Int64(x)) &* 0x9e37_79b9_7f4a_7c15)
            ^ (UInt64(bitPattern: Int64(z)) &* 0xd134_2543_de82_ef95)
    }
    private static func next(_ state: inout UInt64) -> Double {
        state &+= 0x9e37_79b9_7f4a_7c15
        var h = state
        h = (h ^ (h >> 30)) &* 0xbf58_476d_1ce4_e5b9
        h = (h ^ (h >> 27)) &* 0x94d0_49bb_1331_11eb
        return Double((h ^ (h >> 31)) >> 11) / 9_007_199_254_740_992
    }

    /// Preserve one example of every family near the starting flight. Elsewhere
    /// counties compete for the same trade basin, leaving some stretches of
    /// countryside with market villages rather than metropolitan skylines.
    private static func catchment(_ seed: UInt32, _ x: Int, _ z: Int, _ model: Int) -> Double {
        func rank(_ i: Int, _ j: Int, _ salt: UInt64 = 0) -> Double {
            var state = regionSeed(seed, i, j) &+ salt
            return next(&state)
        }
        // Same bounded spiral order used for the host destination menu.
        func prototype() -> Bool {
            if model == 4 { return false }
            for r in 1...min(32, max(1, abs(x), abs(z))) {
                for i in -r...r {
                    for j in -r...r where max(abs(i), abs(j)) == r {
                        if i == x && j == z { return true }
                        if Int(rank(i, j) * Double(models.count)) == model { return false }
                    }
                }
            }
            return false
        }
        if max(abs(x), abs(z)) <= 32 && prototype() { return 1 }
        let salt: UInt64 = 0xb758_0571_e6d7_f453
        let local = rank(x, z, salt)
        let other = max(
            rank(x - 1, z, salt), rank(x + 1, z, salt), rank(x, z - 1, salt), rank(x, z + 1, salt))
        let strength = local - 0.22 * other
        if strength > 0.32 { return 1 }
        return strength > 0.045 ? 0.40 : 0.12
    }

    /// Project onto the most influential old route. The point and bearing use
    /// east/south world metres; generation 0 is the earliest market connection.
    func spine(at p: Point) -> Spine {
        var best = Double.infinity
        var closest = p
        var theta = angle
        var era = 0
        for link in links {
            let local = p - link.source
            let t = max(0, min(1, simd_dot(local, link.delta) * link.inverseLengthSquared))
            let foot = link.delta * t
            let d = simd_length_squared(local - foot) / link.width2
            if d < best {
                best = d
                closest = link.source + foot
                theta = link.bearing
                era = link.generation
            }
        }
        return Spine(point: closest, bearing: theta, influence: 1 / (1 + best), generation: era)
    }

    /// Suggested elevation cap around inner harbours. Physical erosion and
    /// the independent regional relief can leave additional channels.
    func coastalLevel(_ global: Point) -> Double {
        if atlas != nil { return geography.height(global) }
        let p = global - center
        let range2 = simd_length_squared(p)
        if range2 >= 76_000 * 76_000 { return 2048 }
        let x = simd_dot(p, e) * 0.001
        let y = simd_dot(p, s) * 0.001
        let distance = Self.shoreDistance(x, y, phase, profile)
        let airportClearance = 4.2 - simd_distance(global, airport) * 0.001
        let shore = max(distance, airportClearance, 2 - sqrt(range2) * 0.001)
        let level = min(2048, max(-72, shore * 61 - 3.18))
        if range2 < 48_000 * 48_000 { return level }
        let edge = 59 + 10 * Self.noise(Point(x, y) * 0.055 + phase).x
        return blend(level, 2048, fade(edge, 76, sqrt(range2) * 0.001))
    }

    /// Two decorrelated channels of smooth value noise in the regional frame.
    private static func noise(_ p: Point) -> Point {
        let i = Int(floor(p.x))
        let j = Int(floor(p.y))
        func cell(_ x: Int, _ y: Int) -> Point {
            var h = UInt32(truncatingIfNeeded: x * 1627) ^ UInt32(truncatingIfNeeded: y * 7919)
            h = (h ^ (h >> 16)) &* 0x7feb_352d
            h = (h ^ (h >> 15)) &* 0x846c_a68b
            h ^= h >> 16
            return Point(Double(h & 65535), Double(h >> 16))
        }
        let x = fade(0, 1, p.x - Double(i))
        let y = fade(0, 1, p.y - Double(j))
        let a = cell(i, j) * (1 - x) + cell(i + 1, j) * x
        let b = cell(i, j + 1) * (1 - x) + cell(i + 1, j + 1) * x
        return (a * (1 - y) + b * y) / 32767.5 - 1
    }

    private static func shoreDistance(_ x: Double, _ y: Double, _ phase: Double, _ profile: Int)
        -> Double
    {
        let p = Point(x, y)
        let h = Point(phase * 12.4, phase * 5.61)
        let coarse = noise(p / 16 + h)
        let middle = noise((p + coarse * 3.1) / 5 - h)
        let detail = noise(p / 1.3 + 3 * h + middle)
        let amplitude = fade(3, 36, abs(x) + abs(y))
        let delta =
            coarse * (0.89 + 5.65 * amplitude) + middle * (1.21 + 1.47 * amplitude) + detail * 0.61
        let u = x + delta.x
        let v = y + delta.y
        // Approximate distance to a water body in kilometres, positive inland.
        func bay(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double) -> Double {
            let i = (u - cx) / rx
            let j = (v - cy) / ry
            return (sqrt(i * i + j * j) - 1) * min(rx, ry)
        }
        let distance: Double
        switch profile {
        case 0: distance = bay(35, -8, 31, 65)
        case 1: distance = min(bay(-35, 50, 45, 33), bay(-58, 28, 20, 22))
        case 2:
            distance = min(
                bay(11, 8, 7, 20), bay(6, -13, 9, 8), bay(-33, 9, 24, 50), bay(-1, -8, 11, 1.35))
        case 3: distance = min(bay(-10, 2, 6, 44), bay(6, -3, 2.1, 15), bay(-20, -13, 7, 13))
        case 4: distance = min(bay(9, 27, 14, 23), bay(22, 56, 29, 19))
        case 5: distance = min(bay(-16, 17, 16, 15), bay(-37, 30, 19, 17), bay(-24, 47, 14, 27))
        case 6:
            let inlet = max(abs(v + 2 + 1.2 * sin(u * 0.71)) - 0.92, -u - 14)
            distance = min(bay(35, -1, 27, 49), max(inlet, u - 11))
        case 7: distance = min(bay(-5, 22, 12, 17), bay(-21, 52, 42, 17))
        default:
            let channel = abs(u + 2.7 + 0.27 * v) - 0.85
            distance = min(bay(3, 19, 13, 12), max(channel, abs(v) - 37), bay(35, 27, 32, 10))
        }
        return distance
    }

    /// Occupancy, employment and inherited survey bearing vary independently.
    /// Cutoffs are soft apart from the explicit water and slope exclusions.
    func sample(_ global: Point, elevation: Double = 20, slope: Double = 0) -> Sample {
        guard urbanWeight > 0, elevation > -0.4, abs(slope) < 0.30 else { return .rural }
        let p = global - center
        let range2 = simd_length_squared(p)
        if range2 >= 76_000 * 76_000 { return .rural }
        let x = simd_dot(p, e)
        let y = simd_dot(p, s)
        let scale = urbanWeight == 1 ? 1.0 : urbanWeight > 0.2 ? 0.38 : 0.10
        let uv = (Point(x, y) / scale - envelopeOffset) / axes
        let radius2 = simd_length_squared(uv)
        var jobs = 0.0
        var infill = 0.0
        for hub in hubs {
            let d = simd_distance_squared(global, hub.location) / hub.reach2
            let attraction = hub.jobs / (1 + d)
            jobs = max(jobs, attraction)
            infill = max(infill, hub.draw / (1 + 0.46 * d))
        }
        // Fade the low-density tails so a remote settlement never acquires a
        // straight edge where the main envelope ceases to contribute.
        let occupied = max(fade(3.2, 2.4, radius2), fade(0.005, 0.013, max(jobs, infill)))
        if occupied == 0 { return .rural }
        let shift = Point(phase * 3.07, phase * 8.19)
        let shape = Self.noise(Point(x, y) / 11000 + shift)
        let patch = Self.noise(Point(x, y) / 3600 + shape * 1.14 - shift)
        let detail = Self.noise(Point(x, y) / 1150 + patch * 0.57 + shift)
        let folds = 0.7 * shape.x + 0.3 * patch.y
        let grain = detail.x
        let r = sqrt(radius2) + folds * (0.137 + 0.16 * irregularity) + 0.071 * grain + 0.09 * patch.x
        let rim = fade(1.26, 0.56, r)
        let suitability = fade(-0.4, 4.6, elevation) * fade(0.30, 0.052, abs(slope))
        let edge = simd_abs(global - regionOrigin)
        let margin = atlas == nil ? 1 : fade(Self.span/2-1000, Self.span/2-15500, max(edge.x, edge.y))
        let falloff = margin * occupied * suitability * fade(76_000 * 76_000, 66_000 * 66_000, range2)
        let route = spine(at: global)
        let theta = route.bearing
        let corridor = route.influence
        let fine = 0.5 + 0.24 * detail.y + 0.26 * patch.x
        // Historic settlements outlive their connecting roads. Infill
        // fills gaps first along those routes, leaving open ground between
        // distinct satellites. Keep coastal and steep-ground exclusions last.
        let district = 0.23 + 0.34 * intensity + 0.19 * fine + 0.08 * shape.y + 0.07 * patch.y
        let pocket = max(0, 0.42 * infill + 0.08 * corridor + 0.04 * patch.y)
        let pressure = max(rim * district, pocket * fade(0, 0.07, infill))

        let density = max(0, min(1, pressure + 0.34 * jobs + (0.09 + 0.05 * urbanWeight) * corridor))
        jobs = min(1, jobs + corridor * 0.15 + 0.04 * rim * fine)
        // A local district inherits its own tilt. Only the immediate strip
        // along an older route rotates towards that route's direction.
        let local = angle + irregularity * (0.60 * folds + 0.14 * grain)
        let offset = (theta - local).remainder(dividingBy: .pi / 2)
        let bearing = local + offset * (0.44 + 0.25 * irregularity) * corridor
        return Sample(
            density: density * falloff, jobs: jobs * falloff, bearing: bearing,
            corridor: corridor * falloff)
    }
}
