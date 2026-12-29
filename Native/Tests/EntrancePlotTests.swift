import XCTest
import simd
@testable import EstuaryKit

final class EntrancePlotTests:XCTestCase {
    private let front = Point(19,-31), u = Point(-0.8,0.6), v = Point(-0.6,-0.8)

    private func plots(ground:(Point)->Double = { _ in 8 },
                       blocked:(Point)->Bool = { _ in false },
                       paved:(Point)->Bool = { _ in false }) -> [EntrancePlot] {
        let shrubs = [-4.0,-2.56,2.56,4.0].map { x -> EntranceGarden.Shrub in
            let p = front+u*x-v*1.16
            return .init(point:p,spread:1,height:1,base:ground(p)-0.21,color:0x536f3e)
        }
        return EntrancePlot.fit(shrubs:shrubs,front:front,axis:u,halfWidth:4.8,
                                gap:3,landing:3.2,seed:1,ground:ground,blocked:blocked,paved:paved)
    }

    func testRotatedBedsClearLandingAndFollowGradeAtEveryCorner() {
        func grade(_ q:Point) -> Double {
            8+0.03*simd_dot(q-front,u)-0.04*simd_dot(q-front,v)
        }
        let result = plots(ground:grade)
        XCTAssertEqual(result.filter(\.bed).count,2)
        XCTAssertEqual(result.count,3)
        for p in result {
            for x in [-0.5,0.5] {
                for z in [-0.5,0.5] {
                    let corner = p.center+u*(x*p.width)+v*(z*p.depth)
                    let lateral = abs(simd_dot(corner-front,u)), depth = simd_dot(front-corner,v)
                    let surface = p.start+x*p.bank+(z+0.5)*p.rise
                    XCTAssertEqual(surface-grade(corner),p.bed ? 0.128:0.065,accuracy:0.00001)
                    if p.bed {
                        XCTAssertGreaterThanOrEqual(lateral,1.8-0.00001)
                        XCTAssertLessThanOrEqual(lateral,4.68+0.00001)
                        XCTAssertGreaterThanOrEqual(depth,0.1-0.00001)
                        XCTAssertLessThanOrEqual(depth,2.4+0.00001)
                    } else {
                        XCTAssertEqual(lateral,4.8,accuracy:0.00001)
                        XCTAssertEqual(depth,z<0 ? 2.65:0,accuracy:0.00001)
                    }
                }
            }
        }
    }

    func testInterferenceBetweenShrubsRejectsOnlyAffectedBed() throws {
        // A narrow obstacle between two clear root centres.
        func gap(_ q:Point) -> Bool {
            abs(simd_dot(q-front,u)-3.25)<0.36
        }
        for result in [plots(blocked:gap),plots(paved:gap)] {
            let beds = result.filter(\.bed)
            XCTAssertEqual(beds.count,1)
            let remaining = try XCTUnwrap(beds.first)
            XCTAssertLessThan(simd_dot(remaining.center-front,u),0)
        }
        XCTAssertTrue(plots(paved:{ _ in true }).isEmpty)
        XCTAssertTrue(plots(ground:{ 8+0.06*simd_dot($0-self.front,self.u) }).isEmpty)
    }
}
