import simd
import XCTest
@testable import EstuaryKit

final class SchoolGroundTests:XCTestCase {
    func testLoopCrossingsAndRefugeShareTheGate() throws {
        for w in [58.0,80,120] {
            let model = SiteModel.school(width:w,depth:72,seed:14,stage:.elementary)
            let marks = model.parts.filter { $0.color==0xf1ecd9 }
            XCTAssertEqual(marks.count,8)
            XCTAssertTrue(marks.allSatisfy { $0.position.x==0 })
            let island = model.parts.filter { $0.mesh=="crown" && $0.position.y<(-22) }
            XCTAssertFalse(island.isEmpty)
            for tree in island {
                XCTAssertGreaterThan(abs(tree.position.x)-tree.extent.x,3.05)
                XCTAssertLessThan(tree.position.y+tree.extent.y,-26.8)
            }
        }
        let small = SiteModel.school(width:48,depth:34,seed:14,stage:.elementary)
        XCTAssertFalse(small.parts.contains { $0.color==0xf1ecd9 || $0.mesh=="coach" })
    }

    func testPlayingSurfacesStayFreeOfTreesAndPaths() throws {
        let schools = [
            SiteModel.school(width:120,depth:120,seed:7,stage:.elementary),
            SiteModel.school(width:120,depth:86,seed:3,stage:.middle),
            SiteModel.school(width:132,depth:124,seed:12,stage:.high)
        ]
        for model in schools {
            let fields = model.parts.filter { [46,48,49].contains($0.kind) }
            XCTAssertFalse(fields.isEmpty)
            for part in model.parts where part.mesh=="crown" || part.kind==52 || part.mesh=="bench" {
                for field in fields {
                    let delta = simd_abs(field.position-part.position)-(field.extent+part.extent)
                    XCTAssertGreaterThanOrEqual(max(delta.x,delta.y),-0.001)
                }
            }
        }
    }
}
