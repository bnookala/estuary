import Foundation
import XCTest
import simd

@testable import EstuaryKit

final class AirportTests: XCTestCase {
    private func kit() throws -> Directory {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Assets/Port.esk")
        let asset = try Data(contentsOf: url, options: .mappedIfSafe)
        let end = 8 + asset.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset: 4, as: UInt32.self)) }
        var d = try JSONDecoder().decode(Directory.self, from: asset[8..<end])
        d.draws = []
        d.tracks = []
        return d
    }

    func testLayoutsAndTraffic() throws {
        let original = try kit()
        var layouts = Set<Data>()
        for family in AirportPlan.Family.allCases {
            let plan = AirportPlan(center: Point(-3017, 1002), elevation: 38, yaw: 1.68, seed: 1847, family: family)
            let entry = plan.local(plan.access)
            XCTAssertEqual(entry.x, 0, accuracy: 1e-8)
            XCTAssertEqual(entry.y, plan.halfSize.y, accuracy: 1e-8)
            XCTAssertFalse(plan.contains(plan.world(Point(0, plan.halfSize.y + 1))))
            let parallel = family == .piers || family == .satellites
            XCTAssertEqual(plan.runways.count, parallel ? 2 : 1)
            for strip in plan.runways {
                XCTAssertGreaterThan(strip.length, 2300)
                XCTAssertLessThan(abs(strip.x) + strip.length / 2, plan.halfSize.x)
            }
            func generate() -> (Data, Directory) {
                var d = original
                var bytes = Data()
                AirportPlan.installMeshes(to: &bytes, directory: &d)
                plan.emit(to: &bytes, directory: &d)
                return (bytes, d)
            }
            let (bytes, d) = generate()
            XCTAssertEqual(bytes, generate().0)
            XCTAssertTrue(layouts.insert(bytes).inserted)
            XCTAssertTrue(d.draws.contains { $0.mesh == "airliner" })
            XCTAssertEqual(d.tracks.filter { $0.mesh == "airliner" }.count, plan.runways.count)
            XCTAssertTrue(d.tracks.contains { $0.mesh == "coach" })
            bytes.withUnsafeBytes { data in
                func location(_ offset: Int) -> Point {
                    let v = data.baseAddress!.advanced(by: offset).assumingMemoryBound(to: Float.self)
                    return Point(Double(v[0]), Double(v[2]))
                }
                var lamps = [Point]()
                for b in d.draws {
                    XCTAssertNotNil(d.meshes[b.mesh])
                    XCTAssertEqual(b.offset % 256, 0)
                    for i in 0..<b.count {
                        let offset = b.offset + 64 * i
                        XCTAssertTrue(plan.contains(location(offset)))
                        if data.loadUnaligned(fromByteOffset:offset+28,as:Float.self) == 71 {
                            lamps.append(plan.local(location(offset)))
                        }
                    }
                }
                for runway in plan.runways {
                    XCTAssertGreaterThan(lamps.filter { abs($0.y-runway.z)<0.01 }.count,70)
                    XCTAssertGreaterThan(lamps.filter { abs($0.y-runway.taxi)<0.01 }.count,70)
                    for end in [runway.start,runway.end] {
                        XCTAssertEqual(lamps.filter { abs(abs($0.x-end)-3)<0.01 &&
                            abs($0.y-runway.z)<runway.width }.count,9)
                    }
                }
                XCTAssertGreaterThan(lamps.filter { $0.y>0 }.count,12)
                XCTAssertLessThan(lamps.count,1200)
                for t in d.tracks {
                    XCTAssertNotNil(d.meshes[t.mesh])
                    XCTAssertEqual(t.offset % 256, 0)
                    let step = Double(t.period) / Double(t.count)
                    var previous = location(t.offset + 16 * (t.count - 1))
                    for i in 0..<t.count {
                        let p = location(t.offset + 16 * i)
                        XCTAssertTrue(plan.contains(p))
                        XCTAssertLessThan(simd_distance(previous, p) / step, t.mesh == "airliner" ? 33 : 10)
                        previous = p
                    }
                }
            }
        }
    }

    func testStandClearancesAndVehicleSeparation() throws {
        let original = try kit()
        for family in AirportPlan.Family.allCases {
            for seed: UInt32 in [0, 11, 32, 1847, .max] {
                let plan = AirportPlan(center: Point(-7600, 2380), elevation: 62, yaw: 3.26, seed: seed, family: family)
                var d = original
                var bytes = Data()
                plan.emit(to: &bytes, directory: &d)
                bytes.withUnsafeBytes { raw in
                    func position(_ offset: Int) -> Point {
                        let p = raw.baseAddress!.advanced(by: offset).assumingMemoryBound(to: Float.self)
                        return plan.local(Point(Double(p[0]), Double(p[2])))
                    }
                    // A 19.4 m circle around the origin covers the entire
                    // reusable jet, including both winglets and tailplanes.
                    var parked = [(point: Point, radius: Double)]()
                    for batch in d.draws where batch.mesh == "airliner" {
                        for j in 0..<batch.count {
                            let offset = batch.offset + 64 * j
                            let p = position(offset)
                            let radius = 19.4 * Double(raw.loadUnaligned(fromByteOffset: offset + 16, as: Float.self))
                            for other in parked {
                                XCTAssertGreaterThan(simd_distance(p, other.point), radius + other.radius + 6)
                            }
                            parked.append((p, radius))
                        }
                    }
                    XCTAssertFalse(parked.isEmpty)
                    let runwayTracks = d.tracks.filter { $0.mesh == "airliner" }
                    var previousEdge = -plan.halfSize.y
                    let front = parked.map { $0.point.y - $0.radius }.min()!
                    for (r, t) in zip(plan.runways, runwayTracks) {
                        let radius = 19.4 * Double(t.w)
                        XCTAssertGreaterThan(r.z - radius, previousEdge + 40)
                        previousEdge = r.taxi + radius
                        XCTAssertLessThan(previousEdge + 40, front)
                        for i in 0..<t.count {
                            let p = position(t.offset + 16 * i)
                            XCTAssertTrue((r.z - 0.1...r.taxi + 0.1).contains(p.y))
                            XCTAssertTrue((r.start...r.end).contains(p.x))
                        }
                    }
                    var minClearance = Double.infinity
                    for vehicle in d.tracks where vehicle.mesh != "airliner" {
                        let radius = hypot(Double(vehicle.w), Double(vehicle.d)) / 2
                        for i in 0..<vehicle.count {
                            let p = position(vehicle.offset + 16 * i)
                            if vehicle.mesh == "van" {
                                XCTAssertGreaterThan(abs(p.x), 1180)
                                for plane in parked where abs(plane.point.x - p.x) < 70 {
                                    let gap = simd_distance(plane.point, p) - radius - plane.radius
                                    minClearance = min(minClearance, gap)
                                }
                            } else {
                                XCTAssertGreaterThan(p.y - radius, 482)
                                XCTAssertLessThan(abs(p.x), 600)
                            }
                        }
                    }
                    XCTAssertTrue(minClearance.isFinite)
                    XCTAssertGreaterThan(minClearance, 10)
                }
            }
        }
    }
}
