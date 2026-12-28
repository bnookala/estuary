import XCTest
import simd
@testable import EstuaryKit

final class ApproachCurveTests:XCTestCase {
    func testJunctionMovesTheEndOfALongStreetAndPreservesTheBuildingLine() throws {
        for i in 0..<12 {
            let theta = Double(i)*Double.pi/6
            let u = Point(cos(theta),sin(theta))
            let v = Point(-u.y,u.x)*(i%2==0 ? 1.0:-1.0)
            let p = Point(-431,170)
            let shift = v*38
            let cluster = ApproachIndex.Cluster(tee:p+shift,stubs:[],branch:1,receiver:2,outer:[])
            let street = simd_normalize(u+v*0.28)
            let end = p+street*158
            let curve = try XCTUnwrap(cluster.approach(from:end,center:p))
            XCTAssertEqual(curve.first,end)
            XCTAssertEqual(curve.last,p+shift)
            XCTAssertGreaterThan(simd_distance(curve[1],end),90)
            XCTAssertEqual(simd_dot(simd_normalize(end-curve[1]),street),1,accuracy:1e-6)
            let exit = simd_normalize(curve[curve.count-2]-(p+shift))
            XCTAssertLessThan(abs(simd_dot(exit,v)),0.55)
            XCTAssertNil(cluster.approach(from:p+street*90,center:p))
            XCTAssertNil(cluster.approach(from:p+v*170,center:p))
        }
    }
}
