import Foundation
import XCTest
import simd
@testable import EstuaryKit

final class RailOverpassTests:XCTestCase {
    func testTripDistanceUsesLengthsAndRespectsCeiling() {
        let a = Point.zero, b = Point(300,0), c = Point(100,0)
        let d = Point(200,0), e = Point(150,200)
        // The indirect two-edge trip measures 500 m. The through road
        // happens to be drawn as three shorter sections.
        let edges = [a:[e,c], e:[b], c:[d], d:[b]]
        for limit in [200.0,700] {
            let metres = StreetNetworkMap.detour(a,b,limit:limit,neighbours:{ edges[$0] ?? [] })
            XCTAssertEqual(metres,min(limit,300),accuracy:0.001)
        }
    }

    func testOffCentreRailCorridorClearsBothEdgesAndMaintainsRoadGrade() throws {
        var planner = RoutePlanner(ground:{ _ in 5 })
        planner.minimumLevel = { (160...219).contains($0.x) ? 13.8 : -.infinity }
        let west = StreetNetworkMap.Anchor(p:.zero,y:5.265,district:0)
        let east = StreetNetworkMap.Anchor(p:Point(478,0),y:5.265,district:1)
        let f = StreetNetworkMap.Offer(a:west,b:east,length:478)
        let path = try XCTUnwrap(StreetNetworkMap.ramp(f,planner))
        for (a,b) in zip(path.samples,path.samples.dropFirst()) {
            XCTAssertLessThanOrEqual(abs(a.level-b.level),0.07*(b.distance-a.distance))
            if b.distance>=160 && a.distance<=219 {
                XCTAssertGreaterThanOrEqual(min(a.level,b.level),13.8)
            }
        }
    }

    func testSubdivisionTeesAvoidDetouringAroundTheFreightCorridor() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (base,_) = try Directory.cruiseAssets(url:url,seed:604_467_687)
        let tile = try CruiseBake(-2214,row:2871,directory:base)
        let network = try XCTUnwrap(tile.directory.streetNetwork)
        let start = Point(4271.97,6593.06)
        // Both crossings formerly required over three kilometres by road.
        for (end,limit) in [(Point(4481.17,6731.09),1150.0),(Point(4413.12,6372.29),1800.0)] {
            let path = try XCTUnwrap(network.route(from:start,to:end))
            XCTAssertEqual(path.first,start)
            XCTAssertEqual(path.last,end)
            let distance = zip(path,path.dropFirst()).reduce(0.0) { $0+simd_distance($1.0,$1.1) }
            XCTAssertLessThan(distance,limit)
        }
        XCTAssertFalse(network.collectorApproaches.isEmpty)
        // The narrow wedge at the yard retains a footpath, and no longer
        // contributes a parallel traffic lane.
        let a = Point(3247.09,7379.14), b = Point(3152.68,7318.77)
        XCTAssertFalse(network.edges.contains { ($0.a==a && $0.b==b) || ($0.a==b && $0.b==a) })
    }
}
