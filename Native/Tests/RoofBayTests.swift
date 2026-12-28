import XCTest
@testable import EstuaryKit

final class RoofBayTests: XCTestCase {
    func testAmalgamationsKeepTitleBoundsAndRespectHeightLimits() {
        var pitched = 0, inset = 0, screened = 0
        for seed in UInt32(0)..<240 {
            let w = 2+Double(seed%24), d = 6+Double(seed%35)
            let h = seed%2==0 ? 14.0:26
            let limit = h+(seed%3==0 ? 1.81:4)
            for i in 0..<3 {
                let bay = ShopFront.roofBay(width:w,depth:d,height:h,ceiling:limit,
                                            seed:seed,index:i,industrial:false)
                XCTAssertGreaterThan(min(bay.width,bay.depth,bay.height),0)
                XCTAssertLessThanOrEqual(bay.width,w)
                XCTAssertLessThanOrEqual(abs(bay.shift)+bay.depth/2,d/2)
                XCTAssertLessThanOrEqual(h+bay.height,limit+0.0001)
                if bay.pitched {
                    XCTAssertLessThan(h,21)
                    XCTAssertLessThan(max(w,d),28)
                    pitched += 1
                } else if bay.height>2.65 {
                    XCTAssertGreaterThan(bay.shift,0)
                    inset += 1
                } else {
                    screened += 1
                }
            }
        }
        XCTAssertGreaterThan(min(pitched,inset,screened),0)
    }

    func testCanopyAndUpperBaysStayWithinTheSidewalkAllowance() {
        var upper = 0, terrace = 0
        for seed in UInt32(0)..<80 {
            guard let shop = ShopFront.model(width:24,depth:16,height:20,ceiling:24,
                                             activity:1,shop:true,joined:false,seed:seed) else {continue}
            XCTAssertLessThanOrEqual(shop.parts.count,10)
            for part in shop.parts {
                XCTAssertLessThanOrEqual(abs(part.position.x)+part.extent.x,12)
                XCTAssertLessThanOrEqual(abs(part.position.y)+part.extent.y,8.95)
                XCTAssertLessThanOrEqual(part.y+part.height,24)
                if part.kind==40 && part.y<19 {
                    XCTAssertGreaterThanOrEqual(part.y,3.4)
                    upper += 1
                } else if part.kind==40 {
                    terrace += 1
                }
            }
        }
        XCTAssertGreaterThan(min(upper,terrace),0)
    }
}
