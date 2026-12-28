import XCTest
@testable import EstuaryKit

final class CampusGateTests: XCTestCase {
    func testBusyCornersPreserveAnOpenMidriseQuad() {
        for seed:UInt32 in [1,8] {
            func campus(_ floors:Int, drive:Bool = true, width:Double = 160) -> SiteModel {
                .university(width:width,depth:74,seed:seed,parkingAccess:drive,streetFloors:floors)
            }
            func hasGate(_ model:SiteModel) -> Bool {
                model.parts.contains { $0.mesh=="pyramid" && $0.position.y < -model.depth/2+10 }
            }
            let quad = campus(4)
            XCTAssertTrue(hasGate(quad))
            XCTAssertTrue(quad.parts.contains { $0.kind==53 })
            XCTAssertFalse(hasGate(campus(4,drive:false)))
            XCTAssertFalse(hasGate(campus(4,width:130)))
            XCTAssertFalse(hasGate(campus(5)))
            XCTAssertFalse(hasGate(campus(5,drive:false)))
            for part in quad.parts where part.mesh != "surface" && part.y<5 &&
                part.position.y-part.extent.y < -quad.depth/2+12 {
                XCTAssertGreaterThanOrEqual(abs(part.position.x)-part.extent.x,2.5-0.001)
            }
        }
    }
}
