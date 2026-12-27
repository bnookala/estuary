import XCTest
import simd

@testable import EstuaryKit

final class MetroScaleTests: XCTestCase {
    /// This is a test of the potential land envelope before regional slopes,
    /// transport reservations and the rendering budget are applied.
    func testBuiltUpAreaOnIndependentSeeds() {
        let seeds: [UInt32] = [88007, 70277, 98837]
        for profile in 0..<9 {
            var area = 0.0
            for seed in seeds {
                let plan = MetroScale(seed: seed, around: .zero, profile: profile)
                for x in stride(from: -81000, to: 81000, by: 500) {
                    for y in stride(from: -81000, to: 81000, by: 500) {
                        let p = Point(Double(x), Double(y))
                        if plan.sample(p, elevation: plan.coastalLevel(p)).density >= 0.20 {
                            area += 0.25
                        }
                    }
                }
            }
            let plan = MetroScale(seed: 1847, around: .zero, profile: profile)
            let mean = area / Double(seeds.count)
            print("\(plan.reference) potential area \(mean.rounded()) km², reference \(plan.targetArea) km²")
            XCTAssertEqual(mean, plan.targetArea, accuracy: plan.targetArea * 0.08, plan.reference)
        }
    }

    func testCruiseBordersAndRevisit() {
        let home = MetroScale(seed: 1847, around: .zero)
        XCTAssertEqual(home.profile, 4)
        XCTAssertEqual(home.airport, Point(-8250, 9250))
        XCTAssertEqual(home.airportAngle, -0.27)
        for direction in [Point(-1, 0), Point(1, 0), Point(0, -1), Point(0, 1)] {
            let next = MetroScale(seed: 1847, around: direction * 32768)
            let edge = direction * 16384
            XCTAssertEqual(home.centers, next.centers)
            XCTAssertEqual(home.coastalLevel(edge), next.coastalLevel(edge))
            XCTAssertEqual(home.sample(edge), next.sample(edge))
            let border = direction * (MetroScale.span / 2)
            let neighbor = MetroScale(seed: 1847, around: border + direction)
            XCTAssertNotEqual(home.center, neighbor.center)
            for plan in [home, neighbor] {
                XCTAssertEqual(plan.sample(border), .rural)
                XCTAssertEqual(plan.coastalLevel(border), 2048)
            }
        }
        let remote = Point(-1e12, 1e12)
        let plan = MetroScale(seed: 453, around: remote)
        XCTAssertEqual(plan.centers, MetroScale(seed: 453, around: remote).centers)
        XCTAssertEqual(plan.sample(plan.center).jobs, 1)
        XCTAssertGreaterThan(plan.sample(plan.center).density, 0.7)
        XCTAssertEqual(plan.sample(plan.center, elevation: -4), .rural)
        XCTAssertEqual(plan.sample(plan.center, slope: 0.30), .rural)
    }

    func testCoastalHubsAndAirfields() {
        for profile in 0..<9 {
            for k in 1...64 {
                let p = Point(-Double(k), Double(k % 11)) * MetroScale.span
                let plan = MetroScale(seed: UInt32(k), around: p, profile: profile)
                XCTAssertLessThan(abs(plan.airport.x - p.x), 12000)
                XCTAssertLessThan(abs(plan.airport.y - p.y), 12000)
                XCTAssertGreaterThan(abs(plan.airport.y - p.y), 4000)
                XCTAssertGreaterThan(plan.coastalLevel(plan.airport), 33)
                for node in plan.centers {
                    XCTAssertGreaterThan(plan.coastalLevel(node), 0)
                    XCTAssertGreaterThanOrEqual(simd_distance(plan.airport, node), 4500)
                }
            }
        }
    }
}
