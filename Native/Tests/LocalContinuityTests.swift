import Foundation
import XCTest
import simd
@testable import EstuaryKit

final class LocalContinuityTests: XCTestCase {
    private func network(_ seed:UInt32, _ x:Int, _ row:Int) throws -> StreetNetworkMap {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Assets/Port.esk")
        let (source,_) = try Directory.cruiseAssets(url:url,seed:seed)
        let tile = try CruiseBake(x,row:row,directory:source)
        return try XCTUnwrap(tile.directory.streetNetwork)
    }

    private func check(_ network:StreetNetworkMap,_ a:Point,_ b:Point,within metres:Double) throws {
        let path = try XCTUnwrap(network.route(from:a,to:b))
        XCTAssertLessThan(simd_distance(try XCTUnwrap(path.first),a),25)
        XCTAssertLessThan(simd_distance(try XCTUnwrap(path.last),b),25)
        var length = 0.0
        for (p,q) in zip(path,path.dropFirst()) { length += simd_distance(p,q) }
        XCTAssertLessThan(length,metres)
    }

    func testHillsideCollectorContinuesAcrossTheTee() throws {
        // The route between this tee and the visible row of homes used to
        // go over 7 km around the hillside for a 198 m gap on dry land.
        try check(network(148_447_388,1086,-2890),Point(-10184.07,8926.86),Point(-10184.35,8729.26),within:450)
    }

    func testTownPerimeterConnectsToNewerSubdivision() throws {
        // The two street systems already shared a regional network. The
        // route still took a 5.7 km detour around the town and freight yard.
        let town = try network(604_467_687,-2214,2871)
        try check(town,Point(4112.34,7680.60),Point(4519.21,7735.92),within:1200)

        // At the other end of town one neighborhood is across the
        // freight line, another is behind a short gap between local tees.
        // Neither trip should go around the entire rail yard.
        let square = Point(3138.19,7970.99)
        try check(town,square,Point(2715.51,8265.30),within:850)
        try check(town,square,Point(3298.45,7298.80),within:950)
        // Check the approaches separately so a shortcut to a different
        // block cannot mask the loss of the link over the tracks.
        try check(town,Point(3360.84,7717.86),Point(3247.09,7379.14),within:650)
    }
}
