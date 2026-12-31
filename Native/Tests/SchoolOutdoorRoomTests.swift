import simd
import XCTest
@testable import EstuaryKit

final class SchoolOutdoorRoomTests:XCTestCase {
    func testTeachingGardenJoinsTheWalkOnEitherSideOfPlay() throws {
        for seed:UInt32 in [0,256] {
            for depth in [60.0,96,118] {
                let site = SiteModel.school(width:120,depth:depth,seed:seed,stage:.elementary)
                let rear = -depth/2+27
                let garden = try XCTUnwrap(site.parts.first { $0.kind==52 && $0.width==10 && $0.depth==22 })
                let x = garden.position.x
                XCTAssertEqual(x>0,seed==0)
                XCTAssertGreaterThan(abs(x)-5,depth>=77 ? 29.1:18)
                XCTAssertLessThan(abs(x)+5,44)
                XCTAssertLessThan(garden.position.y+11,depth/2-1)
                let walk = try XCTUnwrap(site.parts.first {
                    $0.kind==52 && abs($0.position.y-rear-1)<0.01 && abs($0.position.x-x)<$0.width/2
                })
                XCTAssertEqual(walk.position.y+walk.depth/2,garden.position.y-11,accuracy:0.001)
                let beds = site.parts.filter { $0.kind==4 && $0.height==0.31 }
                XCTAssertEqual(beds.count,8)
                for bed in beds {
                    XCTAssertGreaterThanOrEqual(abs(bed.position.x-x)-bed.width/2,1)
                    XCTAssertLessThan(abs(bed.position.y-garden.position.y)+bed.depth/2,11)
                }
            }
        }
        let small = SiteModel.school(width:72,depth:60,seed:3,stage:.elementary)
        XCTAssertFalse(small.parts.contains { $0.kind==52 && $0.width==10 && $0.depth==22 })
    }

    func testTeamSheltersLeaveThePitchAndExitClear() throws {
        for depth in [81.0,95,119] {
            let site = SiteModel.school(width:108,depth:depth,seed:17,stage:.high)
            let rear = -depth/2+32
            let pitch = try XCTUnwrap(site.parts.first { $0.kind==46 })
            let roofs = site.parts.filter { $0.width==12 && $0.depth==3.1 && $0.y==2.76 }
            XCTAssertEqual(roofs.count,depth==81 ? 0:2)
            for roof in roofs {
                XCTAssertGreaterThan(roof.position.y-roof.extent.y,rear)
                XCTAssertLessThan(roof.position.y+roof.extent.y,pitch.position.y-pitch.extent.y)
                XCTAssertGreaterThan(abs(roof.position.x-14)-roof.extent.x,1.6)
                XCTAssertLessThan(abs(roof.position.x)+roof.extent.x,site.width/2)
            }
        }
    }
}
