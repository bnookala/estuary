import Metal
import simd
import XCTest
@testable import EstuaryKit

final class RouteTests: XCTestCase {
    private let a = Point(-3000,0), b = Point(3000,0)
    private func verify(_ route: Route,_ mode: Alignment,start: Double,end: Double) {
        XCTAssertEqual(route.samples.first!.level,start,accuracy:1e-6)
        XCTAssertEqual(route.samples.last!.level,end,accuracy:1e-6)
        for (p,q) in zip(route.samples,route.samples.dropFirst()) {
            let distance = simd_distance(p.point,q.point)
            XCTAssertGreaterThan(distance,0)
            XCTAssertLessThanOrEqual(abs(q.level-p.level),mode.grade*distance+1e-6)
            if q.water { XCTAssertGreaterThanOrEqual(min(p.level,q.level),24-1e-6) }
        }
    }

    func testCostsPerMetre() throws {
        func price(_ ground: Double) throws -> Double {
            let planner = RoutePlanner { _ in ground }
            let route = try XCTUnwrap(planner.profile([a,b],start:24,end:24))
            return route.cost/route.length
        }
        XCTAssertEqual(try price(23.38),1,accuracy:1e-6)
        XCTAssertEqual(try price(-6),10,accuracy:1e-6)
        XCTAssertEqual(try price(600),10,accuracy:1e-6)
    }

    func testGoAroundLakeAndRidge() throws {
        for barrier in [-16.0,320] {
            let planner = RoutePlanner { p in abs(p.x)<1190 && abs(p.y)<610 ? barrier:10 }
            let direct = try XCTUnwrap(planner.profile([a,b],start:10.24,end:10.24))
            let route = try XCTUnwrap(planner.route(a,b,start:10.24,end:10.24,depart:Point(1,0),arrive:Point(-1,0)))
            verify(route,.road,start:10.24,end:10.24)
            XCTAssertGreaterThan(route.length,direct.length)
            XCTAssertLessThan(route.cost,direct.cost)
            XCTAssertTrue(route.samples.allSatisfy { $0.ground==10 && !$0.water })
        }
    }

    func testUnavoidableCrossingKeepsClearanceAndJunctions() throws {
        let planner = RoutePlanner { p in abs(p.x)<360 ? -18:3 }
        let route = try XCTUnwrap(planner.route(a,b,start:3.24,end:3.24,depart:Point(1,0),arrive:Point(-1,0)))
        verify(route,.road,start:3.24,end:3.24)
        XCTAssertTrue(route.samples.contains { $0.water })
        XCTAssertLessThan(route.length,6050)
        // Never lift a dry junction above its connecting street.
        XCTAssertNil(planner.profile([Point(-420,0),b],start:3.24,end:3.24))
    }

    func testRailNeedsMoreClimbingDistanceThanRoad() throws {
        for mode in [Alignment.road,.railway] {
            let planner = RoutePlanner(mode:mode) { p in 10+(p.x+3000)*0.04 }
            let direct = planner.profile([a,b],start:10.24,end:250.24)
            XCTAssertEqual(direct==nil,mode == .railway)
            let route = try XCTUnwrap(planner.route(a,b,start:10.24,end:250.24,depart:Point(1,0),arrive:Point(-1,0)))
            verify(route,mode,start:10.24,end:250.24)
            XCTAssertGreaterThanOrEqual(route.length,240/mode.grade)
        }
    }

    func testNativeStreetAndTrackGeometry() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        let scene = try EstuaryScene(device:device)
        // Regression for the marsh and lakeside roads. Sample actual
        // triangles independently of the planner's own water classification.
        var overWater = 0.0
        for edge in scene.roads {
            let distance = simd_distance(edge.a,edge.b)
            let count = max(1,Int(ceil(distance/5)))
            for j in 0..<count {
                let p = edge.a+(edge.b-edge.a)*((Double(j)+0.5)/Double(count))
                if scene.ground(x:Float(p.x),z:Float(p.y)) < -3.18 {
                    overWater += distance/Double(count)
                }
            }
        }
        XCTAssertGreaterThan(overWater,200)
        XCTAssertLessThan(overWater,550)
        var rails = 0, roads = 0
        for draw in scene.directory.draws where draw.mesh=="surface" || draw.mesh=="block" {
            let data = scene.buffer.contents().advanced(by:draw.offset).assumingMemoryBound(to:Float.self)
            for i in 0..<draw.count {
                let kind = Int(data[16*i+7])
                if kind==7 { rails += 1 }
                else if kind==5 || (28...33).contains(kind) { roads += 1 }
                else { continue }
                let grade = abs(data[16*i+14])/data[16*i+6]
                XCTAssertLessThanOrEqual(grade,kind==7 ? 0.03:0.07)
            }
        }
        XCTAssertGreaterThan(rails,50)
        XCTAssertGreaterThan(roads,6000)
    }
}
