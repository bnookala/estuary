import XCTest
@testable import EstuaryKit

final class LibraryGardenTests:XCTestCase {
    func testReadingSeatsSetBackFromCrosswalk() {
        for d in [48.0,62,88,124] {
            let model = SiteModel.library(width:62,depth:d,seed:5)
            let run = min(d*0.54,34)
            let path = run/2+(d-run)*0.19
            let seats = model.parts.filter { $0.mesh=="bench" }
            XCTAssertEqual(seats.count,2)
            for seat in seats {
                XCTAssertLessThanOrEqual(seat.position.y+seat.extent.y,path-1.15)
                XCTAssertGreaterThan(seat.position.y-seat.extent.y,run/2)
                XCTAssertTrue(model.parts.contains {
                    $0.mesh=="surface" && $0.position.x==seat.position.x &&
                    abs($0.position.y-seat.position.y)+seat.extent.y<=$0.extent.y
                })
            }
        }
    }

    func testBedsKeepApproachAndCompoundDrivesOpen() {
        for w in [32.0,63,86,140] {
            let model = Facility.library.model(width:w,depth:70,seed:2)
            let beds = model.parts.filter { $0.mesh=="block" && $0.height==0.22 && $0.color==0xb9b294 }
            XCTAssertEqual(beds.count,2)
            for bed in beds {
                XCTAssertGreaterThan(abs(bed.position.x)-bed.extent.x,3)
                XCTAssertGreaterThan(bed.position.y-bed.extent.y,-35+6)
                XCTAssertLessThan(bed.position.y+bed.extent.y,-17-4)
                XCTAssertLessThan(abs(bed.position.x)+bed.extent.x,43)
            }
        }
        for d in [23.0,34] {
            let small = SiteModel.library(width:52,depth:d,seed:2)
            XCTAssertFalse(small.parts.contains { $0.color==0xb9b294 || $0.color==0x52703d })
        }
    }
}
