import XCTest
import simd
@testable import EstuaryKit

final class BorderPlantingTests:XCTestCase {
    private let front = Point(103,-19), u = Point(-0.8,0.6), v = Point(-0.6,-0.8)

    private func garden(_ seed:UInt32, _ width:Double = 11,
                        ground:(Point)->Double = { _ in 9 },
                        blocked:(Point)->Bool = { _ in false },
                        paved:(Point)->Bool = { _ in false }) -> [EntranceGarden.Shrub] {
        EntranceGarden.fit(seed:seed,front:front,axis:u,halfWidth:width,depth:5.5,
                           landing:2,ground:ground,blocked:blocked,paved:paved)
    }

    func testLongerBordersPreserveDoorPlantingOnRotatedFrontages() {
        var extended = 0
        for seed in UInt32(0)..<64 {
            // At 6.8 m the original group has the same freedom to spread,
            // but there is no extra border alongside it.
            let compact = garden(seed,6.8), wide = garden(seed)
            XCTAssertEqual(wide,garden(seed))
            XCTAssertEqual(Array(wide.prefix(compact.count)),compact)
            guard wide.count>compact.count else { continue }
            extended += 1
            XCTAssertTrue((2...3).contains(wide.count-compact.count))
            for s in wide.dropFirst(compact.count) {
                let x = simd_dot(s.point-front,u), d = simd_dot(front-s.point,v)
                let r = s.spread/1.76
                XCTAssertGreaterThan(x*simd_dot(compact[0].point-front,u),0)
                XCTAssertGreaterThan(abs(x)-r,1.38)
                XCTAssertLessThan(abs(x)+r,10.8)
                XCTAssertGreaterThan(d-r,0.25)
                XCTAssertLessThan(d+r,2)
            }
        }
        XCTAssertGreaterThan(extended,0)
        XCTAssertLessThan(extended,64)
    }

    func testCrossingOrCreaseRetainsOriginalBeds() throws {
        let seed = try XCTUnwrap((UInt32(0)..<64).first { garden($0).count>garden($0,6.8).count })
        let compact = garden(seed,6.8), wide = garden(seed)
        let first = wide[compact.count].point
        func crossing(_ q:Point) -> Bool { simd_length(q-first)<0.15 }
        XCTAssertEqual(garden(seed,paved:crossing),compact)
        XCTAssertEqual(garden(seed,blocked:crossing),compact)
        XCTAssertEqual(garden(seed,ground:{ crossing($0) ? 10:9 }),compact)

        // A strip beyond the original beds, clear of every additional
        // root square, still cuts across the wider mulch panel.
        let edge = compact.map { abs(simd_dot($0.point-front,u)) }.max() ?? 0
        func strip(_ q:Point) -> Bool {
            abs(simd_dot(q-front,u))>edge+1.2 && simd_dot(front-q,v)>2.1
        }
        XCTAssertEqual(garden(seed,blocked:strip),compact)
    }
}
