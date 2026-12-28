import XCTest
import simd
@testable import EstuaryKit

final class SchoolGardenTests:XCTestCase {
    func testWaitingAreaFacesBusAndKeepsCrosswalkOpen() throws {
        for stage in [SiteModel.SchoolStage.elementary,.middle,.high] {
            for seed:UInt32 in [0,1,37,64] {
                let site = SiteModel.school(width:120,depth:96,seed:seed,stage:stage,streetFloors:4)
                let front = -site.depth/2, entry = front+17
                let seat = try XCTUnwrap(site.parts.first { $0.mesh=="bench" && $0.position.y<entry })
                XCTAssertLessThan(seat.position.x,0)
                let beds = site.parts.filter { $0.kind==4 && $0.mesh=="block" && $0.position.y<entry }
                let refuge = beds.filter { $0.position.y<front+10 }
                XCTAssertFalse(refuge.isEmpty)
                for shrub in refuge {
                    XCTAssertGreaterThan(shrub.position.y-shrub.extent.y,front+6)
                    XCTAssertLessThan(shrub.position.y+shrub.extent.y,front+9.2)
                    XCTAssertGreaterThan(abs(shrub.position.x)-shrub.extent.x,3)
                    for tree in site.parts where tree.mesh=="crown" && tree.position.y<front+10 {
                        XCTAssertGreaterThan(abs(tree.position.x-shrub.position.x),tree.extent.x+shrub.extent.x)
                    }
                }
                let border = beds.filter { $0.position.y>front+10 }
                XCTAssertEqual(border.count,3)
                for p in border+[seat] {
                    XCTAssertGreaterThan(abs(p.position.x)-p.extent.x,5)
                    XCTAssertGreaterThanOrEqual(p.position.y-p.extent.y,entry-1.2)
                    XCTAssertLessThanOrEqual(p.position.y+p.extent.y,entry)
                }
            }
        }
    }

    func testCompactGateTreesStayBesideThePath() {
        for w in [48.0,72,94,120] {
            let site = SiteModel.school(width:w,depth:40,seed:33,stage:.elementary)
            let trees = site.parts.filter { $0.mesh=="crown" && $0.position.y < -16 }
            XCTAssertEqual(trees.count,w==120 ? 0:2)
            for tree in trees {
                XCTAssertGreaterThan(abs(tree.position.x)-tree.extent.x,3.1)
                XCTAssertGreaterThan(tree.position.y-tree.extent.y,-20)
                XCTAssertLessThan(tree.position.y+tree.extent.y,-15.7)
            }
        }
    }
}
