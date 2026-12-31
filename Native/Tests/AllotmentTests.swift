import simd
import XCTest
@testable import EstuaryKit

final class AllotmentTests:XCTestCase {
    private func park(_ size:Point,_ seed:UInt32) -> PublicSpace {
        PublicSpace(center:Point(-212,147),axis:Point(0.8,0.6),width:size.x,depth:size.y,
                    datum:12,gradeX:0.021,gradeZ:-0.013,use:.allotments,seed:seed,town:nil,
                    snowy:false,arid:false,exits:[75,75,75,75])
    }

    func testAllFourGatesRemainConnectedAcrossPlotSizes() {
        for size in [Point(31,22),Point(48,32),Point(110,67),Point(198,124)] {
            for seed:UInt32 in [0,1,3,4,12,17,.max] {
                let p = park(size,seed)
                let field = size-Point(repeating:11)
                let model = p.allotmentModel(field,blocked:{ _ in false })
                XCTAssertEqual(model.parts,p.allotmentModel(field,blocked:{ _ in false }).parts)
                let beds = model.parts.filter { $0.kind==50 }
                XCTAssertEqual(beds.count,4)
                XCTAssertLessThanOrEqual(model.parts.count,17)
                for part in model.parts {
                    let pos = simd_abs(part.position)
                    let inside = pos-part.extent
                    XCTAssertGreaterThanOrEqual(min(inside.x,inside.y),1.3199)
                    XCTAssertLessThanOrEqual(pos.x+part.extent.x,field.x/2+1e-6)
                    XCTAssertLessThanOrEqual(pos.y+part.extent.y,field.y/2+1e-6)
                    if part.mesh=="gable" {
                        let door = part.position-Point(-part.axis.y,part.axis.x)
                        XCTAssertLessThan(abs(door.y),abs(part.position.y))
                    }
                }
            }
        }
    }

    func testReservationsAreCheckedInTheRotatedGarden() throws {
        let p = park(Point(72,44),13)
        let field = Point(61,33)
        let open = p.allotmentModel(field,blocked:{ _ in false })
        let slabs = open.parts.filter { $0.height==0.09 }
        XCTAssertEqual(slabs.count,2)
        let q = try XCTUnwrap(slabs.first).position
        let obstacle = p.point(q.x,q.y)
        let one = p.allotmentModel(field,blocked:{ simd_distance($0,obstacle)<0.1 })
        XCTAssertEqual(one.parts.filter { $0.mesh=="gable" }.count,1)
        let none = p.allotmentModel(field,blocked:{ _ in true })
        XCTAssertEqual(none.parts.count,4)
    }
}
