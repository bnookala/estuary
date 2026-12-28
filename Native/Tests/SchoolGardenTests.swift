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

    func testWalkUpSchoolGradesOnlyTheStreetEdgeOnBothFacings() throws {
        let pad = PublicSpace(center:.zero,axis:Point(0.6,0.8),width:80,depth:40,datum:8.24,
                              gradeX:0.01,gradeZ:-0.015,use:.garden,seed:21,town:nil,snowy:false,arid:false,exits:[])
        func ground(_ q:Point)->Double {
            8+simd_dot(q,pad.axis)*pad.gradeX+simd_dot(q,pad.normal)*pad.gradeZ
        }
        for side in [-1.0,1] {
            let site = FacilitySite(pad:pad,use:.elementary,facing:side,entrance:pad.point(0,side*28))
            XCTAssertEqual(try XCTUnwrap(site.schoolLawnDrop(ground:ground)),0.16,accuracy:1e-6)
            XCTAssertNil(site.schoolLawnDrop { q in
                ground(q)+(simd_dot(q,pad.axis)>26 ? 0.20:0)
            })
            XCTAssertNil(site.schoolLawnDrop { ground($0)-0.4 })
            let model = site.buildingPlan()
            let path = try XCTUnwrap(model.parts.first {
                $0.mesh=="block" && $0.kind==52 && abs($0.position.y-$0.extent.y+20)<1e-6 && $0.position.x==0
            })
            XCTAssertLessThan(path.y-path.rise/2,-0.24)
            XCTAssertEqual(path.width,site.use.driveWidth(pad))
            XCTAssertEqual(path.y+path.height-path.rise/2,0.07,accuracy:1e-6)
            XCTAssertEqual(path.y+path.height+path.rise/2,0.12,accuracy:1e-6)
            XCTAssertEqual(path.position.y+path.extent.y,-15.7,accuracy:1e-6)
            XCTAssertFalse(model.parts.contains { $0.mesh=="surface" && $0.kind==4 && $0.position.y < -16 })
        }
    }
}
