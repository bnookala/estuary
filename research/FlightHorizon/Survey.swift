import Foundation
import simd
@testable import EstuaryKit

/// Compare nested far meshes with the ungraded 64 m terrain and drainage survey.
/// The screen metric is a first-order estimate, focal length × height error / slant range.
/// It does not account for perspective off axis or surface occlusion.
@main
enum FlightSurfaceProbe {
    static let seed: UInt32 = 93_180_043
    static let observer = Point(2000, -1900) // Window Seat Day, east and south
    static let altitude = 35_000 * 0.3048
    static let annulus = 13_800.0...150_000.0
    static let pitches = [128, 256, 512, 1024]
    static let width = CruiseColumn.width

    struct Edge {
        let water: Hydrology.Sample
        let development: MetroScale.Sample
    }

    struct Mask {
        // Sample the same coarse cell at nested 64, 128, 256 and 512 m pitches.
        var areas = SIMD4<Int>.zero
        mutating func mark(x: Int, y: Int) {
            for k in 0...3 where x % (1 << k) == 0 && y % (1 << k) == 0 {
                areas[k] += 1 << (2 * k)
            }
        }
        var error: SIMD4<Int> { simd_abs(areas &- SIMD4(repeating: areas.x)) }
    }

    struct ErrorStats {
        var count = 0
        var metres = 0.0
        var maximum = 0.0
        var histogram = [Int](repeating: 0, count: 2049)

        mutating func add(_ delta: Double, slant: Double) {
            let pixels = 1000 * delta / slant
            count += 1
            metres += delta
            maximum = max(maximum, pixels)
            histogram[min(2048, Int(pixels * 100))] += 1
        }

        var p99: Double {
            var n = 0
            for (bin, weight) in histogram.enumerated() {
                n += weight
                if n * 100 >= count * 99 && bin + 1 < histogram.count { return Double(bin + 1) / 100 }
            }
            return .infinity
        }
    }

    static func main() {
        let world = WorldGeography(seed: seed)
        var shared = [SIMD2<Int>: [Edge]]()
        var developmentErrors = 0, bearingErrors = 0, occupiedErrors = 0, towns = 0, flooded = 0
        var seams = 0, disagreements = 0, squares = 0
        var wet = 0, missedBySea = 0, rivers = 0, missedByPrior = 0
        var coverage = SIMD4<Int>.zero, riverCoverage = SIMD4<Int>.zero
        var errors = pitches.map { _ in ErrorStats() }
        var totalSamples = 0, wetSamples = 0, riverSamples = 0
        var hydrologyTimes = [Double]()
        var terrain = [Double](repeating: 0, count: 513 * 513)
        let extent = Int(ceil((annulus.upperBound + simd_length(observer)) / width))
        for i in -extent...extent {
            for j in -extent...extent {
                guard EstuaryCruise.distance(RegionIndex(i,j), observer) <= annulus.upperBound else { continue }
                let origin = Point(Double(i), Double(j)) * width
                squares += 1
                let start = ProcessInfo.processInfo.systemUptime
                let water = Hydrology(seed: seed, around: origin)
                hydrologyTimes.append(ProcessInfo.processInfo.systemUptime - start)
                let metro = MetroScale(seed: seed, around: origin, procedural: true)
                for town in metro.atlas!.towns(around: origin) {
                    towns += 1
                    if !water.canSettle(town.location, world: world) { flooded += 1 }
                }
                for axis in [SIMD2(1,0), SIMD2(-1,0), SIMD2(0,1), SIMD2(0,-1)] {
                    let key = SIMD2(i * 2, j * 2) &+ axis
                    let edge = (-256...256).map { n -> Edge in
                        let x = Double(axis.x * 256 + abs(axis.y) * n)
                        let y = Double(axis.y * 256 + abs(axis.x) * n)
                        let p = origin + Point(x, y) * 64
                        let q = water.sample(p, ground: world.height(p))
                        return Edge(water: q, development: metro.sample(p, elevation: q.bed))
                    }
                    if let neighbor = shared.removeValue(forKey: key) {
                        seams += edge.count
                        for (a, b) in zip(edge, neighbor) {
                            if a.water != b.water { disagreements += 1 }
                            let m = a.development, n = b.development
                            if m.density != n.density || m.jobs != n.jobs || m.corridor != n.corridor {
                                developmentErrors += 1
                            }
                            if m.bearing != n.bearing {
                                bearingErrors += 1
                                if max(m.density, n.density) > 0 { occupiedErrors += 1 }
                            }
                        }
                    } else { shared[key] = edge }
                }
                var masks = [Mask](repeating: Mask(), count: 64 * 64), channels = masks
                for y in 0...512 {
                    for x in 0...512 {
                        let p = origin + Point(Double(x - 256), Double(y - 256)) * 64
                        let land = world.sample(p)
                        let q = water.sample(p, ground: land.level)
                        terrain[y * 513 + x] = q.surface ?? q.bed
                        if i == 0 && j == 0 {
                            if q.surface != nil {
                                wet += 1
                                if land.level >= Alignment.sea { missedBySea += 1 }
                            }
                            if q.kind == .river {
                                rivers += 1
                                if land.river <= 0.5 { missedByPrior += 1 }
                            }
                        }
                        if x < 512 && y < 512 && q.surface != nil {
                            let cell = (y / 8) * 64 + x / 8
                            masks[cell].mark(x: x, y: y)
                            if q.kind == .river { channels[cell].mark(x: x, y: y) }
                        }
                    }
                }
                // Water masks use each full square. Height errors use only the far annulus.
                for cell in masks.indices {
                    totalSamples += 64
                    wetSamples += masks[cell].areas.x
                    riverSamples += channels[cell].areas.x
                    coverage &+= masks[cell].error
                    riverCoverage &+= channels[cell].error
                }
                for y in 0..<512 {
                    for x in 0..<512 {
                        let p = origin + Point(Double(x - 256), Double(y - 256)) * 64
                        let distance = simd_length(p - observer)
                        guard annulus.contains(distance) else { continue }
                        let actual = terrain[y * 513 + x]
                        let slant = hypot(distance, altitude - actual)
                        for (k, pitch) in pitches.enumerated() {
                            let s = pitch / 64
                            let base = (y / s) * s * 513 + (x / s) * s
                            let a = terrain[base], b = terrain[base + s]
                            let c = terrain[base + s * 513], d = terrain[base + s * 514]
                            let u = Double(x % s) / Double(s), v = Double(y % s) / Double(s)
                            let h = u + v <= 1 ? a * (1-u-v) + b * u + c * v
                                : d * (u+v-1) + b * (1-v) + c * (1-u)
                            errors[k].add(abs(actual - h), slant: slant)
                        }
                    }
                }
            }
        }
        hydrologyTimes.sort()
        print("Squares", squares, "shared samples", seams, "Hydrology disagreements", disagreements)
        print("Density, jobs or corridor disagreements", developmentErrors,
              "bearing disagreements", bearingErrors, "of which occupied", occupiedErrors)
        print("Provisional towns", towns, "failed flood probe", flooded)
        print("Hydrology init seconds", hydrologyTimes.reduce(0,+),
              "median", hydrologyTimes[squares / 2], "p95", hydrologyTimes[19 * squares / 20])
        print("Origin wet", wet, "missed by sea", missedBySea, "river", rivers, "missed by prior", missedByPrior)
        func percent(_ n: Int) -> Double { 100 * Double(n) / Double(totalSamples) }
        for (kind, value, count) in [("Wet", coverage, wetSamples), ("River", riverCoverage, riverSamples)] {
            print(kind, "area %", percent(count),
                  "MAE in percentage points at 128/256/512 m", (1...3).map { percent(value[$0]) })
        }
        for (pitch, e) in zip(pitches, errors) {
            print("Pitch", pitch, "n", e.count, "MAE m", e.metres / Double(e.count),
                  "p99 error at 1000 px focal length <", e.p99, "px, max", e.maximum)
        }
    }
}
