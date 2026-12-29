import XCTest
import simd
@testable import EstuaryKit

final class AirportCoreAccessTests: XCTestCase {
    private let families: [AirportPlan.Family] = [.radialCore, .fanCore, .midfieldCore, .boulevard, .terraces]

    private func access(_ family: AirportPlan.Family, seed: UInt32 = 1847) -> [SiteModel.Part] {
        let field = Airfield(AirportPlan(center: .zero, elevation: 15, yaw: 0.8, seed: seed, family: family))
        field.coreAccess()
        return field.model.parts
    }

    func testCourtAndWalkwayConnections() throws {
        for family in families {
            for seed: UInt32 in [0, 1847, .max] {
                let parts = access(family, seed: seed)
                let towers = parts.filter { $0.kind == 19 && $0.height > 12 && $0.wall != .zero }
                XCTAssertEqual(towers.count, 4)
                let lots = parts.filter { $0.mesh == "surface" && $0.width == 132 && $0.depth == 99 }
                XCTAssertEqual(lots.count, 4)
                let bridge = try XCTUnwrap(parts.first { $0.kind == 2 && $0.position.x == 0 && $0.y == 12 })
                XCTAssertEqual(bridge.position.y - bridge.extent.y, 720, accuracy: 0.01)
                let hall = try XCTUnwrap(parts.first { $0.kind == 40 && $0.position.x == 0 })
                XCTAssertEqual(bridge.position.y + bridge.extent.y, hall.position.y - hall.extent.y, accuracy: 0.01)
                XCTAssertGreaterThan(hall.y + hall.height, bridge.y + bridge.height)
                // Reserved plots meet the cross street at their north edges.
                for p in parts where p.mesh != "surface" {
                    let lo = p.position - p.extent, hi = p.position + p.extent
                    XCTAssertFalse(hi.x > -709 && lo.x < -421 && hi.y > 779 && lo.y < 931, "Rental centre: \(p)")
                    XCTAssertFalse(hi.x > 509 && lo.x < 621 && hi.y > 779 && lo.y < 855, "Coach depot: \(p)")
                }
            }
        }
    }

    func testMedianTrainsAndPortalGrade() throws {
        for family in families {
            let parts = access(family)
            let tracks = parts.filter { $0.mesh == "surface" && $0.kind == 7 }
            let level = tracks.filter { $0.rise == 0 }
            let cars = parts.filter { $0.mesh == "railcar" }
            XCTAssertEqual(tracks.count, 4)
            XCTAssertEqual(level.count, 2)
            XCTAssertEqual(cars.count, 8)
            for track in level {
                let ramp = try XCTUnwrap(tracks.first { $0.rise < 0 && $0.position.x == track.position.x })
                XCTAssertEqual(track.depth, 96)
                XCTAssertEqual(track.position.y + track.depth/2, ramp.position.y - ramp.depth/2, accuracy: 0.001)
                XCTAssertEqual(track.y, ramp.y - ramp.rise/2, accuracy: 0.001)
                XCTAssertLessThanOrEqual(abs(ramp.rise)/ramp.depth, Alignment.railway.grade)
                XCTAssertEqual(ramp.y + ramp.rise/2, 0.5, accuracy: 0.001)
                let train = cars.filter { $0.position.x == track.position.x }.sorted { $0.position.y < $1.position.y }
                XCTAssertEqual(train.count, 4)
                var end = track.position.y - track.depth/2
                for car in train {
                    XCTAssertGreaterThan(car.position.y - car.depth/2, end)
                    XCTAssertEqual(car.y, track.y + 0.08, accuracy: 0.001)
                    end = car.position.y + car.depth/2
                }
                XCTAssertLessThan(end, track.position.y + track.depth/2)
            }
        }
    }

    func testNoPierOrDescendingDeckInDrivingLanes() {
        for family in families {
            let parts = access(family)
            let roads = parts.filter { $0.mesh == "surface" && $0.depth == 18 }
            let drive = roads.filter { abs($0.position.x) < 30 }
            let crossStreet = roads.filter { $0.position.y == 770 }
            XCTAssertEqual(crossStreet.count, 1)
            XCTAssertEqual(drive.count, 8)
            // Inspect each actual road strip up to the shoulders. A support
            // at the centre is valid only while both lanes clear it.
            let solids = parts.filter { $0.mesh != "surface" && $0.y - abs($0.rise)/2 < 5.24 }
            for road in roads {
                let axis = road.axis
                let normal = Point(-axis.y,axis.x)
                for p in solids {
                    let distance = p.position - road.position
                    let extent = p.extent
                    let along = abs(simd_dot(distance,axis))
                    let across = abs(simd_dot(distance,normal))
                    guard along < road.width/2 + simd_dot(extent,simd_abs(axis)),
                          across < road.depth/2 + simd_dot(extent,simd_abs(normal)) else { continue }
                    // At a bend, two oriented boxes may still miss one
                    // another along a world axis. The viaduct slopes on +Z.
                    let overlap = road.extent + extent - simd_abs(distance)
                    guard overlap.x > 0 && overlap.y > 0 else { continue }
                    let z = min(p.position.y + extent.y, road.position.y + road.extent.y)
                    let bottom = p.y + p.rise*(z - p.position.y)/p.depth
                    XCTAssertGreaterThanOrEqual(bottom - road.y, 5, "\(family) \(p)")
                }
            }
        }
    }
}
