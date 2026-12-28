import XCTest
import simd
@testable import EstuaryKit

final class SchoolFrontageTests: XCTestCase {
    func testStreetWingReplacesOnlyTheUrbanVisitorBay() throws {
        for stage in [SiteModel.SchoolStage.elementary,.middle,.high] {
            for seed:UInt32 in [4,68] {
                func school(_ floors:Int) -> SiteModel {
                    .school(width:124,depth:96,seed:seed,stage:stage,streetFloors:floors)
                }
                let houses = school(2), flats = school(3)
                XCTAssertTrue(houses.parts.contains { $0.kind==53 })
                XCTAssertFalse(flats.parts.contains { $0.kind==53 })
                func accessAndPlay(_ school:SiteModel) -> [SiteModel.Part] {
                    school.parts.filter {
                        $0.mesh=="coach" || $0.kind==52 || $0.color==0xf1ecd9 ||
                            [46,48,49].contains($0.kind)
                    }
                }
                XCTAssertEqual(accessAndPlay(houses),accessAndPlay(flats))
                // A recessed frontage retains the original visitor bays.
                let deep = SiteModel.school(width:96,depth:124,seed:seed,stage:stage,streetFloors:5)
                XCTAssertTrue(deep.parts.contains { $0.kind==53 })
            }
        }
    }

    func testLinkMeetsBothWingsAboveTheFrontWalk() throws {
        for stage in [SiteModel.SchoolStage.elementary,.middle,.high] {
            for width in [91.0,120,137] {
                let model = SiteModel.school(width:width,depth:74,seed:0,stage:stage,streetFloors:5)
                let wing = try XCTUnwrap(model.parts.first { $0.kind==19 && $0.position.y < -23 })
                let link = try XCTUnwrap(model.parts.first { $0.kind==2 && $0.y>4 && $0.position.x>10 })
                let main = try XCTUnwrap(model.parts.first { $0.kind==19 && $0.position.y > -20 })
                XCTAssertGreaterThan(wing.position.y-wing.extent.y,-37+6)
                XCTAssertGreaterThan(wing.position.x-wing.extent.x,11)
                XCTAssertGreaterThan(link.y,4)
                XCTAssertEqual(link.position.y-link.extent.y,wing.position.y+wing.extent.y,accuracy:0.001)
                XCTAssertEqual(link.position.y+link.extent.y,
                               main.position.y-main.extent.y+(stage == .elementary ? 1:0),accuracy:0.001)
                for part in model.parts {
                    let far = simd_abs(part.position)+part.extent
                    XCTAssertLessThanOrEqual(far.x,width/2+0.001)
                    XCTAssertLessThanOrEqual(far.y,37.001)
                }
            }
        }
    }
}
