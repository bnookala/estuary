import Foundation
import simd
import XCTest
@testable import EstuaryKit

final class WaterfrontTests: XCTestCase {
    private func shoreline(ocean: (Point) -> Bool) -> [Waterfront.Reach] {
        Waterfront.scan(step: 32, count: 10, ground: { Alignment.sea + ($0.y+6)*0.05 }, ocean: ocean)
    }

    func testShorelineFollowsMeshAndExcludesInlandWater() {
        XCTAssertTrue(shoreline { _ in false }.isEmpty)
        let reaches = shoreline { $0.x < 0 && $0.y < -6 }
        XCTAssertEqual(reaches.reduce(0) { $0+$1.length }, 160, accuracy: 0.001)
        for e in reaches {
            XCTAssertEqual(e.a.y, -6, accuracy: 0.001)
            XCTAssertEqual(e.b.y, -6, accuracy: 0.001)
            XCTAssertEqual(e.inland.y, 1, accuracy: 0.001)
            XCTAssertEqual(simd_dot(e.axis,e.inland), 0, accuracy: 0.001)
        }
    }

    func testPromenadeFrontageAdjoinsPathAndRejectsObstructedOrSteepLots() throws {
        func site(_ slope:Double, _ block:(Point)->Bool) -> PublicSpace? {
            Waterfront.promenadeLot(at:.zero,axis:Point(1,0),height:0.24,use:.tennis,seed:17,
                snowy:false,arid:false,ground:{ $0.x*slope },blocked:block)
        }
        let court = try XCTUnwrap(site(0.008,{ _ in false }))
        XCTAssertEqual(court.point(0,-court.depth/2).y,2.14,accuracy:0.001)
        XCTAssertEqual(court.height(0,-court.depth/2),0.24,accuracy:0.001)
        XCTAssertNil(site(0.03,{ _ in false }))
        XCTAssertNil(site(0,{ p in p.x>22 && p.y>30 }))
    }

    func testPromenadesRequireDevelopmentAndRespectRoadsAndBuildings() throws {
        let path = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (directory, bytes) = try Directory.cruiseAssets(url: path, seed: 77)
        let reaches = shoreline { _ in true }
        let empty = Waterfront.Neighbours(reaches,directory,bytes)
        XCTAssertFalse(empty.developed(.zero))
        var works = CivicBatch()
        let road = Point(-48,22)
        works.add("surface",road,2,0,8,0,18,0x606060,42)
        for i in 0..<14 {
            works.add("block",Point(Double(i*16),48),2,0,11,16,10,0xffccaa,19)
        }
        works.write(to:&bytes,directory:&directory)
        let sailing = [SIMD4<Float>(-100,-3,-180,0), SIMD4<Float>(100,-3,-180,0)]
        directory.tracks.append(.init(mesh:"ferry",tint:0,offset:bytes.store(sailing),count:2,w:1,h:1,d:1,period:60))
        let city = Waterfront.Neighbours(reaches,directory,bytes)
        XCTAssertTrue(city.developed(.zero))
        XCTAssertFalse(city.developed(Point(3000,3000)))
        XCTAssertTrue(city.blocked(Point(5,48)))
        XCTAssertTrue(city.blocked(road))
        XCTAssertTrue(city.blocked(Point(0,-180)))
        XCTAssertFalse(city.blocked(.zero))
        XCTAssertEqual(city.curbs(.zero), [road])
        let rock = try XCTUnwrap(directory.meshes["outcrop"])
        XCTAssertEqual(rock.count, 54)
        XCTAssertTrue(rock.offset+rock.count*28 <= bytes.count)
    }
}
