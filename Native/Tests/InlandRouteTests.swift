import simd
import XCTest
@testable import EstuaryKit

final class InlandRouteTests: XCTestCase {
    func testFallingRiverKeepsBothDeckEndsAboveLocalStage() throws {
        func stage(_ p: Point) -> Double? { abs(p.x)<130 ? 120-0.012*p.x : nil }
        for mode in [Alignment.road,.railway] {
            var planner = RoutePlanner(mode:mode,waterLevel:stage) { p in
                (stage(p) ?? 120)-2
            }
            if mode == .railway { planner.trackOffset = RegionalRail.gaugeOffset }
            let route = try XCTUnwrap(planner.profile([Point(-1000,0),Point(1000,0)],start:119,end:119))
            XCTAssertTrue(route.usesStructure)
            XCTAssertTrue(route.samples.contains { $0.creek })
            XCTAssertFalse(route.samples.contains { $0.water })
            for (a,b) in zip(route.samples,route.samples.dropFirst()) {
                XCTAssertLessThanOrEqual(abs(a.level-b.level),mode.grade*simd_distance(a.point,b.point))
                for i in 0...16 {
                    let t = Double(i)/16
                    guard let surface = stage(a.point+(b.point-a.point)*t) else { continue }
                    XCTAssertTrue(b.creek)
                    XCTAssertGreaterThanOrEqual(blend(a.level,b.level,t),surface+8-1e-6)
                }
            }
        }
    }

    func testRiverCostAndImpossibleApproach() throws {
        for mode in [Alignment.road,.railway] {
            let planner = RoutePlanner(mode:mode,waterLevel:{ _ in 120 }) { _ in 115 }
            let points = [Point(0,0),Point(200,0)]
            let bridge = try XCTUnwrap(planner.profile(points,start:128,end:128))
            XCTAssertEqual(bridge.cost/bridge.length,10,accuracy:1e-7)
            XCTAssertNil(planner.profile(points,start:127,end:128))
        }
    }
}
