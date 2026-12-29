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

    func testRunwayPavingSurvivesWhenBatchCentreFallsBehindCamera() throws {
        var directory=try kit(),bytes=Data()
        var batch=CivicBatch()
        batch.add("surface",Point(1010,15),0.30,0,2750,1,25,0x626564)
        batch.write(to:&bytes,directory:&directory)
        let draw=try XCTUnwrap(directory.draws.first)
        let extent=720+(draw.overhang ?? 0)
        XCTAssertGreaterThanOrEqual(extent,abs(1010-draw.x)+1375)
    }

    func testCompactPerimeterRoadClearsTheOuterRunway() throws {
        for family in AirportPlan.Family.allCases where !family.largeSite {
            let plan = AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:family)
            let field = Airfield(plan)
            let parts = field.assemble().model.parts
            let edge = try XCTUnwrap(plan.runways.map { $0.z - $0.width/2 }.min())
            let road = parts.filter {
                $0.mesh == "surface" && $0.color == field.asphalt && $0.depth == 8 && $0.extent.x > 1000
            }
            XCTAssertEqual(road.count,2,"\(family)")
            let fence = try XCTUnwrap(parts.filter { $0.color == 0x606862 }.map { $0.position.y }.min())
            XCTAssertEqual(fence,-plan.halfSize.y+30,accuracy:0.01)
            for lane in road {
                XCTAssertGreaterThanOrEqual(edge-lane.position.y-lane.extent.y,75,"\(family)")
                XCTAssertGreaterThan(lane.position.y-lane.extent.y,fence)
            }
        }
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
            XCTAssertEqual(plan.runways.count, family.largeSite ? (plan.crossingLayout == .parallel ? 2:plan.crossingLayout == .diagonal ? 3:4) : family == .satellites ? 3 : family == .piers ? 2 : 1)
            for strip in plan.runways {
                XCTAssertGreaterThan(strip.length, strip.isCrosswind ? 2000 : 2300)
                for station in [strip.start,strip.end] {
                    for side in [-1.0,1] {
                        let corner = strip.point(station,offset:side*strip.width/2)
                        XCTAssertTrue(plan.contains(plan.world(corner),margin:family.largeSite ? -200 : -150))
                    }
                }
            }
            func generate() -> (Data, Directory) {
                var d = original
                var bytes = Data()
                AirportPlan.installMeshes(to: &bytes, directory: &d)
                SiteModel.installRoofMeshes(to:&bytes,directory:&d)
                plan.emit(to: &bytes, directory: &d)
                return (bytes, d)
            }
            let (bytes, d) = generate()
            XCTAssertEqual(bytes, generate().0)
            XCTAssertTrue(layouts.insert(bytes).inserted)
            XCTAssertTrue(d.draws.contains { $0.mesh == "airliner" })
            XCTAssertGreaterThanOrEqual(d.tracks.filter { $0.mesh == "airliner" }.count,3)
            XCTAssertTrue(d.tracks.contains { $0.mesh == "coach" })
            bytes.withUnsafeBytes { data in
                func location(_ offset: Int) -> Point {
                    let v = data.baseAddress!.advanced(by: offset).assumingMemoryBound(to: Float.self)
                    return Point(Double(v[0]), Double(v[2]))
                }
                var lights = [Int:Set<String>]()
                for b in d.draws {
                    XCTAssertNotNil(d.meshes[b.mesh])
                    XCTAssertEqual(b.offset % 256, 0)
                    for i in 0..<b.count {
                        let offset = b.offset + 64 * i
                        XCTAssertTrue(plan.contains(location(offset)))
                        let kind = Int(data.loadUnaligned(fromByteOffset:offset+28,as:Float.self))
                        if kind == 67 || kind == 68 || kind == 71 {
                            lights[kind,default:[]].insert(b.mesh)
                        }
                    }
                }
                // Keep optical quads, illuminated signs and physical fixtures
                // distinct from the animated street meshes in the same scene.
                XCTAssertEqual(lights[67],["surface"])
                XCTAssertEqual(lights[68],["block","signStroke"])
                XCTAssertEqual(lights[71],["block","drum"])
                for t in d.tracks {
                    XCTAssertNotNil(d.meshes[t.mesh])
                    XCTAssertEqual(t.offset % 256, 0)
                    let flight = t.mesh == "airliner"
                    let step = flight ? 0.5 : Double(t.period) / Double(t.count)
                    if flight {
                        XCTAssertNotNil(t.flightStart)
                        XCTAssertGreaterThan(t.period,Float(t.count-1)/2)
                    }
                    var previous = location(t.offset + 16 * (flight ? 0:t.count-1))
                    for i in 0..<t.count {
                        let p = location(t.offset + 16 * i)
                        let y = Double(data.loadUnaligned(fromByteOffset:t.offset+16*i+4,as:Float.self))
                        if !flight || y < plan.elevation+2 { XCTAssertTrue(plan.contains(p)) }
                        XCTAssertLessThan(simd_distance(previous,p)/step,flight ? 90:10)
                        previous = p
                    }
                }
            }
        }
    }

    func testComponentSchedulesMatchTheAssembledAirports() {
        // The counts refer to contact stands, not occupancy or remote stands.
        let schedules: [(AirportPlan.Family, Int, [String], Int, Int, Int)] = [
            (.regional, 1, [""], 4, 14, 4),
            (.crescent, 1, [""], 8, 33, 6),
            (.piers, 2, ["L", "R"], 16, 36, 7),
            (.satellites, 3, ["L", "C", "R"], 26, 41, 8)
        ]
        for (family, halls, suffixes, exits, stands, sheds) in schedules {
            let plan = AirportPlan(center:.zero, elevation:0, yaw:0, seed:1847, family:family)
            let schedule = plan.layout
            let parts = plan.model().parts
            XCTAssertEqual(schedule.terminals.count,halls)
            XCTAssertEqual(schedule.primaryStands,stands)
            XCTAssertEqual(schedule.contactStands,stands + 2)
            XCTAssertEqual(parts.filter { $0.mesh=="drum" && $0.width==4.6 }.count,stands + 2)
            XCTAssertEqual(parts.filter { $0.kind==13 && $0.depth==109 }.count,sheds)
            XCTAssertEqual(parts.filter { $0.kind==13 && $0.depth==105 }.count,schedule.warehouses)
            XCTAssertEqual(plan.runways.map(\.suffix),suffixes)
            XCTAssertEqual(plan.runways.map(\.reverseSuffix),Array(suffixes.reversed()))
            XCTAssertEqual(plan.runways.reduce(0) { $0+$1.exits+$1.rapidExits },exits)
            for strip in plan.runways {
                XCTAssertTrue(parts.contains { $0.mesh=="surface" && $0.position==Point(strip.x,strip.z)
                    && $0.width==strip.length && $0.depth==strip.width })
                // The parallel meets the two swept bends 46 m before
                // their 80 m threshold entries. No dead-end pavement.
                // A one-way middle section can divide the parallel into
                // three pieces. Check both ends and every joint for gaps.
                let segments = parts.filter {
                    $0.mesh=="surface" && $0.color==0x626564 && $0.depth==25 &&
                    abs($0.axis.y)<0.0001 && abs($0.position.y-strip.taxi)<0.01
                }.map { ($0.position.x-$0.width/2, $0.position.x+$0.width/2) }
                 .sorted { $0.0 < $1.0 }
                var edge = strip.start+126-2.05
                XCTAssertEqual(segments.first?.0 ?? .infinity,edge,accuracy:0.01)
                for (left,right) in segments {
                    XCTAssertLessThanOrEqual(left,edge+0.01)
                    edge = max(edge,right)
                }
                XCTAssertEqual(edge,strip.end-126+2.05,accuracy:0.01)
            }
            for hall in schedule.terminals {
                XCTAssertTrue(parts.contains { $0.kind==40 && $0.position==Point(hall.x,418)
                    && $0.width==hall.width && $0.height==hall.height })
            }
            for (a,b) in zip(schedule.terminals,schedule.terminals.dropFirst()) {
                XCTAssertGreaterThan(b.left-a.right,50)
            }
            for pier in schedule.piers {
                XCTAssertTrue(schedule.terminals.contains { pier.x-24 >= $0.left && pier.x+24 <= $0.right })
            }
            // All bridges reach an actual hall and pass over the bus lanes.
            for bridge in parts where bridge.kind==2 && bridge.depth==148 {
                XCTAssertTrue(schedule.terminals.contains {
                    bridge.position.x-bridge.extent.x >= $0.left && bridge.position.x+bridge.extent.x <= $0.right
                })
                XCTAssertLessThan(bridge.position.y-bridge.extent.y,466.5)
                XCTAssertGreaterThan(bridge.y,7)
            }
        }
    }

    func testSeedChangesStandCountWithoutMovingThePublicEntrance() {
        for family in [AirportPlan.Family.regional,.piers,.satellites] {
            let plans = (0..<20).map {
                AirportPlan(center:.zero,elevation:5,yaw:0.9,seed:UInt32($0),family:family)
            }
            XCTAssertGreaterThan(Set(plans.map { $0.layout.contactStands }).count,1)
            XCTAssertEqual(Set(plans.map(\.access)).count,1)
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
                    // Only the airborne legs may extend past the graded
                    // airport. Ground movements clear parked wingtips.
                    for t in runwayTracks {
                        let radius = 19.4 * Double(t.w)
                        for i in 0..<t.count {
                            let at = t.offset+16*i
                            let altitude = Double(raw.loadUnaligned(fromByteOffset:at+4,as:Float.self))
                            let p = position(at)
                            if altitude>plan.elevation+3 {
                                XCTAssertTrue(plan.activeRunways.contains { abs($0.z-p.y)<0.02 })
                            } else {
                                XCTAssertTrue(plan.contains(plan.world(p)))
                                for jet in parked where abs(p.x-jet.point.x)<65 {
                                    XCTAssertGreaterThan(simd_distance(p,jet.point),radius+jet.radius+1)
                                }
                            }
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
                                if family.hasCore || family == .starfish {
                                    let clearance = family == .starfish ? 100.0 : 35
                                    for plane in parked {
                                        let gap = simd_distance(plane.point, p) - radius - plane.radius
                                        XCTAssertGreaterThan(gap, clearance)
                                    }
                                }
                                if !family.hasCore {
                                    XCTAssertGreaterThan(p.y - radius, 482)
                                }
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
