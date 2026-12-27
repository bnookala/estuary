import Metal
import XCTest
import simd

@testable import EstuaryKit

final class UrbanPlanTests: XCTestCase {
    private func ring(_ points: [Point]) -> [RoadEdge] {
        points.indices.map { RoadEdge(a: points[$0], b: points[($0 + 1) % points.count], form: .street) }
    }

    func testBlockWalksAndActualBridgeAccess() throws {
        let west = Point(-60, 0)
        let east = Point(60, 0)
        let a = Point(-60, 360)
        let b = Point(60, 360)
        let roads = ring([west, east, b, a])
        let open = StreetNetwork(roads, hubs: [west])
        XCTAssertEqual(open.faces().count, 1)
        XCTAssertEqual(open.distance(to: east, along: roads[1]), 120)
        let closed = StreetNetwork(Array(roads.dropFirst()), hubs: [west])
        XCTAssertEqual(closed.faces().count, 0)
        XCTAssertEqual(closed.distance(to: east, along: roads[1]), 840)
        let cut = StreetNetwork(roads + [RoadEdge(a: a, b: east, form: .distributor)], hubs: [west])
        XCTAssertEqual(cut.faces().count, 2)
        XCTAssertEqual(cut.faces().reduce(0) { $0 + $1.area }, 120 * 360)
    }

    func testNotchAndRetainedCornerClipEntireWidth() throws {
        let edges = ring([
            .zero, Point(100, 0), Point(100, 80), Point(67, 80),
            Point(67, 30), Point(55, 30), Point(55, 80), Point(0, 80),
        ])
        let face = try XCTUnwrap(StreetNetwork(edges, hubs: [.zero]).faces().first)
        let side = Frontage(edges[0])
        XCTAssertLessThan(side.available(28, 57, 55, face, []), 25)
        XCTAssertEqual(side.available(24, 45, 55, face, []), 55)
        let old = [Point(12, 20), Point(29, 20), Point(29, 46), Point(12, 46)]
        XCTAssertLessThan(side.available(24, 45, 55, face, [old]), 20)
    }

    func testSmallPondOnLongAlignment() throws {
        let a = Point(-12000, 0)
        let b = Point(12000, 0)
        let east = Point(1, 0)
        let planner = RoutePlanner { p in blend(-6, 23.38, fade(25, 80, hypot(p.x - 9, p.y + 25))) }
        let route = try XCTUnwrap(planner.route(a, b, start: 24, end: 24, depart: east, arrive: -east))
        XCTAssertFalse(route.samples.contains { $0.water })
        XCTAssertLessThan(route.cost, 24500)
    }

    func testFittedPatternsAreReachable() throws {
        XCTAssertEqual(StreetPattern.fitted.count, 39)
        for (site, group) in Dictionary(grouping: StreetPattern.fitted, by: \.site) {
            let example = Directory.Stop(
                name: site, geo: "", family: "", x: 0, y: 0, z: 0, grade: 0, w: 0, d: 0, i: 1, camera: [])
            let options = Set((1...300).map { StreetPattern.choose(example, UInt32($0)).reference })
            XCTAssertEqual(options.count, group.count, site)
        }
    }

    func testNativeGrantsAndTerrain() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        let scene = try EstuaryScene(device: device)
        let port = scene.parcels.filter { $0.site == 0 }
        let side = port.filter { abs($0.axis.y) > 0.8 }.count
        let joined = scene.parcels.filter { $0.breaks.count > 2 }.count
        print("Planned grants", scene.parcels.count, "joined", joined, "port", port.count, "on side streets", side)
        XCTAssertGreaterThan(port.count, 1000)
        XCTAssertGreaterThan(side, port.count / 6)
        XCTAssertGreaterThan(joined, 100)
        XCTAssertTrue(scene.parcels.allSatisfy { $0.travel.isFinite && $0.edge.form.tier.frontage })
        let lots = scene.parcels
        let ids = Set(lots.map(\.id))
        XCTAssertEqual(ids.count, lots.count)
        for b in scene.buildingsByLot {
            XCTAssertLessThan(b.width, b.lot.width)
            XCTAssertLessThan(b.depth + b.setback, b.lot.depth)
            XCTAssertTrue(b.lot.id.parents.allSatisfy { !ids.contains($0) })
            if b.lot.breaks.count > 2 { XCTAssertEqual(b.lot.id.parents.count, 2) }
        }
        var offGrade = [Int: Int]()
        for parcel in scene.parcels where parcel.site > 0 {
            let site = scene.directory.stops[parcel.site]
            for p in parcel.corners {
                let difference = Double(scene.ground(x: Float(p.x), z: Float(p.y))) - site.elevation(p)
                if abs(difference) > 0.05 { offGrade[site.i, default: 0] += 1 }
            }
        }
        XCTAssertTrue(offGrade.isEmpty, "Off grade corners \(offGrade)")
    }

    func testDisjointFootprintsAndRepeatableSurvey() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        func inventory(_ seed: UInt32) throws -> [PlanID: Point] {
            let scene = try EstuaryScene(device: device, seed: seed)
            let plots = scene.buildingsByLot.sorted { $0.center.x < $1.center.x }
            let radius = plots.map { hypot($0.width, $0.depth) / 2 }
            let maximum = try XCTUnwrap(radius.max())
            func reach(_ p: BuildingPlan, _ axis: Point) -> Double {
                (abs(simd_dot(p.lot.axis, axis)) * p.width + abs(simd_dot(p.lot.inward, axis)) * p.depth) * 0.5
            }
            var collisions = 0
            for (i, a) in plots.enumerated() {
                for j in (i + 1)..<plots.count {
                    let b = plots[j]
                    let delta = b.center - a.center
                    if delta.x > radius[i] + maximum { break }
                    if abs(delta.y) > radius[i] + radius[j] { continue }
                    let axes = [a.lot.axis, a.lot.inward, b.lot.axis, b.lot.inward]
                    if axes.allSatisfy({ abs(simd_dot(delta, $0)) < reach(a, $0) + reach(b, $0) - 0.001 }) {
                        collisions += 1
                    }
                }
            }
            XCTAssertEqual(collisions, 0, "Overlapping planned footprints at seed \(seed)")
            return Dictionary(uniqueKeysWithValues: plots.map { ($0.lot.id, $0.center) })
        }
        let first = try inventory(1847)
        let other = try inventory(31)
        XCTAssertEqual(first.filter { $0.key.site == 0 }, other.filter { $0.key.site == 0 })
        XCTAssertTrue(first == (try inventory(1847)))
    }
}
