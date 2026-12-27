import Foundation
import simd

/// Four ordered planning passes, evaluated entirely from the seed. These
/// historical links guide development. The street planner still checks the
/// grade, reserve and bridge clearance of every actual carriageway.
struct RegionalGrowth {
    private(set) var hubs = [MetroScale.Hub]()
    private(set) var links = [MetroScale.Link]()

    init(metro: MetroScale, seed: UInt32, hints: [Point]) {
        let land = RegionalRelief(seed: seed)
        let weight = metro.urbanWeight
        let local = weight < 1
        let scale = weight == 1 ? 1 : weight > 0.2 ? 0.59 : 0.24
        let coreReach = scale * 3400
        hubs.append(
            .init(
                location: metro.center, generation: 0, jobs: 1, reach2: coreReach * coreReach, draw: 1))
        let count = weight == 1 ? hints.count : weight > 0.2 ? min(4, hints.count) : min(2, hints.count)
        func height(_ p: Point) -> Double { land.height(p, metro: metro) }

        // Search a small neighbourhood for level land. Early ports and
        // market stations value the first terrace behind the shore.
        func settle(_ hint: Point, _ era: Int, _ limit: Int) -> Point? {
            var best = Double.infinity
            var chosen: Point?
            let terrainOffset = local ? 710.0 : 1140.0
            for i in 0..<limit {
                let radius = terrainOffset * sqrt(Double(i))
                let spin = 2.399963 * Double(i)
                let p = hint + Point(cos(spin), sin(spin)) * radius
                if simd_distance_squared(p, metro.airport) < 4500 * 4500
                    || simd_distance_squared(p, metro.center) > 64_000 * 64_000
                {
                    continue
                }
                if hubs.contains(where: { simd_distance_squared(p, $0.location) < 2600 * 2600 }) {
                    continue
                }
                let h = height(p)
                if h < 5 || h > 355 { continue }
                let e = Point(210, 0)
                let s = Point(0, 210)
                let h1 = height(p + e)
                let h2 = height(p - e)
                let h3 = height(p + s)
                let h4 = height(p - s)
                if min(h1, h2, h3, h4) < 1 { continue }
                let slope = max(abs(h1 - h), abs(h2 - h), abs(h3 - h), abs(h4 - h)) / 210
                if slope > 0.105 { continue }
                let bank = era < 2 ? 0.67 * fade(130, 6, metro.coastalLevel(p)) : 0
                let score = radius / 4500 + 17 * slope + h / 245 - bank
                if score < best {
                    best = score
                    chosen = p
                }
                if score < 0.075 { break }
            }
            return chosen
        }

        // A narrow strait can justify a crossing. A long path through a bay
        // is expensive. Measure pass elevations on the same terrain as the
        // renderer and charge a structure premium over 7% or through water.
        func cost(_ a: Point, _ b: Point, _ bound: Double) -> Double {
            let delta = b - a
            let length = simd_length(delta)
            let approach = simd_dot(metro.airport - a, delta) / simd_length_squared(delta)
            if simd_distance_squared(a + delta * max(0, min(1, approach)), metro.airport) < 2720 * 2720 {
                return .infinity
            }
            let n = max(2, Int(ceil(length / 560)))
            let ds = length / Double(n)
            var sum = 0.0
            var y = height(a)
            for j in 1...n {
                let p = a + delta * (Double(j) / Double(n))
                let z = height(p)
                let slope = abs(z - y) / ds
                let rate: Double = min(y, z) < (-3.18) || slope > 0.07 ? 10 : 1 + 190 * slope * slope
                sum += ds * rate
                if sum >= bound { return .infinity }
                y = z
            }
            return sum
        }

        for i in 0..<count {
            let era = i == 0 ? 0 : i <= 2 ? 1 : 2
            guard let site = settle(hints[i], era, 24) else { continue }
            var candidates = hubs.map(\.location)
            // A later district can branch at an inland junction instead of
            // running another parallel alignment all the way to the core.
            var junction: Point?
            var nearest = Double.infinity
            for link in links {
                let t = simd_dot(site - link.source, link.delta) * link.inverseLengthSquared
                if t < 0.14 || t > 0.86 { continue }
                let p = link.source + link.delta * t
                let d = simd_distance_squared(p, site)
                if d < nearest && d > 1200 * 1200 && height(p) > 7 {
                    junction = p
                    nearest = d
                }
            }
            if let junction { candidates.append(junction) }
            candidates.sort { simd_distance_squared($0, site) < simd_distance_squared($1, site) }
            var best = Double.infinity
            var path = [Point]()
            for start in candidates.prefix(3) {
                let line = site - start
                let length = simd_length(line)
                if length >= best { continue }
                let direct = cost(start, site, best)
                if direct < best {
                    best = direct
                    path = [start, site]
                }
                if best < length * 1.12 { continue }
                let right = Point(-line.y, line.x) / length
                for shape in [0.19, -0.19, 0.43, -0.43, 0.76, -0.76] {
                    let step = right * (shape * length)
                    let a = start + line * 0.33 + step
                    let b = start + line * 0.67 + step
                    let bound = simd_distance(start, a) + simd_distance(a, b) + simd_distance(b, site)
                    if bound >= best || height(a) < 1 || height(b) < 1 { continue }
                    var c = cost(start, a, best)
                    if c >= best { continue }
                    c += cost(a, b, best - c)
                    if c >= best { continue }
                    c += cost(b, site, best - c)
                    if c < best {
                        path = [start, a, b, site]
                        best = c
                    }
                }
            }
            // Keep an isolated harbour as a separate employment centre.
            // Never paint an implausible development band across the sea.
            let separate = path.isEmpty || best > 3.4 * simd_distance(candidates[0], site)
            if !separate {
                let width = (era < 2 ? 1190.0 : 810.0) * scale
                for (a, b) in zip(path, path.dropFirst()) {
                    let d = b - a
                    links.append(
                        .init(
                            source: a, delta: d, inverseLengthSquared: 1 / simd_length_squared(d),
                            bearing: atan2(d.y, d.x), width2: width * width, generation: era))
                }
            }
            let strength = i < 2 ? 0.89 : i < 5 ? 0.73 : 0.58
            let reach = (era == 0 ? 2550.0 : era == 1 ? 2380.0 : 1950.0) * scale
            hubs.append(
                .init(
                    location: site, generation: era, jobs: strength * (separate ? 0.75 : 1) * weight,
                    reach2: reach * reach, draw: 0.15 + 0.11 * strength))
        }

        // Later, independent industrial and farming satellites. They grow
        // near the perimeter of the existing urban envelope on dry benches,
        // not in a regularly spaced ring of additional downtown towers.
        let n = weight == 1 ? 3 : weight > 0.2 ? 2 : 1
        let bearing = metro.angle + 1.51 * metro.airportAngle + Double(seed % 157) / 25
        for k in 0..<n {
            let phase = bearing + Double(k) * 2.39996
            let base = weight == 1 ? min(56_000, metro.radius * 1.15) : weight > 0.2 ? 26_000 : 13_000
            let radius = base * (0.86 + 0.24 * cos(phase * 4.2))
            let hint = metro.center + Point(cos(phase), sin(phase)) * radius
            guard let site = settle(hint, 3, 18) else { continue }
            let reach = 1080.0 + 530 * weight + 240 * sin(phase)
            hubs.append(
                .init(
                    location: site, generation: 3, jobs: 0.25 + 0.08 * weight,
                    reach2: reach * reach, draw: 0.91))
        }
    }
}
