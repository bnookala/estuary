import XCTest
import simd
@testable import EstuaryKit

final class StreetWallSetbackTests:XCTestCase {
    private func terrace(_ previous:StreetWallSetback.Neighbour? = nil,
                         width:Double = 22,depth:Double = 26,height:Double = 23.25,
                         floors:Double = 4) -> StreetWallSetback? {
        StreetWallSetback.fit(center:.zero,axis:Point(0.6,0.8),width:width,
                             depth:depth,height:height,streetFloors:floors,previous:previous)
    }

    func testLowerNeighbourInformsStreetWallAndSetback() throws {
        for sign in [-1.0,1] {
            let previous = StreetWallSetback.Neighbour(center:Point(0.6,0.8)*(sign*22),width:16,height:10.1)
            let step = try XCTUnwrap(terrace(previous))
            XCTAssertEqual(step.wall,10.25,accuracy:0.01)
            XCTAssertLessThan(step.side*sign,0)
            XCTAssertEqual(abs(step.side)+step.width/2,11,accuracy:0.001)
            XCTAssertGreaterThan(step.rear,0)
            XCTAssertEqual(step.rear+step.depth/2,13,accuracy:0.001)
        }
    }

    func testUpperStoreysCannotRepeatTheShopEntrance() {
        let style = FacadeStyle.make(use:.shop,neighborhood:.downtown,seed:27,
                                     overrides:.init(entrance:.shopfront))
        let base = Int(-style.encoded().x), upper = Int(-style.encoded(upper:true).x)
        let doors = (7<<8) | (1<<14)
        XCTAssertEqual(base & doors,(3<<8) | (1<<14))
        XCTAssertEqual(upper,base & ~doors)
    }

    func testIsolatedAndConstrainedPlotsKeepTheirRoofEnvelope() throws {
        XCTAssertNil(terrace(width:12))
        XCTAssertNil(terrace(depth:12))
        XCTAssertNil(terrace(height:13.5))
        XCTAssertNil(terrace(height:43,floors:11))
        XCTAssertNil(terrace(height:60))
        let neighbour = StreetWallSetback.Neighbour(center:Point(60,80),width:16,height:10.1)
        let distant = try XCTUnwrap(terrace(neighbour,height:33))
        XCTAssertEqual(distant.side,0)
        XCTAssertEqual(distant.wall,16.75)
        for parents in 1...3 {
            let bay = distant.width/Double(parents)
            for seed:UInt32 in 1...64 {
                let roof = ShopFront.roofBay(width:bay,depth:distant.depth,height:33,ceiling:36,
                                             seed:seed,index:parents-1,industrial:false)
                XCTAssertLessThanOrEqual(roof.width,bay)
                XCTAssertLessThanOrEqual(abs(roof.shift)+roof.depth/2,distant.depth/2)
                XCTAssertLessThanOrEqual(roof.height,3)
            }
        }
    }
}
