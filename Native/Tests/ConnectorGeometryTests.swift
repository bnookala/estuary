import Foundation
import simd
import XCTest
@testable import EstuaryKit

final class ConnectorGeometryTests: XCTestCase {
    func testNewStreetMustClearThePavement() {
        let a = Point(0,0), b = Point(160,0)
        func conflict(_ u:Point,_ v:Point) -> Bool {
            StreetNetworkMap.conflicts(a,b,with:.init(u,v,.metro),clearance:12)
        }
        XCTAssertTrue(conflict(a,Point(100,6)))
        XCTAssertTrue(conflict(Point(100,-4),b))
        XCTAssertTrue(conflict(Point(150,9),Point(65,8)))
        XCTAssertTrue(conflict(Point(75,8),Point(75,-8)))
        XCTAssertTrue(conflict(Point(71,79),Point(71,6)))
        XCTAssertFalse(conflict(Point(15,25),Point(155,25)))
        XCTAssertFalse(conflict(Point(-70,0),a))
        XCTAssertFalse(conflict(b,Point(160,-10)))
        XCTAssertFalse(conflict(Point(-40,-40),Point(-4,-4)))
    }

    func testRoutingToleratesOnlyRoundoffAtProjectedTees() throws {
        let a = Point.zero,b = Point(100,0)
        let hit = try XCTUnwrap(StreetNetworkMap.intersection(a,b,Point(100+1e-10,-10),Point(100+1e-10,10)))
        XCTAssertEqual(hit.0,1)
        XCTAssertNil(StreetNetworkMap.intersection(a,b,Point(100.01,-10),Point(100.01,10)))
    }

    func testLarkhillReusesTheLaneByThePlayingField() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (source,_) = try Directory.cruiseAssets(url:url,seed:148_447_388)
        let tile = try CruiseBake(1085,row:-2890,directory:source)
        let network = try XCTUnwrap(tile.directory.streetNetwork)
        let a = Point(-6907.25,-1244.75), b = Point(-6900.73,-1216.75)
        let path = try XCTUnwrap(network.route(from:a,to:b))
        XCTAssertEqual(path.first,a)
        XCTAssertEqual(path.last,b)
        XCTAssertLessThan(zip(path,path.dropFirst()).reduce(0.0) { $0+simd_distance($1.0,$1.1) },45)
        let old = Point(-6809.14,-1494.78)
        XCTAssertFalse(network.edges.contains { $0.kind == .connector && ($0.a == old || $0.b == old) })
        XCTAssertGreaterThan(network.servedMetres,network.metroMetres*0.99)
    }
}
