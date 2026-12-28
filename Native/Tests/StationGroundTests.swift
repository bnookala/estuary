import XCTest
@testable import EstuaryKit

final class StationGroundTests: XCTestCase {
    func testFireBedsStayOutOfTruckAndCrewApproaches() {
        for w in [36.0,48,59,72,88] {
            let side = Double(min(6,Int((w-20)/5.2)))*2.6
            let door = side+min(16,w/2-side-1)/2
            for d in [26.0,40,68] {
                let site = SiteModel.fire(width:w,depth:d,seed:19)
                let beds = site.parts.filter { $0.kind==4 }
                if w>=59 && d>=40 { XCTAssertEqual(beds.count,3) }
                for bed in beds {
                    XCTAssertGreaterThan(abs(bed.position.x)-bed.extent.x,side+1.9)
                    XCTAssertGreaterThan(abs(bed.position.x-door)-bed.extent.x,1.8)
                    XCTAssertGreaterThan(bed.position.y-bed.extent.y,6-d/2)
                    if bed.position.x<0 { XCTAssertLessThan(abs(bed.position.x)+bed.extent.x,w/2-6) }
                }
            }
        }
    }

    func testPoliceWaitingAreaMirrorsAwayFromGate() {
        for key:UInt32 in [0,1] {
            let site = SiteModel.police(width:72,depth:53,seed:key)
            let waiting = site.parts.filter { $0.kind==4 || $0.mesh=="bench" }
            XCTAssertEqual(waiting.count,3)
            let sign = key==0 ? -1.0:1
            for part in waiting {
                XCTAssertGreaterThan(sign*part.position.x-part.extent.x,4.9)
                XCTAssertGreaterThan(part.position.y-part.extent.y,6-site.depth/2)
                XCTAssertLessThan(part.position.y+part.extent.y,9-site.depth/2)
            }
        }
    }
}
