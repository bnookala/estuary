import XCTest
@testable import EstuaryKit

final class UniversityStreetTests: XCTestCase {
    func testFrontageUsesBothBlockDepthAndNeighbourHeights() throws {
        func campus(_ floors:Int,_ depth:Double) -> SiteModel {
            .university(width:158,depth:depth,seed:1158,streetFloors:floors)
        }
        func shops(_ site:SiteModel) -> [SiteModel.Part] {
            site.parts.filter { $0.mesh=="block" && $0.kind==2 && $0.y==0 &&
                $0.position.y < -site.depth/2+14 }
        }
        let low = campus(2,69), mixed = campus(3,69), urban = campus(5,69), deep = campus(5,103)
        XCTAssertTrue(low.parts.contains { $0.mesh=="pyramid" })
        XCTAssertTrue(shops(low).isEmpty)
        XCTAssertEqual(shops(mixed).count,1)
        XCTAssertEqual(shops(urban).count,2)
        XCTAssertEqual(shops(deep).count,2)
        XCTAssertFalse(urban.parts.contains { $0.mesh=="pyramid" })
        func gallery(_ site:SiteModel) -> SiteModel.Part? {
            site.parts.first { $0.kind==2 && $0.position.x==0 && $0.position.y < -site.depth/2+14 }
        }
        XCTAssertNil(gallery(urban))
        XCTAssertGreaterThan(try XCTUnwrap(gallery(deep)).y,5)
        XCTAssertEqual(urban.parts,campus(5,69).parts)
    }

    func testNewHallsRetainTheLibraryWalkAndSurveyedDrive() throws {
        for seed:UInt32 in [17,25] {
            let lane = try XCTUnwrap(SiteModel.campusDrive(width:152,seed:seed))
            for depth in [65.0,96.0] {
                for access in [true,false] {
                    let site = SiteModel.university(width:152,depth:depth,seed:seed,
                                                    parkingAccess:access,streetFloors:4)
                    XCTAssertEqual(site.parts.contains { $0.kind==53 },access)
                    for part in site.parts where part.mesh != "surface" && part.y<5 {
                        let start = part.position.y-part.extent.y+depth/2
                        if start<depth/2 {
                            XCTAssertGreaterThanOrEqual(abs(part.position.x)-part.extent.x,2.5)
                        }
                        if access && start<6 {
                            XCTAssertGreaterThanOrEqual(abs(part.position.x-lane)-part.extent.x,3)
                        }
                    }
                }
            }
        }
    }
}
