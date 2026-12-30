import XCTest
import simd
@testable import EstuaryKit

final class ParkTerraceTests: XCTestCase {
    private func park(_ use:PublicSpace.Use = .garden, seed:UInt32 = 4, width:Double = 92,
                      depth:Double = 58, grade:Point = Point(0.01,-0.025)) -> PublicSpace {
        PublicSpace(center:Point(755,-113),axis:Point(0.6,0.8),width:width,depth:depth,
                    datum:24,gradeX:grade.x,gradeZ:grade.y,use:use,seed:seed,town:nil,
                    snowy:false,arid:false,exits:[50,50,35,35])
    }

    func testSeatingReachesTheWalkWithoutFillingIt() throws {
        for seed in UInt32(0)..<32 {
            let p = park(seed & 1 == 0 ? .square:.garden,seed:seed)
            let bays = ParkTerrace.fit(p,blocked:{ _ in false })
            XCTAssertEqual(bays.count,seed & 4 == 0 ? 1:2)
            XCTAssertTrue(bays[0].sheltered)
            if bays.count==2 {
                XCTAssertFalse(bays[1].sheltered)
                XCTAssertEqual(bays[1].center,-bays[0].center)
            }
            for bay in bays {
                let model = bay.model(p)
                let apron = try XCTUnwrap(model.parts.first)
                XCTAssertEqual(apron.mesh,"surface")
                XCTAssertEqual(abs(bay.center.y)-apron.depth/2,1,accuracy:0.001)
                XCTAssertGreaterThan(p.width/2-abs(bay.center.x)-apron.width/2,4.06)
                XCTAssertGreaterThan(p.depth/2-abs(bay.center.y)-apron.depth/2,4.06)
                XCTAssertGreaterThan(abs(bay.center.x)-apron.width/2,8)
                XCTAssertEqual(model.parts.filter { $0.mesh=="bench" }.count,2)
                XCTAssertLessThanOrEqual(model.parts.count,28)
                for part in model.parts.dropFirst() {
                    XCTAssertLessThanOrEqual(abs(part.position.x)+part.extent.x,apron.width/2)
                    XCTAssertLessThanOrEqual(abs(part.position.y)+part.extent.y,apron.depth/2)
                    XCTAssertGreaterThan(abs(bay.center.y)+part.position.y-part.extent.y,1.06)
                }
            }
        }
    }

    func testRotatedReservationTreeClearanceAndSiteLimits() throws {
        let p = park()
        let pair = ParkTerrace.fit(p,blocked:{ _ in false })
        let first = try XCTUnwrap(pair.first)
        let obstruction = p.point(first.center.x+3.2,first.center.y-1.5)
        let alternative = ParkTerrace.fit(p,blocked:{ simd_distance($0,obstruction)<0.01 })
        XCTAssertEqual(alternative.count,1)
        XCTAssertEqual(alternative.first?.center,-first.center)
        XCTAssertTrue(first.intersectsTree(first.center+Point(6,0),diameter:5))
        XCTAssertFalse(first.intersectsTree(first.center+Point(9,0),diameter:5))
        XCTAssertTrue(ParkTerrace.fit(p,blocked:{ _ in true }).isEmpty)
        for invalid in [park(.football),park(.allotments),park(width:38,depth:36),
                        park(depth:22),park(grade:Point(0.03,0.025))] {
            XCTAssertTrue(ParkTerrace.fit(invalid,blocked:{ _ in false }).isEmpty)
        }
    }
}
