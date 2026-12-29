import XCTest
import simd
@testable import EstuaryKit

final class GreenwayVergeTests:XCTestCase {
    private let path = PublicSpace.Edge(a:Point(5,0),b:Point(85,0),margin:1.35)

    func testSkewMedianStaysInRoadReserveAndStopsAtFinishedSidewalk() {
        for sign in [-1.0,1.0] {
            let a = Point(0,10.3*sign), b = Point(74,17*sign)
            let axis = simd_normalize(b-a), n = Point(-axis.y,axis.x)*sign
            for p in [path, .init(a:path.b,b:path.a,margin:1.35)] {
                for road in [PublicSpace.Edge(a:a,b:b,margin:8.6),.init(a:b,b:a,margin:8.6)] {
                    let strip = GreenwayVerge.strip(path:p,collector:road,localWidth:7.5)
                    XCTAssertGreaterThanOrEqual(strip.count,4)
                    var area = 0.0
                    for i in strip.indices {
                        let q = strip[i].p, r = strip[(i+1)%strip.count].p
                        XCTAssertGreaterThanOrEqual(q.x,5-1e-8)
                        XCTAssertLessThanOrEqual(simd_dot(q-b,axis),1e-8)
                        XCTAssertGreaterThanOrEqual(sign*q.y,1.35-1e-8)
                        XCTAssertLessThanOrEqual(sign*q.y,5.75+1e-8)
                        XCTAssertGreaterThanOrEqual(simd_dot(a-q,n),8.6-1e-8)
                        area += (q.x*r.y-q.y*r.x)/2
                    }
                    XCTAssertGreaterThan(area,150)
                }
            }
        }
    }

    func testNoTurfBetweenCrossingOrDisjointStreets() {
        for (a,b) in [(Point(0,6),Point(90,-6)), (Point(96,11),Point(160,11)),
                      (Point(0,2),Point(90,2)), (Point(5,2),Point(5,2))] {
            let road = PublicSpace.Edge(a:a,b:b,margin:8.6)
            XCTAssertTrue(GreenwayVerge.strip(path:path,collector:road,localWidth:7.5).isEmpty)
        }
    }
}
