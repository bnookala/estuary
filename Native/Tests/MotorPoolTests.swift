import XCTest
@testable import EstuaryKit

final class MotorPoolTests:XCTestCase {
    func testDepotCrossingReachesPumpLaneAndKeepsDriveOpen() {
        for bus in [false,true] {
            let minimum = bus ? Point(62,45):Point(38,28)
            for size in [minimum,Point(112,76),Point(108,124)] {
                for seed:UInt32 in [0,4,128,132] {
                    let site = bus ? SiteModel.busDepot(width:size.x,depth:size.y,seed:seed)
                        : SiteModel.taxiDepot(width:size.x,depth:size.y,seed:seed)
                    let side = seed & 4 == 0 ? 1.0:-1.0
                    let marks = site.parts.filter { $0.mesh=="surface" && $0.width==0.48 }
                    XCTAssertEqual(marks.count,9)
                    let apron = site.parts.filter { $0.kind==52 && $0.depth==2.4 }
                    XCTAssertEqual(apron.count,1)
                    let pumpEdge = min(size.x*0.28,23)-(bus ? 8:4.5)
                    for walk in apron {
                        let along = -side*walk.position.x
                        XCTAssertEqual(along-walk.width/2,4,accuracy:0.001)
                        XCTAssertEqual(along+walk.width/2,pumpEdge,accuracy:0.001)
                        XCTAssertGreaterThan(walk.position.y-walk.depth/2,6-size.y/2)
                    }
                    for p in site.parts where p.mesh != "surface" && p.position.y-p.extent.y < 12-size.y/2 {
                        XCTAssertGreaterThan(abs(p.position.x)-p.extent.x,3.05)
                    }
                    let panels = site.parts.filter { $0.kind==66 }
                    XCTAssertFalse(panels.isEmpty)
                    for p in panels {
                        let roofSide = seed & 128 == 0 ? side:-side
                        XCTAssertGreaterThan(roofSide*p.position.x-p.extent.x,4)
                        XCTAssertGreaterThan(p.y,3.5)
                    }
                }
            }
        }
    }

    func testTaxiStopLineClearsSharedAisle() throws {
        let site = SiteModel.taxiDepot(width:38,depth:28,seed:7)
        let line = try XCTUnwrap(site.parts.first { $0.mesh=="surface" && $0.width==3.2 && $0.depth==0.28 })
        let front = line.position.y+14
        XCTAssertGreaterThan(front-line.depth/2,6)
        XCTAssertLessThan(front+line.depth/2,8.12-1.1)
    }
}
