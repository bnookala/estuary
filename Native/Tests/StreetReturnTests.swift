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
        // Retiring that leg leaves a second loop around the last row
        // of houses. Its rear street and distributor should both go.
        let tip = Point(3901.24,6564.89)
        XCTAssertFalse(net.edges.contains { $0.a==tip || $0.b==tip })
        let second = try XCTUnwrap(net.turningCourts.first {
            simd_distance($0.center,Point(3845.48,6613.86))<26
        })
        let next = ApproachIndex.node(second.center)
        XCTAssertEqual(net.edges.filter { $0.a==next || $0.b==next }.count,1)
        try checkPath(net,mouth,Point(3769.46,6508.76),under:350)
        try checkPath(net,mouth,next,under:495)
    }

    func testConnectorCompletesTheStreetAcrossTwoAdjacentCorners() throws {
        let net = try network(2_977_756_056,8606,2960)
        let corner = Point(6887.82,4308.50), landing = Point(6874.88,4310.65)
        let left = Point(6796.55,4323.67), right = Point(7041.24,4283)
        XCTAssertFalse(net.edges.contains { $0.a==corner || $0.b==corner })
        let path = try XCTUnwrap(net.route(from:left,to:right))
        XCTAssertEqual(path,[left,landing,right])
        XCTAssertEqual(net.edges.filter { $0.a==landing || $0.b==landing }.count,4)
        try checkPath(net,landing,Point(6917,4260.54),under:150)
    }

    func testBridgeFeederLosesEmptyElbowButRetainsCrossingAndLocalAccess() throws {
        let net = try network(604_467_687,-2214,2871)
        let elbow = Point(3203.99,7472.62)
        XCTAssertFalse(net.edges.contains { $0.a==elbow || $0.b==elbow })
        let junction = Point(3221.57,7388.42)
        let landing = Point(3247.09,7379.14), avenue = Point(3134.54,7300.44)
        XCTAssertFalse(net.edges.contains { $0.a==junction || $0.b==junction })
        try checkPath(net,landing,Point(3117.73,7476.27),under:320)
        try checkPath(net,landing,Point(3298.45,7298.8),under:96)
        try checkPath(net,avenue,landing,under:144)
        let deck = Point(3250.3,7400.11)
        let path = try XCTUnwrap(net.route(from:avenue,to:deck))
        XCTAssertEqual(path.suffix(2),[landing,deck])
        let headings = zip(path,path.dropFirst()).map { simd_normalize($1-$0) }
        for (u,v) in zip(headings,headings.dropFirst()) {
            XCTAssertGreaterThan(simd_dot(u,v),0.84)
        }
    }
}
