import XCTest
@testable import EstuaryKit

final class ShopFrontTests:XCTestCase {
    func testCivicFrontagesPreserveLotsAndRoofs() {
        var active = 0
        for i in 0..<200 {
            let w = 8+Double(i%39), d = 7.5+Double(i%33)
            let h = 5+Double(i%24), joined = i%3==1, shop = i%4 != 0
            let ceiling = h+(i%7==0 ? 0:3)
            func model(_ activity:Double) -> SiteModel? {
                ShopFront.model(width:w,depth:d,height:h,ceiling:ceiling,activity:activity,
                                shop:shop,joined:joined,seed:UInt32(i))
            }
            XCTAssertNil(model(0))
            guard let site = model(0.85) else { continue }
            active += 1
            XCTAssertEqual(site.parts,model(0.85)?.parts)
            XCTAssertFalse(site.parts.isEmpty)
            XCTAssertLessThanOrEqual(site.parts.count,10)
            for p in site.parts {
                XCTAssertLessThanOrEqual(abs(p.position.x)+p.extent.x,w/2)
                XCTAssertLessThanOrEqual(p.position.y+p.extent.y,d/2)
                XCTAssertGreaterThanOrEqual(p.position.y-p.extent.y,-d/2-0.95)
                XCTAssertLessThanOrEqual(p.y+p.height,ceiling)
                if p.position.y-p.extent.y < -d/2 {
                    XCTAssertTrue(shop)
                    XCTAssertEqual(p.level,1)
                } else {
                    XCTAssertFalse(joined)
                    XCTAssertGreaterThanOrEqual(p.y,h-0.05)
                }
            }
        }
        XCTAssertGreaterThan(active,100)
        XCTAssertLessThan(active,200)
    }
}
