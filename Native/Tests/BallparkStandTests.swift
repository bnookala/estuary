import XCTest
import simd
@testable import EstuaryKit

final class BallparkStandTests:XCTestCase {
    func testBleachersAndAislesLeaveBothFoulLinesAndDugoutsClear() {
        for span in [60.0,69,81,82,93,128] {
            for seed:UInt32 in [0,16,57,.max] {
                let width = span+6
                let site = SiteModel.baseball(width:width,depth:width,seed:seed)
                let paths = site.parts.filter { $0.kind==52 }
                XCTAssertEqual(paths.count,span>=82 ? 4:2)
                XCTAssertEqual(paths.filter { abs($0.position.y-$0.depth/2+width/2)<1e-6 }.count,
                               span>=82 ? 2:1)
                let seats = site.parts.filter { $0.y==0.06 && $0.mesh=="block" && $0.width>1 }
                XCTAssertFalse(seats.isEmpty)
                for part in paths+seats {
                    let bounds = simd_abs(part.position)+part.extent
                    XCTAssertLessThanOrEqual(max(bounds.x,bounds.y),width/2+1e-6)
                    let side = part.position.x>0 ? 1.0 : -1.0
                    let outward = Point(side,-1)/sqrt(2)
                    let across = Point(-part.axis.y,part.axis.x)
                    let clearance = simd_dot(part.position-Point(0,-0.38*span),outward)
                        - abs(simd_dot(outward,part.axis))*part.width/2
                        - abs(simd_dot(outward,across))*part.depth/2
                    XCTAssertGreaterThan(clearance,0.106*span/sqrt(2)+1.6)
                }
            }
        }
    }
}
