import XCTest
import simd
@testable import EstuaryKit

final class AirportInterchangeTests: XCTestCase {
    private func airport(_ family: AirportPlan.Family, _ seed: UInt32) -> AirportPlan {
        AirportPlan(center: Point(-750, 189), elevation: 30, yaw: 1.73, seed: seed, family: family)
    }

    func testInterchangeProgramAndAccessClearances() {
        for family in AirportPlan.Family.allCases {
            let demand: (bridges: Int, hotels: Int, lots: Int, garages: Int)
            switch family {
            case .regional: demand = (1, 1, 2, 0)
            case .radialCore,.fanCore,.midfieldCore,.boulevard,.terraces: continue
            case .crescent,.rotunda,.delta,.starfish: demand = (2, 1, 2, 1)
            case .piers,.courtyard,.orchard: demand = (2, 2, 4, 2)
            case .satellites,.necklace: demand = (2, 2, 6, 3)
            }
            for seed: UInt32 in [0, 1847, .max] {
                let plan = airport(family, seed)
                let parts = AirportInterchange.model(plan: plan).parts
                XCTAssertEqual(parts, AirportInterchange.model(plan: plan).parts)
                let bridges = parts.filter { $0.kind == 2 && $0.position.y - $0.extent.y < 467 }
                XCTAssertEqual(bridges.count, demand.bridges)
                for bridge in bridges {
                    let x = bridge.position.x, half = bridge.extent.x
                    XCTAssertTrue(plan.layout.terminals.contains {
                        x - half > $0.left && x + half < $0.right && bridge.y + bridge.height < $0.height
                    }, "Bridge must end inside a passenger hall")
                }
                let towers = parts.filter { $0.kind == 19 && $0.height > 12 && $0.wall != .zero }
                XCTAssertEqual(towers.count, demand.hotels * 2)
                let lots = parts.filter { $0.mesh == "surface" && $0.depth == 103 && $0.width > 60 }
                XCTAssertEqual(lots.count, demand.lots)
                let ramps = parts.filter { $0.mesh == "block" && $0.rise > 0 && $0.width > 5 }
                XCTAssertEqual(Set(ramps.map { $0.position }).count, 4 * demand.garages)
                for part in parts {
                    XCTAssertGreaterThan(min(part.depth, part.width, part.height), 0)
                    let far = simd_abs(part.position) + part.extent
                    XCTAssertLessThanOrEqual(far.x, plan.halfSize.x)
                    XCTAssertLessThanOrEqual(far.y, plan.halfSize.y)
                    XCTAssertGreaterThan(part.position.y - part.extent.y, 465)
                    XCTAssertGreaterThan(abs(part.position.x) - part.extent.x, 45)
                    if part.mesh == "surface" { continue }
                    // The two coach lanes and cross street must stay open
                    // below the bridges for buses and service vehicles.
                    for z in [494.0, 598, 770] where abs(part.position.y - z) < 10 + part.extent.y {
                        XCTAssertGreaterThan(part.y - abs(part.rise) / 2, 5, "\(family) \(part)")
                    }
                }
            }
        }
    }

    func testTrainsStandOnLevelTrackBeforeDescent() throws {
        for family in AirportPlan.Family.allCases where !family.hasCore {
            let plan = airport(family, 1847)
            let parts = plan.model().parts
            let tracks = parts.filter { $0.kind == 7 && $0.mesh == "surface" }
            let level = tracks.filter { $0.rise == 0 }
            XCTAssertEqual(level.count, (family == .satellites || family == .necklace) ? 4 : 2)
            XCTAssertEqual(tracks.count, 2 * level.count)
            for p in level {
                let ramp = try XCTUnwrap(tracks.first { $0.position.x == p.position.x && $0.rise < 0 })
                XCTAssertEqual(p.position.y + p.depth / 2, ramp.position.y - ramp.depth / 2, accuracy: 0.001)
                XCTAssertEqual(p.y, ramp.y - ramp.rise / 2, accuracy: 0.001)
                XCTAssertLessThanOrEqual(abs(ramp.rise) / ramp.depth, Alignment.railway.grade)
                XCTAssertGreaterThan(ramp.y + ramp.rise / 2, 0)
            }
            let cars = parts.filter { $0.mesh == "railcar" }
            XCTAssertEqual(Set(cars.map { $0.position.x }).count, level.count / 2)
            for car in cars {
                let p = try XCTUnwrap(level.first { $0.position.x == car.position.x })
                XCTAssertLessThan(abs(car.position.y - p.position.y) + car.depth / 2, p.depth / 2)
                XCTAssertEqual(car.y, p.y + 0.08, accuracy: 0.001)
            }
        }
    }
}
