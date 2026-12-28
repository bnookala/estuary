import XCTest
import simd
@testable import EstuaryKit

final class HospitalScaleTests: XCTestCase {
    func testStreetScaleKeepsLandingDeckClearAndArrivalInPlace() throws {
        for size in [Point(66,48),Point(111,63),Point(198,124)] {
            for seed:UInt32 in [0,1,2,3] {
                for small in [false,true] {
                    func hospital(_ n:Int) -> SiteModel {
                        .hospital(width:size.x,depth:size.y,seed:seed,lowRise:small,streetFloors:n)
                    }
                    let original = hospital(0), quiet = hospital(2), city = hospital(12)
                    let ward = try XCTUnwrap(quiet.parts.first)
                    XCTAssertLessThanOrEqual(ward.height,15.501)
                    XCTAssertEqual(city.parts.first?.height,original.parts.first?.height)
                    if !small { XCTAssertLessThan(ward.height,original.parts[0].height) }
                    let deck = try XCTUnwrap(quiet.parts.first { $0.mesh=="drum" })
                    XCTAssertEqual(deck.y,ward.height)
                    XCTAssertEqual(deck.position,original.parts.first { $0.mesh=="drum" }?.position)
                    let ambulance: (SiteModel.Part)->Bool = { $0.mesh=="van" && $0.height>2.6 }
                    XCTAssertEqual(quiet.parts.filter(ambulance),original.parts.filter(ambulance))
                    for part in quiet.parts {
                        let extent = simd_abs(part.position)+part.extent
                        XCTAssertLessThanOrEqual(extent.x,size.x/2+0.001)
                        XCTAssertLessThanOrEqual(extent.y,size.y/2+0.001)
                        XCTAssertLessThanOrEqual(part.y+part.height,deck.y+0.90)
                    }
                    if size.y>100 {
                        XCTAssertTrue(quiet.parts.contains { $0.color==0x779259 && $0.y>6 })
                    }
                }
            }
        }
    }
}
