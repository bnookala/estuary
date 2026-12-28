import XCTest
import simd
@testable import EstuaryKit

final class ClinicCourtTests: XCTestCase {
    func testBroadClinicHasAnOpenGardenAndAResidentialStepDown() throws {
        let quiet = SiteModel.hospital(width:128,depth:90,seed:39,streetFloors:2)
        let city = SiteModel.hospital(width:128,depth:90,seed:39,streetFloors:7)
        let garden = try XCTUnwrap(quiet.parts.first { $0.mesh=="surface" && $0.kind==4 && $0.color==0x80975a })
        let trees = quiet.parts.filter { p in
            let delta = simd_abs(p.position-garden.position)
            return p.mesh=="crown" && delta.x<garden.width/2 && delta.y<garden.depth/2
        }
        XCTAssertEqual(trees.count,2)
        for part in quiet.parts where part.mesh=="block" {
            let gap = simd_abs(part.position-garden.position)-part.extent-garden.extent
            XCTAssertTrue(gap.x>=0 || gap.y>=0, "Clinic roof or wall crosses the courtyard")
        }
        func outerWing(_ model:SiteModel) throws -> SiteModel.Part {
            try XCTUnwrap(model.parts.first { $0.kind==19 && $0.position.x>garden.position.x })
        }
        let outer = try outerWing(quiet), high = try outerWing(city)
        XCTAssertEqual(outer.position,high.position)
        XCTAssertEqual(high.height-outer.height,3.7,accuracy:0.001)
    }

    func testSmallAndLargeClinicsKeepEmergencyAccessAndDeckClear() throws {
        for w:Double in [66,80,102,124,198] {
            for d:Double in [48,58,66,110] {
                for small in [false,true] {
                    let original = SiteModel.hospital(width:w,depth:d,seed:7,lowRise:small)
                    let clinic = SiteModel.hospital(width:w,depth:d,seed:7,lowRise:small,streetFloors:3)
                    let deck = try XCTUnwrap(clinic.parts.first { $0.mesh=="drum" })
                    XCTAssertEqual(deck.position,original.parts.first { $0.mesh=="drum" }?.position)
                    let ambulance: (SiteModel.Part) -> Bool = { $0.mesh=="van" && $0.height>2.6 }
                    XCTAssertEqual(original.parts.filter(ambulance),clinic.parts.filter(ambulance))
                    for p in clinic.parts {
                        let edge = simd_abs(p.position)+p.extent
                        XCTAssertLessThanOrEqual(edge.x,w/2+0.001)
                        XCTAssertLessThanOrEqual(edge.y,d/2+0.001)
                        XCTAssertGreaterThan(min(p.width,p.height,p.depth),0)
                        XCTAssertLessThanOrEqual(p.y+p.height,deck.y+0.90)
                    }
                }
            }
        }
    }
}
