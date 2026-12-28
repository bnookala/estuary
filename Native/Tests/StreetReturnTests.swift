import Foundation
import simd
import XCTest
@testable import EstuaryKit

final class StreetReturnTests:XCTestCase {
    private func network(_ seed:UInt32,_ x:Int,_ row:Int) throws -> StreetNetworkMap {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (src,_) = try Directory.cruiseAssets(url:url,seed:seed)
        let tile = try CruiseBake(x,row:row,directory:src)
        return try XCTUnwrap(tile.directory.streetNetwork)
    }

    private func checkPath(_ net:StreetNetworkMap,_ start:Point,_ end:Point,under limit:Double) throws {
        let path = try XCTUnwrap(net.route(from:start,to:end))
        XCTAssertEqual(path.first,start)
        XCTAssertEqual(path.last,end)
        XCTAssertLessThan(zip(path,path.dropFirst()).reduce(0.0) {
            $0+simd_distance($1.0,$1.1)
        },limit)
    }

    func testPointedReturnKeepsTheFrontageAndAnAlternateRoute() throws {
        let net = try network(495_112_982,6149,-11545)
        let apex = Point(4072.16,6637.69)
        let mouth = Point(4000.08,6551.79)
        // Both roads once doubled back through the sharp tip of a block.
        // Only one faces the houses. It must remain a connected access.
        let court = try XCTUnwrap(net.turningCourts.first { simd_distance($0.center,apex)<32 })
        XCTAssertFalse(court.industrial)
        let end = ApproachIndex.node(court.center)
        XCTAssertEqual(net.edges.filter { $0.a==end || $0.b==end }.count,1)
        XCTAssertFalse(net.edges.contains { $0.a==apex || $0.b==apex })
        try checkPath(net,mouth,end,under:113)
        try checkPath(net,mouth,Point(3901.24,6564.89),under:495)
    }

    func testBridgeFeederLosesEmptyElbowButRetainsCrossingAndLocalAccess() throws {
        let net = try network(604_467_687,-2214,2871)
        let elbow = Point(3203.99,7472.62)
        XCTAssertFalse(net.edges.contains { $0.a==elbow || $0.b==elbow })
        let junction = Point(3221.57,7388.42)
        try checkPath(net,junction,Point(3117.73,7476.27),under:320)
        try checkPath(net,junction,Point(3247.09,7379.14),under:28)
    }
}
