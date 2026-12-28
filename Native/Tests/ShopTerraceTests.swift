import XCTest
@testable import EstuaryKit

final class ShopTerraceTests:XCTestCase {
    func testSplitGardenLeavesAnAisleEvenAtMinimumWidth() {
        for (w,d) in [(14.0,15.0),(19.0,12.0),(32.0,31.0)] {
            var split = 0
            for seed:UInt32 in 1...64 {
                var site = SiteModel(width:w,depth:d,seed:seed)
                var rng = CitySurvey.Random(state:seed)
                ShopFront.terrace(&site,at:11,rng:&rng)
                guard let seat = site.parts.first(where: { $0.mesh=="bench" && $0.yaw != 0 }) else { continue }
                split += 1
                let stair = site.parts[1]
                let sign = stair.position.x>0 ? 1.0 : -1.0
                let beds = site.parts.filter { $0.kind==4 }
                XCTAssertEqual(beds.count,2)
                let outer = beds[0], front = beds[1]
                XCTAssertGreaterThan(sign*(seat.position.x-outer.position.x)-seat.extent.x-outer.extent.x,0.3)
                XCTAssertGreaterThan(sign*(front.position.x-seat.position.x)-seat.extent.x-front.extent.x,2)
                XCTAssertGreaterThan(sign*(stair.position.x-seat.position.x)-seat.extent.x-stair.extent.x,2)
                XCTAssertLessThan(abs(outer.position.y)+outer.extent.y,d/2-1.4)
            }
            XCTAssertGreaterThan(split,0)
            XCTAssertLessThan(split,64)
        }
    }

    func testTerraceEdgesAndAccess() throws {
        var singles = 0, corners = 0, benches = 0
        for seed:UInt32 in 1...160 {
            let w = 14+Double(seed%29), d = 12+Double(seed%23)
            var site = SiteModel(width:w,depth:d,seed:seed)
            var rng = CitySurvey.Random(state:seed)
            ShopFront.terrace(&site,at:15,rng:&rng)
            let deck = site.parts[0], stair = site.parts[1]
            XCTAssertEqual(deck.kind,52)
            XCTAssertTrue(Int(-stair.wall.x) & (1<<14) != 0)
            XCTAssertLessThanOrEqual(site.parts.count,5)
            for p in site.parts.dropFirst() {
                XCTAssertGreaterThanOrEqual(p.y,deck.y+deck.height-0.001)
                XCTAssertLessThanOrEqual(abs(p.position.x)+p.extent.x,deck.width/2)
                XCTAssertLessThanOrEqual(abs(p.position.y)+p.extent.y,deck.depth/2)
                XCTAssertLessThanOrEqual(p.y+p.height,17.5)
                if p.mesh=="bench" { benches += 1 }
            }
            let beds = site.parts.filter { $0.kind==4 }
            let cover = beds.reduce(0.0) { $0+$1.width*$1.depth } / (deck.width*deck.depth)
            XCTAssertGreaterThan(cover,0.12)
            XCTAssertLessThan(cover,0.60)
            if beds.count==1 { singles += 1 }
            if beds.count==2 { corners += 1 }
            for p in site.parts.dropFirst(2) {
                // Clear a two-metre landing and an aisle across to the centre.
                let side = stair.position.x>0 ? 1.0 : -1.0
                let outside = side*p.position.x+p.extent.x < -1 ||
                    p.position.y+p.extent.y < stair.position.y-stair.extent.y-2
                if p.mesh=="bench" {
                    XCTAssertGreaterThan(abs(stair.position.x)-p.extent.x,1.8)
                    for bed in beds {
                        XCTAssertTrue(abs(p.position.x-bed.position.x)>p.extent.x+bed.extent.x ||
                                      abs(p.position.y-bed.position.y)>p.extent.y+bed.extent.y)
                    }
                } else { XCTAssertTrue(outside) }
            }
        }
        XCTAssertGreaterThan(min(singles,corners,benches),0)
    }
}
