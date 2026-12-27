import Foundation
import XCTest
import simd
@testable import EstuaryKit

final class HeadwaterTests: XCTestCase {
    func testLowPlainTributaryContinuesUpstreamAndTapersAtItsSpring() {
        let seed:UInt32 = 1_710_910_066
        let world = WorldGeography(seed:seed)
        let water = Hydrology(seed:seed,around:Point(105,-5)*32768)
        func depth(_ p:Point) -> Double {
            let s = water.sample(p,ground:world.height(p))
            return (s.surface ?? s.bed)-s.bed
        }
        // Former full-width end in the top left of the low-plain review.
        // Follow the feeder upstream to the new spring, two km farther on.
        let course = [Point(3435930,-150531), Point(3435725,-150179),
                      Point(3435543,-149859), Point(3435433,-149553),
                      Point(3435385,-149261), Point(3435401,-149029),
                      Point(3435384,-148923), Point(3435397,-148759),
                      Point(3435398,-148649)]
        for (a,b) in zip(course,course.dropFirst()) {
            let steps = Int(ceil(simd_distance(a,b)/16))
            for k in 0...steps {
                let p = a+(b-a)*(Double(k)/Double(steps))
                XCTAssertGreaterThan(depth(p),0,"Dry break at \(p)")
            }
        }
        let lower = depth(course[0])
        let upper = depth(course[course.count-1])
        XCTAssertGreaterThan(lower,1)
        XCTAssertLessThan(upper,lower/4)
        XCTAssertEqual(depth(Point(3435379.969,-148551.757)),0,accuracy:0.01)
    }

    func testChannelCrossingSteepSpurKeepsItsSurveyedBed() {
        let seed:UInt32 = 2_513_288_706
        let world = WorldGeography(seed:seed)
        let water = Hydrology(seed:seed,around:Point(176,-12)*32768)
        // Two surveyed bends on opposite slopes. The earlier fixed-depth
        // cut left their middle samples over 75 m above the stream.
        let course = [Point(5754105.419,-394083.074),Point(5754018.619,-394120.952),
                      Point(5753927.323,-394164.421),Point(5753816.317,-394213.335)]
        for (a,b) in zip(course,course.dropFirst()) {
            for i in 0...12 {
                let p = a+(b-a)*(Double(i)/12)
                let s = water.sample(p,ground:world.height(p))
                let depth = (s.surface ?? s.bed)-s.bed
                XCTAssertGreaterThan(depth,0,"Dry spur at \(p)")
                XCTAssertLessThanOrEqual(depth,3.81)
            }
        }
    }

    func testIndependentFeederSurveysAgreeAtTileCornerAndAlongBothBanks() {
        let seed:UInt32 = 1_710_910_066
        let origin = Point(105,-5)*32768
        let world = WorldGeography(seed:seed)
        let home = Hydrology(seed:seed,around:origin)
        var flowing = 0
        for normal in [Point(1,0),Point(0,1)] {
            let neighbour = Hydrology(seed:seed,around:origin+normal*32768)
            let tangent = Point(-normal.y,normal.x)
            for k in -256...256 {
                let p = origin+normal*16384+tangent*Double(k*64)
                let ground = world.height(p)
                let s = home.sample(p,ground:ground)
                XCTAssertEqual(s,neighbour.sample(p,ground:ground))
                if s.kind == .river { flowing += 1 }
            }
        }
        XCTAssertGreaterThan(flowing,0)
    }
}
