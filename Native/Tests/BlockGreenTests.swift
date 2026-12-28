import XCTest
@testable import EstuaryKit

final class BlockGreenTests: XCTestCase {
    func testOnlyEnclosedClearTitlesBecomeGreens() throws {
        let corners = [Point(-67,-41),Point(67,-41),Point(67,41),Point(-67,41)]
        var paving = PavementSetbacks()
        func plan(_ density:Double = 0.8,blocked:(Point)->Bool = { _ in false }) -> PublicSpace? {
            let block = CitySurvey.Block(outline:corners.map{.init(p:$0,incoming:0)},seed:48,era:1,
                direction:Point(1,0),field:.init(density:density,jobs:0.42,bearing:0,corridor:0),
                center:.zero,style:12,park:false,industry:false)
            return BlockGreen.fit(block,paving:paving,setback:{ _ in 8 },ground:{ _ in 3 },blocked:blocked)
        }
        for i in corners.indices {
            XCTAssertNil(plan())
            paving.street(corners[i],corners[(i+1)%4],halfWidth:5.65)
        }
        let park = try XCTUnwrap(plan())
        XCTAssertNotEqual(park.use,.square)
        XCTAssertEqual(park.exits.count,4)
        for (v,d) in zip([park.axis,-park.axis,park.normal,-park.normal],park.exits) {
            XCTAssertTrue(paving.contains(v*d))
            XCTAssertFalse(paving.contains(v*(d-2)))
        }
        XCTAssertNil(plan(0.3))
        XCTAssertNil(plan(blocked:{ $0.x>25 }))
        paving.street(Point(0,-41),Point(0,41),halfWidth:5)
        XCTAssertNil(plan())
    }

    func testGreenOnLongTriangleMovesTowardWideEnd() throws {
        let corners = [Point(24,13),Point(-24,-13),Point(93,-161)]
        let center = corners.reduce(.zero,+)/3
        let block = CitySurvey.Block(outline:corners.indices.map{.init(p:corners[$0],incoming:$0)},
            seed:17,era:2,direction:Point(1,0),field:.init(density:0.78,jobs:0.8,bearing:0,corridor:0.3),
            center:center,style:7,park:false,industry:false)
        var paving = PavementSetbacks()
        for i in corners.indices {
            paving.street(corners[(i+2)%3],corners[i],halfWidth:5)
        }
        let green = try XCTUnwrap(BlockGreen.fit(block,paving:paving,setback:{ _ in 7 },
                                                ground:{ _ in 6 },blocked:{ _ in false }))
        XCTAssertGreaterThan(green.center.y,center.y)
        XCTAssertFalse(paving.contains(green.center))
        XCTAssertEqual(green.use,.garden)
    }
}
