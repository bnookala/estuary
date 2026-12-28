import simd
import XCTest
@testable import EstuaryKit

final class CampusFrontageTests: XCTestCase {
    func testRangesStepDownByLibraryAndRespondToStreet() throws {
        func campus(_ floors:Int) -> SiteModel {
            .university(width:132,depth:90,seed:12,streetFloors:floors)
        }
        let low = campus(2), high = campus(7)
        func wings(_ model:SiteModel) -> [SiteModel.Part] {
            model.parts.filter { $0.mesh=="block" && $0.width==16 && $0.y==0 && $0.depth>18 }
        }
        XCTAssertEqual(wings(low).count,6)
        XCTAssertEqual(wings(high).count,6)
        for (a,b) in zip(wings(low),wings(high)) {
            XCTAssertEqual(a.position,b.position)
            XCTAssertGreaterThan(b.height,a.height)
        }
        let range = wings(high)
        XCTAssertGreaterThan(try XCTUnwrap(range.first).height,try XCTUnwrap(range.dropFirst(2).first).height)
        let gate = try XCTUnwrap(low.parts.first { $0.mesh=="pyramid" })
        XCTAssertGreaterThan(try XCTUnwrap(high.parts.first { $0.mesh=="pyramid" }).y,gate.y)
        XCTAssertEqual(campus(0).parts,SiteModel.university(width:132,depth:90,seed:12).parts)
    }

    func testGardensRespectThePlotAndLeaveGateOpen() {
        for width in [98.0,132,143.99,144,198] {
            for depth in [65.0,93.5,124] {
                for floors in [1,5,12] {
                    for seed:UInt32 in [0,9,16] {
                        let model = SiteModel.university(width:width,depth:depth,seed:seed,
                                                         parkingAccess:seed != 16,streetFloors:floors)
                        for part in model.parts {
                            let far = simd_abs(part.position)+part.extent
                            XCTAssertLessThanOrEqual(far.x,width/2+0.001)
                            XCTAssertLessThanOrEqual(far.y,depth/2+0.001)
                            XCTAssertGreaterThan(min(part.width,part.height,part.depth),0)
                            if part.mesh != "surface" && part.y<5 && part.position.y-part.extent.y < -depth/2+12 {
                                XCTAssertGreaterThanOrEqual(abs(part.position.x)-part.extent.x,2.5-0.001)
                            }
                        }
                    }
                }
            }
        }
    }
}
