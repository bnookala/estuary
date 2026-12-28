import XCTest
import simd
@testable import EstuaryKit

final class StreetPaintTests: XCTestCase {
    private func tee(_ west:Point, _ east:Point, _ branch:Point, width:Double = 12.6,
                     branchWidth:Double = 7.6) -> StreetMouths {
        let graph = CitySurvey.Graph(segments:[west,east,branch].enumerated().map {
            .init(a:.zero,b:$0.element,road:$0.offset,component:0,footpath:false)
        },occupied:[],components:[])
        return StreetMouths(graph,widths:[width,width,branchWidth],network:.init(regional:[]))
    }

    func testNoThroughStripeInsideAStaggerOrSkewMerge() {
        let u = Point(1,0), v = Point(0,1)
        for (run,branch) in [(11.8,v*80),(80.0,Point(62,59))] {
            let a = -u*run, b = u*87
            let layout = tee(a,b,branch)
            for arm in [a,b] {
                let cut = layout.cut(.zero,toward:arm,width:12.6)
                XCTAssertFalse(cut.median)
                XCTAssertEqual(Int(cut.packed()) & (1<<21),0)
            }
        }
        let ordinary = tee(-u*80,u*87,v*80)
        XCTAssertTrue(ordinary.cut(.zero,toward:u*87,width:12.6).median)
    }

    func testInsideWalkClearsTheOtherLaneAlongItsFullWidth() {
        let u = Point(1,0)
        for sign in [-1.0,1.0] {
            let branch = Point(0.8,0.6*sign)
            let layout = tee(-u*80,u*87,branch*100)
            let cut = layout.cut(.zero,toward:u*87,width:12.6)
            let outer = Point(max(cut.negative,cut.positive),sign*(6.3+2.3))
            XCTAssertEqual(simd_length(outer-branch*simd_dot(outer,branch)),3.8,accuracy:0.001)
            XCTAssertEqual(min(cut.negative,cut.positive),0)
        }
    }
}
