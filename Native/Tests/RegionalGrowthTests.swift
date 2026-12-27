import XCTest
import simd

@testable import EstuaryKit

final class RegionalGrowthTests: XCTestCase {
    func testHistoricSpinesFollowLand() {
        let terrain = RegionalRelief(seed: 1847)
        var routedWet = 0.0
        var directWet = 0.0
        var connected = 0
        for profile in 0..<9 {
            let metro = MetroScale(seed: 1847, around: .zero, profile: profile)
            func wet(_ a: Point, _ b: Point) -> Double {
                let distance = simd_distance(a, b)
                let n = max(1, Int(ceil(distance / 180)))
                var sum = 0.0
                for i in 0..<n {
                    let p = a + (b - a) * ((Double(i) + 0.5) / Double(n))
                    if terrain.height(p, metro: metro) < -3.18 { sum += distance / Double(n) }
                }
                return sum
            }
            for link in metro.links {
                let midpoint = link.source + link.delta * 0.5
                let spine = metro.spine(at: midpoint)
                XCTAssertLessThan(simd_distance(spine.point, midpoint), 0.001)
                XCTAssertEqual(spine.influence, 1, accuracy: 1e-8)
                let t = max(
                    0, min(1, simd_dot(metro.airport - link.source, link.delta) * link.inverseLengthSquared))
                XCTAssertGreaterThan(simd_distance(link.source + link.delta * t, metro.airport), 2350)
                routedWet += wet(link.source, link.source + link.delta)
            }
            for (index, hub) in metro.hubs.enumerated().dropFirst() {
                let p = hub.location
                XCTAssertGreaterThanOrEqual(terrain.height(p, metro: metro), 5)
                XCTAssertGreaterThanOrEqual(hub.generation, metro.hubs[index - 1].generation)
                let earlier = metro.centers.prefix(index)
                let nearest = earlier.min { simd_distance_squared($0, p) < simd_distance_squared($1, p) }!
                XCTAssertGreaterThanOrEqual(simd_distance(nearest, p), 2600)
                // Compare the same destinations, excluding independent ports or farm towns.
                if metro.links.contains(where: { simd_distance_squared($0.source + $0.delta, p) < 0.001 }) {
                    directWet += wet(nearest, p)
                    connected += 1
                }
            }
        }
        print(
            "Connected \(connected) hubs. Water on growth routes \(Int(routedWet)) m, nearest earlier hub \(Int(directWet)) m."
        )
        XCTAssertGreaterThan(connected, 27)
        XCTAssertLessThan(routedWet, directWet)
    }

    func testCruiseMixesCitiesAndRuralCatchments() {
        var weights = Set<Double>()
        for x in 1...27 {
            let p = Point(Double(x), 1) * MetroScale.span
            let metro = MetroScale(seed: 1847, around: p)
            weights.insert(metro.urbanWeight)
            let adjacent = MetroScale(seed: 1847, around: p + Point(24576, -1280))
            XCTAssertEqual(metro.centers, adjacent.centers)
            XCTAssertEqual(metro.urbanWeight, adjacent.urbanWeight)
            XCTAssertEqual(metro.sample(p), adjacent.sample(p))
        }
        XCTAssertEqual(weights, [0.12, 0.40, 1])
    }
}
