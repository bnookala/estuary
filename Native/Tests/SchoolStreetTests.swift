import simd
import XCTest
@testable import EstuaryKit

final class SchoolStreetTests: XCTestCase {
    func testBuiltUpStreetsAddClassroomsWithoutDisplacingPathsOrPlayingFields() throws {
        for stage in [SiteModel.SchoolStage.elementary,.middle,.high] {
            func school(_ floors:Int) -> SiteModel {
                SiteModel.school(width:120,depth:124,seed:17,stage:stage,streetFloors:floors)
            }
            let original = SiteModel.school(width:120,depth:124,seed:17,stage:stage)
            let urban = school(7)
            XCTAssertEqual(original.parts,school(2).parts)
            XCTAssertEqual(urban.parts,school(12).parts)
            func classroomRoof(_ school:SiteModel) throws -> Double {
                try XCTUnwrap(school.parts.filter { $0.kind==19 }.map { $0.y+$0.height }.max())
            }
            let base = try classroomRoof(original)
            XCTAssertEqual(try classroomRoof(urban),base+6.7,accuracy:0.001)
            let upper = try XCTUnwrap(urban.parts.first { $0.kind==19 && $0.y==base })
            let spine = try XCTUnwrap(original.parts.first { $0.kind==19 })
            XCTAssertLessThan(upper.width,spine.width)
            XCTAssertLessThan(upper.depth,spine.depth)
            func grounds(_ m:SiteModel) -> [SiteModel.Part] {
                m.parts.filter { $0.mesh=="surface" || $0.mesh=="coach" || $0.mesh=="crown" }
            }
            XCTAssertEqual(grounds(urban),grounds(original))
        }
    }

    func testSmallUrbanSchoolsKeepAllAdditionsInsideTheirPlots() {
        let sizes:[(SiteModel.SchoolStage,Double,Double)] = [(.elementary,48,34),(.middle,68,46),(.high,91,58)]
        for (stage,w,d) in sizes {
            for floors in 3...7 {
                let model = SiteModel.school(width:w,depth:d,seed:9,stage:stage,streetFloors:floors)
                for part in model.parts {
                    let far = simd_abs(part.position)+part.extent
                    XCTAssertTrue(min(part.width,part.height,part.depth)>0 && far.x<=w/2+0.001 && far.y<=d/2+0.001)
                }
            }
        }
    }
}
