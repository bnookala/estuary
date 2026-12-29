import XCTest
import simd
@testable import EstuaryKit

final class EntranceGardenTests:XCTestCase {
    func testShrubsStayBehindTheSidewalkAndBesideTheLanding() {
        let front = Point(9,22), u = Point(-0.8,0.6), v = Point(-u.y,u.x)
        func garden(_ seed:UInt32) -> [EntranceGarden.Shrub] {
            EntranceGarden.fit(seed:seed,front:front,axis:u,halfWidth:6,depth:6,landing:3.2,
                               ground:{ _ in 10 },blocked:{ _ in false },paved:{ _ in false })
        }
        var counts = Set<Int>(), sides = Set<Bool>()
        for seed in UInt32(0)..<80 {
            let shrubs = garden(seed)
            XCTAssertEqual(shrubs,garden(seed))
            counts.insert(shrubs.count)
            for s in shrubs {
                let x = simd_dot(s.point-front,u), z = simd_dot(front-s.point,v)
                sides.insert(x>0)
                let r = s.spread/2
                XCTAssertGreaterThan(abs(x)-r,1.6+0.38)
                XCTAssertLessThan(abs(x)+r,6-0.2)
                XCTAssertGreaterThan(z-r,0.25)
                XCTAssertLessThan(z+r,6-0.85)
                XCTAssertLessThan(s.base+s.height,11.2)
            }
        }
        XCTAssertTrue(counts.contains(3))
        XCTAssertTrue(counts.contains(6))
        XCTAssertEqual(sides.count,2)
    }

    func testShortNarrowSteepBlockedAndPavedVergeStayClear() {
        func plant(_ width:Double = 8,_ depth:Double = 5,ground:(Point)->Double = { _ in 8 },
                   blocked:(Point)->Bool = { _ in false },paved:(Point)->Bool = { _ in false }) -> Int {
            EntranceGarden.fit(seed:108,front:.zero,axis:Point(1,0),halfWidth:width,depth:depth,
                landing:3.2,ground:ground,blocked:blocked,paved:paved).count
        }
        XCTAssertGreaterThanOrEqual(plant(),2)
        XCTAssertEqual(plant(4),0)
        XCTAssertEqual(plant(6,2.8),0)
        XCTAssertEqual(plant(ground:{ 8+$0.x*0.2 }),0)
        XCTAssertEqual(plant(blocked:{ _ in true }),0)
        XCTAssertEqual(plant(paved:{ _ in true }),0)
        XCTAssertEqual(plant(blocked:{ $0.x<0 },paved:{ $0.x>=0 }),0)
    }
}
