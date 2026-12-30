import XCTest
import simd
@testable import EstuaryKit

final class SkewGardenTests:XCTestCase {
    private let front = Point(49,-27), axis = Point(0.6,0.8), inward = Point(-0.8,0.6)
    private let curb = 6.0, slope = tan(5*Double.pi/180)

    private func lawn(_ skew:Double, blocked:(Point)->Bool = { _ in false },
                      paved:(Point)->Bool = { _ in false }) -> [EntrancePlot] {
        // A two-metre walk reaches the farther corner of the tilted curb
        // and laps 35 cm under the sidewalk. Grass must stop on the lot.
        let gap = curb+abs(skew)+0.35
        return EntrancePlot.fit(shrubs:[],front:front,axis:axis,halfWidth:6,
            gap:gap,landing:2,seed:3,ground:{ _ in 10 },blocked:blocked,paved:{ q in
                let x = simd_dot(q-front,axis), depth = simd_dot(front-q,inward)
                return depth>curb+x*skew+1e-8 || paved(q)
            },row:17)
    }

    func testSkewedCurbKeepsTurfClearOfPavementInBothDirections() {
        for skew in [-slope,slope] {
            let plots = lawn(skew)
            XCTAssertEqual(plots.count,2)
            XCTAssertNotEqual(plots.first?.depth,plots.last?.depth)
            for plot in plots {
                XCTAssertFalse(plot.bed)
                XCTAssertGreaterThan(plot.width,0)
                XCTAssertGreaterThan(plot.depth,0)
                for x in [-0.5,0.5] {
                    for z in [-0.5,0.5] {
                        let p = plot.center+axis*(plot.width*x)+inward*(plot.depth*z)
                        let along = simd_dot(p-front,axis), depth = simd_dot(front-p,inward)
                        XCTAssertLessThanOrEqual(abs(along),6+1e-8)
                        XCTAssertGreaterThanOrEqual(depth,-1e-8)
                        XCTAssertLessThanOrEqual(depth,curb+along*skew+1e-8)
                    }
                }
            }
        }
    }

    func testCurbOverlapCannotHideACrossingOrBlockedWalkingLine() {
        for skew in [-slope,slope] {
            XCTAssertTrue(lawn(skew,paved:{ q in
                abs(simd_dot(front-q,inward)-curb/2)<0.65
            }).isEmpty)
            XCTAssertTrue(lawn(skew,blocked:{ q in
                abs(simd_dot(q-front,axis))<0.1
            }).isEmpty)
        }
    }
}
