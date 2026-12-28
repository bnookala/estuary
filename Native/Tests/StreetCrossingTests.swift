import Foundation
import simd
import XCTest
@testable import EstuaryKit

final class StreetCrossingTests: XCTestCase {
    func testBothForksMeetOneCrossingAndKeepAllSixDestinations() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (source,_) = try Directory.cruiseAssets(url:url,seed:495_112_982)
        let tile = try CruiseBake(6149,row:-11545,directory:source)
        let net = try XCTUnwrap(tile.directory.streetNetwork)
        let center = Point(3753.41,6990.94)
        var joints = [Point:[Point]]()
        for e in net.edges where e.kind == .metro {
            if simd_distance(e.a,center)<35 { joints[e.a,default:[]].append(e.b) }
            if simd_distance(e.b,center)<35 { joints[e.b,default:[]].append(e.a) }
        }
        XCTAssertEqual(joints.count,3)
        let arms = try XCTUnwrap(joints[center])
        XCTAssertEqual(arms.count,4)
        for (i,arm) in arms.enumerated() {
            let axis = simd_normalize(arm-center)
            for other in arms.prefix(i) {
                XCTAssertLessThan(simd_dot(axis,simd_normalize(other-center)),0.01)
            }
        }
        for (p,arms) in joints where p != center {
            XCTAssertEqual(arms.count,3)
            XCTAssertEqual(simd_distance(p,center),30,accuracy:0.01)
            XCTAssertTrue(arms.contains(center))
        }
        let ends = [Point(3889.82,7049.05),Point(3654.73,6863.12),Point(3852.88,6935.16),
                    Point(3606.02,6928.16),Point(3835.25,7092.13),Point(3672.69,7053.0)]
        for end in ends {
            let path = try XCTUnwrap(net.route(from:center,to:end))
            XCTAssertEqual(path.first,center)
            XCTAssertEqual(path.last,end)
            XCTAssertLessThan(zip(path,path.dropFirst()).reduce(0.0) {
                $0+simd_distance($1.0,$1.1)
            },200)
        }
    }
}
