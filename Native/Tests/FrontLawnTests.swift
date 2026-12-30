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

    func testBlockedWingKeepsTheOtherBoundary() throws {
        let left = try XCTUnwrap(lawn(blocked:{ $0.x < -6 }))
        let right = try XCTUnwrap(lawn(paved:{ $0.x > 5.5 }))
        XCTAssertEqual(left.center.x-left.width/2,-5,accuracy:1e-8)
        XCTAssertEqual(left.center.x+left.width/2,6,accuracy:1e-8)
        XCTAssertEqual(right.center.x-right.width/2,-8,accuracy:1e-8)
        XCTAssertEqual(right.center.x+right.width/2,5,accuracy:1e-8)
        let both = try XCTUnwrap(lawn(blocked:{ $0.x < -6 },paved:{ $0.x > 5.5 }))
        XCTAssertEqual(both.width,10,accuracy:1e-8)
        XCTAssertEqual(both.center.x,0,accuracy:1e-8)
        XCTAssertNil(lawn(slope:0.06))
        XCTAssertNil(lawn(blocked:{ abs($0.x)<1 }))
        XCTAssertNil(lawn(paved:{ abs($0.x)<0.01 }))
    }

    func testRetryCannotSkipAnObstructionBetweenNewSampleColumns() throws {
        // Column 7 of the first 9 intervals lands at x = 2.889.
        // The shorter panels have no column at this point.
        let x = -8.0+14.0*7/9
        XCTAssertNil(lawn(blocked:{ abs($0.x-x)<0.01 }))
        func planted(_ side:Double) -> [EntrancePlot] {
            let shrubs = [2.1,3.3].map { offset in
                EntranceGarden.Shrub(point:Point(side*offset,-1.25),spread:1,height:1,base:8,color:0)
            }
            return EntrancePlot.fit(shrubs:shrubs,front:.zero,axis:Point(1,0),halfWidth:5,
                gap:5.35,landing:2,seed:2,ground:{ _ in 8 },blocked:{ abs($0.x-x)<0.01 },
                paved:{ _ in false },title:.init(lo:-8,hi:6),row:9)
        }
        let left = planted(-1)
        XCTAssertEqual(left.filter(\.bed).count,1)
        XCTAssertFalse(planted(1).contains { !$0.bed })
        let panel = try XCTUnwrap(left.first { !$0.bed })
        XCTAssertEqual(panel.center.x-panel.width/2,-5,accuracy:1e-8)
        XCTAssertEqual(panel.center.x+panel.width/2,0,accuracy:1e-8)
    }

    func testRotatedGardenCanChangeBankBeneathTheWalk() {
        let axis = Point(0.6,0.8), front = Point(16,45)
        let plots = EntrancePlot.fit(shrubs:[],front:front,axis:axis,halfWidth:5,
            gap:5.35,landing:2,seed:2,ground:{ 8+0.025*abs(simd_dot($0-front,axis)) },
            blocked:{ _ in false },paved:{ _ in false },title:.init(lo:-8,hi:6),row:9)
        XCTAssertEqual(plots.count,2)
        for (index,p) in plots.enumerated() {
            let direction = index==0 ? -1.0:1.0
            XCTAssertEqual(simd_dot(p.center-front,axis),direction*2.5,accuracy:1e-8)
            XCTAssertEqual(p.width,5,accuracy:1e-8)
            XCTAssertEqual(p.depth,5,accuracy:1e-8)
            XCTAssertEqual(p.bank,direction*0.125,accuracy:1e-8)
            XCTAssertEqual(p.start-p.bank*direction/2,8.065,accuracy:1e-8)
        }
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
