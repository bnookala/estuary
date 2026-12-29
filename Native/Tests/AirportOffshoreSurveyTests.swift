import XCTest
import simd
@testable import EstuaryKit

final class AirportOffshoreSurveyTests: XCTestCase {
    func testShelfChannelAndMainlandAreInsideOneTile() throws {
        let world = WorldGeography(seed: 1847)
        for tile in [Point(5, 30), Point(-55, 59), Point(-45, 31)] {
            let origin = tile * CruiseColumn.width
            let atlas = SettlementAtlas(seed: 1847, around: origin)
            let project = try XCTUnwrap(atlas.reclamation)
            XCTAssertTrue((3800...5500).contains(project.bridgeLength))
            XCTAssertFalse(atlas.towns(around: origin).isEmpty)
            let u = Point(cos(atlas.airportAngle), sin(atlas.airportAngle))
            let v = Point(-u.y, u.x)
            let span = AirportReclamation.halfSize.y + project.bridgeLength
            let anchor = atlas.airport + v * span
            XCTAssertGreaterThan(world.height(anchor), 1)
            XCTAssertLessThan(simd_reduce_max(abs(anchor - origin)), 13_500)
            let reach = abs(u) * (2850 + 675) + abs(v) * (2730 + 675)
            XCTAssertLessThan(simd_reduce_max(abs(atlas.airport - origin) + reach), CruiseColumn.width / 2 - 128)
            for z in stride(from: 2210.0, through: span - 1000, by: 50) {
                XCTAssertLessThan(world.height(atlas.airport + v * z), Alignment.sea)
            }

            // Sample the original geography more densely than the planner.
            // A low bar in the inlet may occupy part of a transect.
            var wet = 0, total = 0
            for x in stride(from: -2850.0, through: 2850, by: 50) {
                let base = atlas.airport + u * x
                var open = 0
                for z in stride(from: 2220.0, through: 3600, by: 50) {
                    let h = world.height(base + v * z)
                    XCTAssertLessThan(h, 0)
                    if h < Alignment.sea { open += 1 }
                    total += 1
                }
                XCTAssertGreaterThanOrEqual(open, 22)
                wet += open
            }
            XCTAssertGreaterThan(Double(wet) / Double(total), 0.98)
        }
    }

    func testCoastBiasFollowsTheCloserRunwayEnd() throws {
        XCTAssertEqual(AirportReclamation(bridgeLength: 4500).coastBias, 0)
        for (tile, side) in [(Point(5, 30), -1.0), (Point(-55, 59), 1.0), (Point(-45, 31), 1.0)] {
            let origin = tile * CruiseColumn.width
            let atlas = SettlementAtlas(seed: 1847, around: origin)
            let project = try XCTUnwrap(atlas.reclamation)
            XCTAssertGreaterThan(project.coastBias * side, 0)
            XCTAssertLessThanOrEqual(abs(project.coastBias), 1)
            let other = SettlementAtlas(seed: 1847, around: origin + Point(8100, -6300))
            XCTAssertEqual(atlas.airport, other.airport)
            XCTAssertEqual(project, other.reclamation)
        }
    }
}
