import XCTest
import simd
@testable import EstuaryKit

final class StreetHotelTests:XCTestCase {
    func testHotelEnclosureAndClearCoachEntrance() {
        for size in [Point(44,32),Point(59,42),Point(65,47),Point(103,61.5),Point(200,150)] {
            for floors in [4,5,6,10] {
                for seed:UInt32 in [0,15,16,32,.max] {
                    let model = SiteModel.streetHotel(width:size.x,depth:size.y,seed:seed,floors:floors)
                    let repeatBuild = SiteModel.streetHotel(width:size.x,depth:size.y,seed:seed,floors:floors)
                    XCTAssertEqual(model.parts,repeatBuild.parts)
                    let lane = model.parts.first { $0.mesh=="surface" && $0.width==6.1 }
                    XCTAssertEqual(lane.map { $0.position.y-$0.depth/2 },-size.y/2)
                    let arch = model.parts.first { $0.mesh=="block" && $0.kind==19 }
                    XCTAssertEqual(arch.map { $0.y },4.8)
                    XCTAssertEqual(arch.map { $0.y+$0.height } ?? 0,4.8+3.3*Double(floors-1),accuracy:0.01)
                    for p in model.parts {
                        let far = simd_abs(p.position)+p.extent
                        XCTAssertLessThanOrEqual(far.x,size.x/2+1e-6)
                        XCTAssertLessThanOrEqual(far.y,size.y/2+1e-6)
                        XCTAssertGreaterThan(min(p.height,p.width,p.depth),0)
                        if p.mesh != "surface" && p.y<4.2 && p.position.y-p.extent.y < -size.y/2+min(size.y-17,18)+4 {
                            XCTAssertGreaterThanOrEqual(abs(p.position.x)-p.extent.x,3.05)
                        }
                    }
                }
            }
        }
    }
}
