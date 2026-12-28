import XCTest
import simd
@testable import EstuaryKit

final class GardenEdgeTests:XCTestCase {
    func testRearGardenRespectsExistingPlantingAndLotDepth() throws {
        let axis = Point(0.8,0.6), n = Point(-0.6,0.8)
        func garden(_ spare:Double, planted:Bool) -> GardenEdge.Lawn? {
            GardenEdge.fit(center:.zero,axis:axis,width:14,depth:18,spare:spare,
                           planted:planted,paving:.init(),ground:{ 6+simd_dot($0,n)*0.03 },
                           blocked:{ _ in false })
        }
        XCTAssertNil(garden(24,planted:true))
        XCTAssertNil(garden(5.9,planted:false))
        XCTAssertEqual(try XCTUnwrap(garden(7,planted:false)).pad.depth,7)
        for planted in [false,true] {
            let grass = try XCTUnwrap(garden(36,planted:planted))
            let z = simd_dot(grass.pad.center,n)
            XCTAssertEqual(z-grass.pad.depth/2,planted ? 31.35:9.35,accuracy:0.001)
            XCTAssertEqual(z+grass.pad.depth/2,45.35,accuracy:0.001)
            XCTAssertEqual(grass.rise,grass.pad.depth*0.03,accuracy:0.001)
        }
    }

    func testGardensAvoidPavementReservationsAndBrokenGround() throws {
        var paving = PavementSetbacks()
        func garden(_ ground:(Point)->Double,blocked:(Point)->Bool = { _ in false }) -> GardenEdge.Lawn? {
            GardenEdge.fit(center:.zero,axis:Point(1,0),width:12,depth:16,spare:27,
                           planted:false,paving:paving,ground:ground,blocked:blocked)
        }
        XCTAssertNil(garden({ 10+$0.y*0.09 }))
        XCTAssertNil(garden({ $0.y<14 ? 7:8 }))
        XCTAssertNil(garden({ _ in 7 },blocked:{ $0.y>32 }))
        paving.street(Point(-24,30),Point(24,30),halfWidth:5)
        let grass = try XCTUnwrap(garden({ _ in 7 }))
        XCTAssertLessThanOrEqual(grass.pad.center.y+grass.pad.depth/2,24)
    }
}
