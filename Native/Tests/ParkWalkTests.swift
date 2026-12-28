import Foundation
import XCTest
import simd
@testable import EstuaryKit

final class ParkWalkTests:XCTestCase {
    func testRedundantFieldLaneBecomesAWalkAndBothGatesKeepRoadAccess() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (source,_) = try Directory.cruiseAssets(url:url,seed:604_467_687)
        let tile = try CruiseBake(-2214,row:2871,directory:source)
        let net = try XCTUnwrap(tile.directory.streetNetwork)
        let a = Point(-360.68,5543.94), b = Point(-460.66,5352.97)
        let route = try XCTUnwrap(net.route(from:a,to:b))
        XCTAssertEqual(route.first,a)
        XCTAssertEqual(route.last,b)
        XCTAssertGreaterThan(route.count,2)
        let road = zip(route,route.dropFirst()).reduce(0.0){$0+simd_distance($1.0,$1.1)}
        XCTAssertLessThan(road,1.38*simd_distance(a,b))
        let axis = simd_normalize(b-a), side = Point(-axis.y,axis.x)
        var walk = 0.0
        tile.bytes.withUnsafeBytes { (raw:UnsafeRawBufferPointer) in
            for draw in tile.directory.draws where draw.mesh=="surface" && !draw.global {
                let f = raw.baseAddress!.advanced(by:draw.offset).assumingMemoryBound(to:Float.self)
                for i in stride(from:0,to:draw.count*16,by:16) {
                    let delta = Point(Double(f[i]),Double(f[i+2]))-a
                    guard abs(simd_dot(delta,side))<0.1,
                          (1...214).contains(simd_dot(delta,axis)) else { continue }
                    XCTAssertFalse(f[i+7]==42 || f[i+7]==43)
                    if f[i+7]==6 && abs(f[i+4]-2.7)<0.01 { walk += Double(f[i+6])-1.3 }
                }
            }
        }
        XCTAssertGreaterThan(walk,190)
    }
}
