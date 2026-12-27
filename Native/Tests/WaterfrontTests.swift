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
