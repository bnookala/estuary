import XCTest
@testable import EstuaryKit

final class SteppedRoofTests: XCTestCase {
    func testMetalPayloadKeepsWallFlagsAndSeparatesHipColours() throws {
        let surfaces:[SteppedRoof.Surface] = [.roof,.ledge,.terrace]
        for area in Neighborhood.allCases {
            for seed:UInt32 in 0..<32 {
                let roof = SteppedRoof(street:7,parcel:seed,neighborhood:area)
                let style = FacadeStyle.make(use:.apartment,neighborhood:area,seed:seed)
                XCTAssertGreaterThan(style.encoded(hip:true).y,0)
                for (role,surface) in surfaces.enumerated() {
                    let wall = style.encoded(upper:surface != .ledge)
                    let trim = roof.trim(wall,surface)
                    XCTAssertEqual(trim.x,wall.x)
                    XCTAssertEqual(wall.y,0)
                    XCTAssertLessThan(trim.y,0)
                    // The Metal vertex stage tags the unsigned payload for the fragment stage.
                    let payload = try XCTUnwrap(UInt32(exactly:-trim.y))
                    XCTAssertLessThan(payload,1<<24)
                    let code = payload | 0x80000000
                    let rgb = UInt32(surface == .roof ? roof.cover:roof.stone)
                    XCTAssertEqual(code & 3,UInt32(role))
                    XCTAssertEqual((code>>16) & 255,rgb>>16)
                    XCTAssertEqual((code>>8) & 255,(rgb>>8) & 255)
                    XCTAssertEqual(code & 252,rgb & 252)
                }
            }
        }
    }

    func testStreetInfluencesFinishWithoutRepeatingEveryParcel() {
        func row(_ street:UInt32,_ area:Neighborhood) -> [SteppedRoof] {
            (UInt32(0)..<64).map { SteppedRoof(street:street,parcel:$0,neighborhood:area) }
        }
        let roofs = row(0,.downtown)
        XCTAssertEqual(roofs,row(0,.downtown))
        XCTAssertGreaterThan(Set(roofs.map(\.cover)).count,1)
        XCTAssertGreaterThan(Set(roofs.map(\.stone)).count,1)
        XCTAssertNotEqual(roofs,row(0,.waterfront))
        XCTAssertTrue((UInt32(1)..<32).contains { row($0,.downtown).map(\.cover) != roofs.map(\.cover) })
    }
}
