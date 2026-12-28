import XCTest
import simd
@testable import EstuaryKit

final class EnergySitesTests: XCTestCase {
    func testRiverCrossingsAndWindRowsRespectTerrainAndReservations() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (directory,_) = try Directory.cruiseAssets(url:url,seed:UInt32(4) &* 0x66546713)
        let region = CruiseColumn(63,row:-3,directory:&directory,procedural:true)
        let map = Landscape(directory:directory,cruise:region)
        let dams = BarrageSurvey.sites(region,map,blocked:{ _ in false })
        XCTAssertFalse(dams.isEmpty)
        XCTAssertEqual(dams.map(\.center),BarrageSurvey.sites(region,map,blocked:{ _ in false }).map(\.center))
        XCTAssertTrue(BarrageSurvey.sites(region,map,blocked:{ _ in true }).isEmpty)
        for dam in dams {
            let u = Point(cos(dam.yaw),sin(dam.yaw)), v = Point(-u.y,u.x)
            let head = try XCTUnwrap(map.waterLevel(dam.center-v*44))
            let tail = try XCTUnwrap(map.waterLevel(dam.center+v*44))
            XCTAssertGreaterThanOrEqual(head+1e-6,tail)
            XCTAssertEqual(map.waterLevel(dam.center),dam.level)
            for side in [-1.0,1] {
                let bank = dam.center+u*(side*dam.width/2)
                for offset in [-16.0,0,16] { XCTAssertFalse(map.isWet(bank+v*offset)) }
            }
        }

        let farm = WindSite.farm(region,map,blocked:{ _ in false })
        let first = try XCTUnwrap(farm.first)
        XCTAssertGreaterThanOrEqual(farm.count,3)
        XCTAssertEqual(farm.map(\.center),WindSite.farm(region,map,blocked:{ _ in false }).map(\.center))
        XCTAssertTrue(WindSite.farm(region,map,blocked:{ _ in true }).isEmpty)
        let across = Point(-sin(first.yaw),cos(first.yaw))
        for unit in farm {
            XCTAssertEqual(unit.yaw,first.yaw)
            XCTAssertEqual(simd_dot(across,unit.center-first.center),0,accuracy:1e-6)
            XCTAssertEqual(unit.level,map.ground(unit.center))
            for sign in [-1.0,0,1] {
                let tip = unit.center+Point(across.y,-across.x)*(unit.diameter*sign/2)
                XCTAssertFalse(map.isWet(tip))
                XCTAssertLessThan(abs(map.ground(tip)-unit.level),14)
            }
        }
        for (a,b) in zip(farm,farm.dropFirst()) {
            XCTAssertGreaterThan(simd_distance(a.center,b.center),4*a.diameter)
        }
    }
}
