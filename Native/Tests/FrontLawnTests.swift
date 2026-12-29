import XCTest
import simd
@testable import EstuaryKit

final class FrontLawnTests:XCTestCase {
    private func lawn(seed:UInt32 = 0, slope:Double = 0.025,
                      blocked:(Point)->Bool = { _ in false },
                      paved:(Point)->Bool = { _ in false }) -> EntrancePlot? {
        EntrancePlot.fit(shrubs:[],front:.zero,axis:Point(1,0),halfWidth:5,
            gap:5.35,landing:2,seed:seed,ground:{ 8+slope*$0.x+0.01*$0.y },
            blocked:blocked,paved:paved,title:.init(lo:-8,hi:6),row:9).first
    }

    func testOffCentreTitleAndRowColourFollowTheSurvey() throws {
        let a = try XCTUnwrap(lawn())
        XCTAssertFalse(a.bed)
        XCTAssertEqual(a.center.x-a.width/2,-8,accuracy:1e-8)
        XCTAssertEqual(a.center.x+a.width/2,6,accuracy:1e-8)
        XCTAssertEqual(a.depth,5,accuracy:1e-8)
        XCTAssertEqual(a.bank,0.35,accuracy:1e-8)
        XCTAssertEqual(a.rise,0.05,accuracy:1e-8)
        XCTAssertEqual(a.tint,try XCTUnwrap(lawn(seed:24)).tint)
    }

    func testBlockedWingsFallBackToWallButSteepOrBlockedWallStaysClear() throws {
        let left = try XCTUnwrap(lawn(blocked:{ $0.x < -6 }))
        let right = try XCTUnwrap(lawn(paved:{ $0.x > 5.5 }))
        XCTAssertEqual(left,right)
        XCTAssertEqual(left.width,10,accuracy:1e-8)
        XCTAssertEqual(left.center.x,0,accuracy:1e-8)
        XCTAssertNil(lawn(slope:0.06))
        XCTAssertNil(lawn(blocked:{ abs($0.x)<1 }))
    }

    func testPlantingKeepsDoorAndCurbFixedAndLeavesShortApproachBare() throws {
        let style = FacadeStyle.make(use:.apartment,neighborhood:.residential,seed:18)
        for gap in [3.0,6.0] {
            let front = Point(0,gap), axis = Point(1,0)
            var walk = try XCTUnwrap(EntryWalk.fitPainted(style:style,front:front,axis:axis,
                offset:1,span:14,distance:{ _ in gap },ground:{ _ in 8 },
                blocked:{ _ in false },paved:{ _ in false }))
            walk.garden(front:front,axis:axis,halfWidth:5,title:.init(lo:-8,hi:6),
                        seed:2,row:9,district:.residential,ground:{ _ in 8 },
                        blocked:{ _ in false },paved:{ _ in false })
            XCTAssertEqual(walk.center.y-walk.depth/2,0,accuracy:1e-8)
            XCTAssertEqual(walk.center.y+walk.depth/2,gap,accuracy:1e-8)
            if gap<3.6 {
                XCTAssertTrue(walk.planting.isEmpty && walk.shrubs.isEmpty)
            } else {
                let grass = try XCTUnwrap(walk.planting.first { !$0.bed })
                XCTAssertEqual(grass.width,14,accuracy:1e-8)
                XCTAssertEqual(grass.tint,try XCTUnwrap(lawn()).tint)
            }
        }
    }
}
