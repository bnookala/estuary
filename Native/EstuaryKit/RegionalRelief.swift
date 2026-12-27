import Foundation
import simd

/// Global terrain prior to the detailed town and creek surveys.
/// The regional planner and terrain mesh evaluate the same relief.
struct RegionalRelief {
    let seed: UInt32

    private func value(_ i: Int, _ j: Int) -> Double {
        var t = seed ^ UInt32(truncatingIfNeeded: i * 1619) ^ UInt32(truncatingIfNeeded: j * 6971)
        t = (t ^ (t >> 16)) &* 0x7feb_352d
        t = (t ^ (t >> 15)) &* 0x846c_a68b
        return Double(t ^ (t >> 16)) / 2_147_483_648 - 1
    }
    func noise(_ x: Double, _ z: Double) -> Double {
        let i = Int(floor(x))
        let j = Int(floor(z))
        let u = fade(0, 1, x - Double(i))
        let v = fade(0, 1, z - Double(j))
        return blend(
            blend(value(i, j), value(i + 1, j), u), blend(value(i, j + 1), value(i + 1, j + 1), u), v)
    }

    struct Detail {
        let m, q, f, fine, n, crag: Double
    }

    func detail(_ easting: Double, _ southing: Double) -> Detail {
        let m = noise(easting * 0.00047, southing * 0.00047)
        let q = noise(easting * 0.00129, southing * 0.00129)
        let f = noise(easting * 0.0037, southing * 0.0037)
        let fine = noise(easting * 0.0094, southing * 0.0094)
        let n = 0.56 * m + 0.26 * q + 0.127 * f + 0.053 * fine
        let crag = 1 - abs(m + 0.51 * q + 0.265 * f + 0.152 * fine)
        return Detail(m: m, q: q, f: f, fine: fine, n: n, crag: crag)
    }

    func height(_ world: Point, _ detail: Detail, metro: MetroScale) -> (level: Double, hills: Double) {
        if metro.atlas != nil {
            let terrain = WorldGeography(seed: seed).sample(world, detail: detail)
            return (terrain.level, terrain.hills)
        }
        let easting = world.x
        let southing = world.y
        let m = detail.m
        let q = detail.q
        let n = detail.n
        let crag = detail.crag
        let belt = noise(easting / 14400, southing / 9400)
        let hills = noise(easting / 5080, southing / 4100)
        let ridge = fade(-0.08, 0.81, belt + 0.28 * hills)
        let fromCenter = simd_distance(world, metro.center)
        let hinterland = fade(54000, 76000, fromCenter)
        let basin = fade(15000, 58000, fromCenter + 10050 * belt)
        let plateau = 71 + 96 * hills + 66 * n + ridge * (243 + 580 * crag + 246 * n)
        // Distinct local relief at city scale. Keep the airport
        // platform, the floodplain and the CBD sheltered from ridges.
        let terrain = [0.17, 1.24, 1.72, 1.18, 0.51, 0.76, 1.04, 0.35, 0.62][metro.profile]
        let relief =
            fade(1050, 4750, fromCenter) * fade(2740, 5060, simd_distance(world, metro.airport))
        let spurs = fade(0.10, 0.68, 0.78 * m + 0.46 * hills) * relief
        let low = 49 + terrain * (23 * hills + 16 * n + 24 * ridge + spurs * (42 + 103 * crag))
        let shore = 0.84 * noise(easting / 59000, southing / 47000) + 0.35 * belt + 0.14 * m
        let y = blend(low, plateau, basin)
        let cape = max(-95, 1250 * (shore + 0.29) + 42 * q)
        let level = min(blend(y, min(y, cape), hinterland), metro.coastalLevel(world))
        return (level, hills)
    }

    func height(_ world: Point, metro: MetroScale) -> Double {
        height(world, detail(world.x, world.y), metro: metro).level
    }
}
