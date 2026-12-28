import XCTest
@testable import EstuaryKit

final class HighStreetTests:XCTestCase {
    func testEachGlazedTenancyHasItsOwnEntry() throws {
        for seed:UInt32 in 1...25 {
            guard let model = ShopFront.model(width:30,depth:18,height:15,ceiling:22,
                                             activity:1,shop:true,joined:false,seed:seed) else { continue }
            let panes = model.parts.filter { $0.depth==0.14 }
            XCTAssertEqual(panes.count,3)
            for pane in panes {
                let code = Int(-pane.wall.x)
                XCTAssertTrue(code & (1<<14) != 0)
                XCTAssertEqual((code>>8) & 7,3)
                XCTAssertEqual(pane.level,1)
            }
        }
    }

    func testShopWindowsFollowWalkableCommercialStreets() {
        func activity(_ main:Bool = true, jobs:Double = 0.55, walk:Double = 0, relief:Double = 0.1,
                      curb:(Double)->Double? = { _ in 2.5 }) -> Double {
            ShopFront.streetActivity(jobs:jobs,walk:walk,corridor:0.22,main:main,
                                     width:19,relief:relief,curb:curb)
        }
        XCTAssertGreaterThan(activity(),0)
        XCTAssertEqual(activity(false),0)
        XCTAssertEqual(activity(jobs:0.1),0)
        XCTAssertGreaterThan(activity(false,walk:0.9),0)
        XCTAssertEqual(activity(relief:0.8),0)
        XCTAssertEqual(activity { $0>0 ? nil:2 },0)
        XCTAssertEqual(activity { $0>0 ? 3.8:2 },0)
        XCTAssertEqual(activity { _ in 0.9 },0)
        XCTAssertEqual(activity { _ in 7 },0)
    }
}
