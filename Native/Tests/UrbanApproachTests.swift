import XCTest
import simd
@testable import EstuaryKit

final class UrbanApproachTests:XCTestCase {
    func testOffsetRoofBaysOnBothApproachesShareLowestLimit() {
        let airport = AirportPlan(center:Point(-381,233),elevation:46,yaw:1.15,seed:731,family:.regional)
        for side in [-1.0,1] {
            let center = airport.world(Point(side*3210,100))
            let dx = Point(12,18), dz = Point(-9,6)
            let limit = UrbanFabric.approachLimit(airport,center:center,dx:dx,dz:dz)
            let corners = [center+dx+dz,center+dx-dz,center-dx+dz,center-dx-dz]
            let nearest = corners.map { abs(airport.local($0).x) }.min()!
            XCTAssertEqual(limit,57+(nearest-2310)*0.028,accuracy:0.0001)
            // A joined terrace can place a gable over either of two former titles.
            for shift in [-0.5,0.5] {
                let along = abs(airport.local(center+dx*shift).x)
                XCTAssertLessThanOrEqual(limit,57+(along-2310)*0.028)
            }
        }
    }

    func testFootprintEnteringTheCorridorFromOutside() {
        let field = AirportPlan(center:.zero,elevation:11,yaw:0,seed:121,family:.piers)
        func limit(_ x:Double,_ z:Double) -> Double {
            UrbanFabric.approachLimit(field,center:Point(x,z),dx:Point(17,0),dz:Point(0,9))
        }
        XCTAssertEqual(limit(2900,1226),22+(2883-2310)*0.028,accuracy:0.0001)
        XCTAssertEqual(limit(7108,1100),22+(7091-2310)*0.028,accuracy:0.0001)
        XCTAssertEqual(limit(2900,1230),.infinity)
        XCTAssertEqual(limit(7118,1100),.infinity)
    }
}
