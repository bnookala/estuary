import XCTest
@testable import EstuaryKit

final class ShoulderGardenTests:XCTestCase {
    func testGardenNeedsUsableRoof() {
        XCTAssertNil(ShoulderGarden.model(width:4.99,depth:12,seed:0))
        XCTAssertNil(ShoulderGarden.model(width:8,depth:4.49,seed:0))
        XCTAssertNil(ShoulderGarden.model(width:.infinity,depth:8,seed:0))
    }

    func testHandedGardensLeaveTheLandingAndAisleOpen() throws {
        for (w,d) in [(5.0,4.5),(5,14),(16,4.5),(10,8)] {
            var left = 0
            for seed:UInt32 in 0..<32 {
                let garden = try XCTUnwrap(ShoulderGarden.model(width:w,depth:d,seed:seed))
                XCTAssertEqual(garden.parts,ShoulderGarden.model(width:w,depth:d,seed:seed)?.parts)
                XCTAssertLessThanOrEqual(garden.parts.count,9)
                let deck = try XCTUnwrap(garden.parts.first)
                let bed = try XCTUnwrap(garden.parts.first { $0.kind==4 })
                let seat = try XCTUnwrap(garden.parts.first { $0.mesh=="bench" })
                if bed.position.x<0 { left += 1 }
                XCTAssertLessThan(bed.position.x*seat.position.x,0)
                for part in garden.parts.dropFirst() {
                    XCTAssertGreaterThanOrEqual(part.level,1)
                    XCTAssertGreaterThanOrEqual(part.y,deck.height)
                    XCTAssertLessThanOrEqual(part.y+part.height,1.6)
                    XCTAssertLessThanOrEqual(abs(part.position.x)+part.extent.x,deck.width/2+1e-6)
                    XCTAssertLessThanOrEqual(abs(part.position.y)+part.extent.y,deck.depth/2+1e-6)
                    if part.mesh=="crown" {
                        XCTAssertEqual(part.y,bed.y+bed.height,accuracy:1e-6)
                        XCTAssertLessThanOrEqual(abs(part.position.x-bed.position.x)+part.extent.x,bed.extent.x)
                        XCTAssertLessThanOrEqual(abs(part.position.y-bed.position.y)+part.extent.y,bed.extent.y)
                    }
                    // Only the low parapet can occupy the outermost 30 cm.
                    if min(part.width,part.depth)>0.3 {
                        XCTAssertGreaterThan(abs(part.position.x)-part.extent.x,0.9)
                        XCTAssertLessThanOrEqual(part.position.y+part.extent.y,deck.depth/2-1.6+1e-6)
                    }
                }
            }
            XCTAssertGreaterThan(left,0)
            XCTAssertLessThan(left,32)
        }
    }
}
