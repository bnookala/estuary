import XCTest
import simd
@testable import EstuaryKit

final class AirportTerracesTests: XCTestCase {
    func testBothHallsSpanTheTwoConcourses() {
        let plan = AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:.terraces)
        let field = Airfield(plan)
        let loop = field.terraceTerminals()
        let parts = field.model.parts
        let roofs = parts.filter { $0.mesh == "timberCanopy" }
        let spines = parts.filter { $0.kind == 40 && $0.width == 990 }
        XCTAssertEqual(roofs.count,2)
        XCTAssertEqual(roofs.count,plan.layout.hallCount)
        XCTAssertEqual(spines.count,2)
        XCTAssertEqual(loop.first,loop.last)
        let docks = parts.filter { $0.mesh == "drum" && $0.width == 4.6 }
        XCTAssertEqual(docks.count,34)
        XCTAssertEqual(docks.count,plan.layout.contactStands)
        for spine in spines {
            let side = spine.position.x < 0 ? -1.0 : 1.0
            XCTAssertEqual(docks.filter { side*$0.position.x > 520 }.count,15)
            for roof in roofs {
                // Each transverse hall must reach the airside gallery on
                // both sides, including the short side of an offset hall.
                XCTAssertTrue(parts.contains { p in
                    guard p.kind == 40 && p.depth == 47 && p.position.y == roof.position.y else { return false }
                    return side*p.position.x+p.extent.x >= side*spine.position.x &&
                        side*p.position.x-p.extent.x <= side*roof.position.x + roof.extent.x
                })
            }
        }
    }

    func testApproachRoadPassesBelowTheSouthernHall() {
        let field = Airfield(AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:.terraces))
        _ = field.terraceTerminals()
        let parts = field.model.parts
        for x in [-31.0,31] {
            for z in stride(from:182.0,through:292,by:5) {
                let over = parts.filter { p in
                    abs(p.position.x-x) < p.extent.x+8 && abs(p.position.y-z) < p.extent.y
                }
                XCTAssertTrue(over.contains { $0.mesh == "surface" && $0.color == field.asphalt })
                XCTAssertFalse(over.contains { $0.mesh != "surface" && $0.y < 6 })
            }
        }
        XCTAssertTrue(parts.contains { p in
            p.kind == 2 && p.position.x == 0 && p.y == 12 && p.position.y+p.extent.y == 720
        })
    }
}
