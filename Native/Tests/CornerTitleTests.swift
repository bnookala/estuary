import XCTest
import simd
@testable import EstuaryKit

final class CornerTitleTests:XCTestCase {
    func testBothEndsRespectAnOffCenterHouseOnTheOppositeRow() throws {
        let u = Point(0.8,0.6), v = Point(-u.y,u.x)
        let lot = [Point(-25,-19),Point(23,-19),Point(20,19),Point(-27,19)].map {
            CitySurvey.Vertex(p:u*$0.x+v*$0.y,incoming:0)
        }
        let row = [
            StreetCourt.Lot(center: -v*9,axis:u,width:18,depth:12,road:0,seed:1,
                            urban:true,title:.init(lo:-18,hi:18)),
            StreetCourt.Lot(center:v*9+u,axis:-u,width:14,depth:12,road:1,seed:2,
                            urban:false,title:.init(lo:-11,hi:15))
        ]
        // The urban wall is outermost, but each of the two private
        // gardens reaches farther than that wall on the opposite row.
        for sign in [-1.0,1.0] {
            let out = u*sign
            let strip = CornerGarden.band(lot,row:row,outward:out)
            let edge = try XCTUnwrap(strip.map { simd_dot($0.p,out) }.min())
            XCTAssertEqual(edge,sign>0 ? 12:14,accuracy:0.0001)
        }
    }

    func testPrivateBoundaryCanLeaveTooLittleSpaceForACorner() {
        let lot = [Point(-20,-18),Point(14,-18),Point(13,18),Point(-20,18)].map {
            CitySurvey.Vertex(p:$0,incoming:0)
        }
        let row = [
            StreetCourt.Lot(center:Point(0,-9),axis:Point(1,0),width:18,depth:12,road:0,seed:1,urban:true),
            StreetCourt.Lot(center:Point(0,9),axis:Point(-1,0),width:14,depth:12,road:1,seed:2,
                            urban:false,title:.init(lo:-12,hi:9))
        ]
        XCTAssertTrue(CornerGarden.band(lot,row:row,outward:Point(1,0)).isEmpty)
    }
}
