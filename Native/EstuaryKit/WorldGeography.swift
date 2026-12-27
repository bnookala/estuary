import Foundation
import simd

/// The pre-settlement surface. All inputs are world metres, independent of
/// tile ownership, town locations, profile selection and the order of visits.
struct WorldGeography {
    struct Sample: Equatable {
        let level: Double                       // metres in the mesh datum
        let hills: Double                       // signed regional variation
        let arid, snow, wetland, moisture: Double
        let fertility, minerals, waterAccess, suitability: Double
        let river, coast: Double                // normalized proximity masks
    }

    private let relief: RegionalRelief
    private let axis: Point

    init(seed: UInt32) {
        relief = RegionalRelief(seed: seed)
        let angle = Double(seed &* 0x9e37_79b9) * (2 * Double.pi / 4_294_967_296)
        axis = Point(cos(angle), sin(angle))
    }

    func height(_ world: Point) -> Double { sample(world).level }

    /// A warped watershed coordinate system. Each side of a divide drains
    /// to a trunk with a seeded outlet and headwater spacing. Tributaries
    /// meet it at oblique angles. Their bed falls in both coordinates on
    /// the way to the confluence. Fade branch heads before the divide so
    /// adjoining basins need no neighbour lookup or persistent graph.
    func basinProfile(across u: Double, along v: Double) -> (floor: Double, valley: Double, river: Double) {
        let basin = (u / 47_000).rounded()
        let lateral = u - basin * 47_000
        let bank = abs(lateral)
        let offset = relief.noise(basin, 311.0)
        let reach = 193_000 + 45_000 * offset
        let along = abs((v + 92_000 * offset).remainder(dividingBy: reach))
        let pitch = 13_800 + 4_200 * offset
        let feeder = abs((along - 0.72 * bank + (lateral < 0 ? 0.41 : 0.86) * pitch)
            .remainder(dividingBy: pitch))
        let head = fade(0, 11_000, reach * 0.5 - along)
        let branch = fade(21_000, 10_000, bank) * fade(0, 72, bank) * head
        let valley = blend(fade(7_200, 290, bank), 1, branch * fade(3_600, 90, feeder))
        let channel = fade(420 + 430 * fade(32_000, 0, along), 76, bank)
        let river = blend(channel * head, 1, branch * fade(225, 32, feeder))
        let floor = -7 + along * 0.00058 + bank * 0.0018 + (1 - river) * 4
        return (floor, valley, river)
    }

    func sample(_ world: Point, detail: RegionalRelief.Detail? = nil) -> Sample {
        let d = detail ?? relief.detail(world.x, world.y)
        let x = simd_dot(world, axis)
        let y = simd_dot(world, Point(-axis.y, axis.x))
        // Offset the octaves independently. In particular a new flight at
        // (0,0) should not start at the same noise extremum at every scale.
        let a = relief.noise(x / 63_000 + 41.4, y / 57_000 - 19.8)
        let b = relief.noise(y / 46_000 + 17.5, x / 39_000 + 73.1)
        let u = x + 23_000 * a + 4_300 * relief.noise(x / 12_900 - 7.7, y / 8_800 + 2.2)
            + 480 * d.m + 95 * d.q + 11_357
        let v = y + 16_000 * b + 2_600 * relief.noise(y / 9_300 + 5.6, x / 8_400 + 19.4)
            + 410 * d.m - 68 * d.q - 71_019
        let drainage = basinProfile(across: u, along: v)
        let continent = relief.noise(u / 163_000 + 67.2, v / 119_000 - 45.1)
        let belt = relief.noise(v / 25_300 + 31.3, u / 38_000 - 23.9)
        let hills = relief.noise((u + v) / 11_600 + 2.7, (v - u) / 9_200 - 3.5)
        let fold = fade(0.06, 0.82, 0.83 * belt + 0.31 * b + 0.20 * hills)
        let mass = 0.82 * continent + 0.32 * a + 0.19 * b + 0.089 * hills + 0.046 * d.n
        let shelf = 620 * (mass + 0.265)
        let foothill = fade(-0.29, 0.79, hills + 0.4 * d.m)
        let plains = 79 + 45 * b + 24 * hills + 9 * d.n + foothill * (41 + 12 * d.m)
        // The drowned continental shelf clips the lowlands. Taper mountain
        // relief separately to retain peaks and avoid flat-topped ranges.
        let ridge = 1 - abs(0.82 * d.m + 0.22 * d.q + 0.08 * d.f)
        let spine = 0.57 + 0.28 * hills + 0.16 * d.m + 0.16 * ridge + 0.035 * max(0, d.crag)
        let uplift = fold * fold * (120 + 1_480 * spine) * fade(8, 220, shelf)
        let rock = min(plains, shelf) + uplift
        let level = max(-185, blend(rock, min(rock, drainage.floor), drainage.valley))
        let coast = fade(91, 0, abs(shelf - Alignment.sea))
        let flood = fade(46, 4, level)
        let heat = relief.noise(x / 285_000 - 83.6, y / 184_000 + 27.2) - 0.00067 * max(0, level)
        let rain = relief.noise(v / 101_000 + 103.7, u / 133_000 - 32.8)
        let moisture = fade(-0.86, 0.86, rain + 0.32 * a - 0.14 * b + 0.2 * coast)
        let snow = fade(-0.37, -0.83, heat + 0.063 * d.n)
        let arid = fade(0.39, 0.05, moisture) * fade(-0.47, 0.1, heat)
        let river = drainage.river * (1 - 0.83 * arid)
        let wetland = (1 - snow) * moisture * max(flood, river * 0.75)
        let waterAccess = max(coast, max(river, drainage.valley * (1 - arid) * 0.80))
        let plain = 1 - fold * (1 - drainage.valley)
        let fertility = plain * (1 - snow) * (1 - arid) * (1 - 0.56 * wetland)
            * (0.48 + 0.35 * moisture + 0.17 * waterAccess)
        let minerals = fade(-0.12, 0.79, belt + 0.4 * hills) * (1 - 0.65 * drainage.valley)
        // This is a regional bid prior. Settlement planning checks actual
        // neighbourhood slopes, buildable frontage and access separately.
        let dry = fade(Alignment.sea, 11, level) * (1 - 0.65 * wetland)
        let suitability = dry * plain * (0.23 + 0.44 * fertility + 0.26 * waterAccess + 0.07 * minerals)
        return Sample(level: level, hills: hills, arid: arid, snow: snow, wetland: wetland,
                      moisture: moisture, fertility: fertility, minerals: minerals,
                      waterAccess: waterAccess, suitability: suitability, river: river, coast: coast)
    }
}
