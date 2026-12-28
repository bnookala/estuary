import XCTest
import simd
@testable import EstuaryKit

final class CornerGardenTests: XCTestCase {
    func testBothRowsSetTheLimitOfAnAngledEndGarden() throws {
        let axis = Point(0.8,0.6), side = Point(-axis.y,axis.x)
        let strip = [Point(-40,-20),Point(46,-20),Point(39,20),Point(-40,20)].map {
            CitySurvey.Vertex(p:axis*$0.x+side*$0.y,incoming:0)
        }
        let row = [
            StreetCourt.Lot(center:axis*20-side*9,axis:axis,width:20,depth:12,road:0,seed:1,urban:true),
            StreetCourt.Lot(center:axis*23+side*9,axis:-axis,width:18,depth:12,road:1,seed:2,urban:false)
        ]
        let garden = CornerGarden.band(strip,row:row,outward:axis)
        XCTAssertEqual(garden.count,4)
        let extent = garden.map { simd_dot($0.p,axis) }
        XCTAssertEqual(try XCTUnwrap(extent.min()),32,accuracy:0.001)
        XCTAssertEqual(try XCTUnwrap(extent.max()),46,accuracy:0.001)
        XCTAssertTrue(CornerGarden.band(strip,row:row,outward:-axis).isEmpty)
    }

    func testSingleRowFollowsRearWallsAndPreservesLoadingCourt() throws {
        let lot = [Point(-20,-12),Point(20,-12),Point(20,21),Point(-20,34)].map {
            CitySurvey.Vertex(p:$0,incoming:0)
        }
        let shop = StreetCourt.Lot(center:.zero,axis:Point(1,0),width:12,depth:14,
                                   road:0,seed:1,urban:true,loading:9)
        let band = CornerGarden.rearBand(lot,house:shop,span:.init(lo:-7,hi:6))
        XCTAssertEqual(band.count,4)
        for v in band {
            XCTAssertGreaterThanOrEqual(v.p.y,16-0.0001)
            XCTAssertTrue((-7.0001...6.0001).contains(v.p.x))
        }
    }
}
