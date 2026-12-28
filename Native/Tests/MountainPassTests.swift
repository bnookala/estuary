import XCTest
import simd
@testable import EstuaryKit

final class MountainPassTests:XCTestCase {
    func testLargeDistrictCanReachARegionalRoadAcrossTheRidge() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (base,_) = try Directory.cruiseAssets(url:url,seed:1_336_986_964)
        let tile = try CruiseBake(-86341,row:-99662,directory:base)
        let roads = try XCTUnwrap(tile.directory.streetNetwork)
        // The nearest exits face the ridge. Before the shared search,
        // 1,164,876 m of streets could not reach an intercity pass.
        XCTAssertGreaterThan(roads.metroMetres,2_000_000)
        XCTAssertLessThan(roads.metroMetres-roads.servedMetres,100_000)
        let a = Point(6395.03,6183.98), b = Point(1079.68,1962.44)
        let path = try XCTUnwrap(roads.route(from:a,to:b))
        XCTAssertEqual(path.first,a)
        XCTAssertEqual(path.last,b)
        let length = zip(path,path.dropFirst()).reduce(0.0) { $0+simd_distance($1.0,$1.1) }
        XCTAssertLessThan(length,16_000)
        XCTAssertGreaterThan(length,simd_distance(a,b)*1.20)
    }
}
