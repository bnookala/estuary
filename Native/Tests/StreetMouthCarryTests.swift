import XCTest
import simd
@testable import EstuaryKit

final class StreetMouthCarryTests:XCTestCase {
    private func plan(_ arms:[(Point,Point,Double)]) -> StreetMouths {
        let graph = CitySurvey.Graph(segments:arms.enumerated().map { i,e in
            .init(a:e.0,b:e.1,road:i,component:0,footpath:e.2<3)
        },occupied:[],components:[])
        return StreetMouths(graph,widths:arms.map { $0.2 },network:.init(regional:[]))
    }

    func testSkewCutReachesPastShortLinkOnTheCorrectSide() {
        let a = Point(-18,0), b = Point.zero, c = Point(3.68,0), d = Point(40,0)
        for sign in [-1.0,1.0] {
            let branch = c+Point(-30,40*sign)
            let arms = [(a,b,7.2),(b,c,7.2),(c,d,7.2),(b,Point(0,-47*sign),7.2),(c,branch,10.2)]
            for reversed in [false,true] {
                let layout = plan(reversed ? arms.map { ($0.1,$0.0,$0.2) }:arms)
                let near = layout.cut(b,toward:a,width:7.2,atEnd:!reversed)
                let far = layout.cut(c,toward:b,width:7.2,atEnd:!reversed)
                let propagated = (5.1+5.25*0.6)/0.8-3.68
                let positive = (sign<0) != reversed
                XCTAssertEqual(positive ? near.positive:near.negative,propagated,accuracy:0.001)
                XCTAssertEqual(positive ? near.negative:near.positive,3.6,accuracy:0.001)
                XCTAssertEqual(max(far.positive,far.negative),propagated+3.68,accuracy:0.001)
                XCTAssertEqual(Int(near.packed())>>16,0)
            }
        }
    }

    func testCarryStopsAtDifferentWidthBendOrUnconnectedCrossing() {
        let a = Point(-50,0), b = Point.zero, c = Point(3,0)
        let d = Point(60,0), branch = Point(3,60)
        for width in [2.7,9.5] {
            let layout = plan([(a,b,8),(b,c,width),(c,d,8),(c,branch,12)])
            XCTAssertEqual(layout.cut(b,toward:a,width:8).positive,0)
            XCTAssertEqual(layout.cut(b,toward:a,width:8).negative,0)
        }
        let isolated = plan([(a,b,8),(b,d,8),(c,branch,12),(c,Point(3,-60),12)])
        XCTAssertEqual(isolated.cut(b,toward:a,width:8).packed(),0)
        let bend = Point(3,1)
        let turn = plan([(a,b,8),(b,bend,8),(bend,d,8),(bend,branch,12)])
        let local = plan([(a,b,8),(b,bend,8)])
        XCTAssertEqual(turn.cut(b,toward:a,width:8).packed(),local.cut(b,toward:a,width:8).packed())
    }

    func testCarrySubtractsEverySplitAndStopsAtTheEndOfTheOpening() {
        let a = Point(-40,0), b = Point.zero, c = Point(1,0), d = Point(3,0)
        for gap in [2.0,8.0] {
            let e = d+Point(gap,0)
            let layout = plan([(a,b,8),(b,c,8),(c,d,8),(d,e,8),(e,Point(100,0),8),(e,e+Point(0,60),12)])
            let cut = layout.cut(b,toward:a,width:8)
            XCTAssertEqual(cut.positive,max(0,6-3-gap),accuracy:0.001)
            XCTAssertEqual(cut.negative,0)
        }
    }
}
