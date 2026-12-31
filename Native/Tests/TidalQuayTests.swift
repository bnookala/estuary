import XCTest
import simd
@testable import EstuaryKit

final class TidalQuayTests: XCTestCase {
    func testTraceFollowsHigherSurfaceOnEitherSideOfTheTideLimit() {
        let sea = Alignment.sea
        func bed(_ p:Point) -> Double { sea+0.08*(p.y+17) }
        func plane(_ p:Point) -> Double { sea+0.02*(p.x-7) }
        let shore = Waterfront.scan(step:32,count:6,ground:bed,ocean:{ _ in true },stage:plane)
        var length = 0.0
        for e in shore {
            length += e.length
            for p in [e.a,e.coast,e.b] {
                XCTAssertEqual(bed(p),max(sea,plane(p)),accuracy:0.00001)
                XCTAssertGreaterThan(bed(p+e.inland),max(sea,plane(p+e.inland)))
            }
        }
        XCTAssertEqual(length,103+89*sqrt(1+0.25*0.25),accuracy:0.0001)
        XCTAssertTrue(Waterfront.scan(step:32,count:6,ground:bed,ocean:{ _ in false },stage:plane).isEmpty)
    }

    func testLocalStageRejectsOnlyFloodedOrObstructedDecks() {
        func fits(_ height:Double,_ rise:Double,_ block:Bool = false) -> Bool {
            PierHead.dry(.zero,Point(40,0),inland:Point(0,1),deck:height,rise:rise,
                         water:{ -2+$0.x/25 },ground:{ _ in -2.5 },
                         blocked:{ block && abs($0.x-24)<1 && $0.y < -5 })
        }
        XCTAssertFalse(fits(-1.63,0))
        XCTAssertTrue(fits(0.35,1.6))
        XCTAssertFalse(fits(0.35,-1.6))
        XCTAssertFalse(fits(0.35,1.6,true))
    }

    func testPierNeedsDryEdgesAndRoomForBothCornersOfTheHead() {
        func clear(_ level:(Point)->Double?) -> Bool {
            PierHead.clear(.zero,Point(0,-120),axis:Point(1,0),deck:1.55,water:level,blocked:{ _ in false })
        }
        XCTAssertTrue(clear { _ in 0 })
        XCTAssertFalse(clear { $0.x>15 && $0.y < -127 ? 1.4:0 })
        XCTAssertFalse(clear { $0.x < -4 && abs($0.y+60)<1 ? nil:0 })
    }

    func testWaterCarriesSeparateMarineFlagsAndSignedDepth() throws {
        let grid:[Float] = [0,0,0,0,1,0,0, 1,0,0,0,1,0,0,
                            0,2,1,0,1,0,0, 1,0,1,0,1,0,0]
        var data = Data()
        let water = try XCTUnwrap(InlandWater.emit(grid,side:2,stages:[1,1,1,1],coast:[1,2,0,1],to:&data))
        XCTAssertTrue(water.valid(in:data))
        data.withUnsafeBytes { raw in
            let v = raw.bindMemory(to:Float.self)
            XCTAssertEqual([v[3],v[10],v[17]],[1,-1,1])
            XCTAssertEqual([v[5],v[12],v[19]],[1,0,2])
        }
    }

    func testLandingMeetsBackOfSlopedDeckAcrossWholePath() throws {
        let axis = Point(0.8,0.6), inland = Point(-0.6,0.8)
        let center = Point(125,230)
        for shift in [-0.4,0,0.4] {
            let direction = simd_normalize(inland+shift*axis)
            let right = Point(direction.y,-direction.x)
            func joint(_ length:Double) -> QuayLanding? {
                QuayLanding(center:center,axis:axis,grade:0.04,deck:1.7,length:length,
                            destination:center+direction*60)
            }
            XCTAssertNil(joint(4))
            let landing = try XCTUnwrap(joint(15))
            for edge in [-0.5,0.5] {
                let p = landing.start-center+edge*(4.5*right+Double(landing.trim.x)*direction)
                XCTAssertEqual(simd_dot(p,inland),5.26,accuracy:1e-6)
                XCTAssertEqual(landing.level+edge*Double(landing.trim.y),
                               1.706+0.04*simd_dot(p,axis),accuracy:1e-6)
            }
            XCTAssertTrue(landing.accepts(landing.level))
            // Centerline alone would pass, but one outer edge exceeds 6.5%.
            XCTAssertFalse(landing.accepts(landing.level+0.064*simd_length(landing.step)))
        }
    }
}
