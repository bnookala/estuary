import Foundation
import simd
import XCTest
@testable import EstuaryKit

final class StreetTerminusTests: XCTestCase {
    func testInfillStreetKeepsItsJunctionAndEndsWithVisiblePavement() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (base,_) = try Directory.cruiseAssets(url:url,seed:4_182_473_543)
        let tile = try CruiseBake(-9946,row:-8994,directory:base)
        let net = try XCTUnwrap(tile.directory.streetNetwork)
        let start = Point(2675,9035.63), tip = Point(2793.73,9212.60)
        let head = try XCTUnwrap(net.turningCourts.first { simd_distance($0.center,tip)<1 })
        XCTAssertFalse(head.industrial)
        XCTAssertGreaterThan(simd_dot(head.axis,simd_normalize(tip-start)),0.999)
        XCTAssertEqual(net.edges.filter { $0.a==tip || $0.b==tip }.count,1)
        XCTAssertEqual(try XCTUnwrap(net.route(from:start,to:tip)),[start,tip])

        var circles = 0
        tile.bytes.withUnsafeBytes { (raw:UnsafeRawBufferPointer) in
            for batch in tile.directory.draws where batch.mesh=="surface" && !batch.global {
                let parts = raw.baseAddress!.advanced(by:batch.offset).assumingMemoryBound(to:Float.self)
                for i in stride(from:0,to:batch.count*16,by:16) where parts[i+7]==59 {
                    let p = Point(Double(parts[i]),Double(parts[i+2]))
                    if simd_distance(p,tip)<0.01 {
                        XCTAssertEqual(Double(parts[i+4]),head.radius*2,accuracy:0.01)
                        circles += 1
                    }
                }
            }
        }
        XCTAssertEqual(circles,1)
    }
}
