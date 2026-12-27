import Foundation
import XCTest
import simd
@testable import EstuaryKit

final class CrossBankTests: XCTestCase {
    func testLocalApproachFromDunmerePeninsula() throws {
        // Before the local landing survey the closest graph path went
        // through 212 vertices and stretched more than seven kilometres.
        try check(seed:1_320_226_459, x:-5978, row:-2448,
                  a:Point(-5454,-9194), b:Point(-5453,-8691), limit:3600)
    }

    func testNorthfordTidalApproach() throws {
        // A river cut near sea level needs the longer marine ramps.
        try check(seed:604_467_687, x:-2214, row:2871,
                  a:Point(4006,-1270), b:Point(4345,-199), limit:5300)
    }

    private func check(seed:UInt32, x:Int, row:Int, a:Point, b:Point, limit:Double) throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (base,_) = try Directory.cruiseAssets(url:url,seed:seed)
        let tile = try CruiseBake(x,row:row,directory:base)
        let network = try XCTUnwrap(tile.directory.streetNetwork)
        let path = try XCTUnwrap(network.route(from:a,to:b))
        let distance = zip(path,path.dropFirst()).reduce(0.0) { $0+simd_distance($1.0,$1.1) }
        XCTAssertLessThan(distance,limit)
        XCTAssertGreaterThan(distance,0)
        XCTAssertLessThan(simd_distance(try XCTUnwrap(path.first),a),15)
        XCTAssertLessThan(simd_distance(try XCTUnwrap(path.last),b),15)
    }
}
