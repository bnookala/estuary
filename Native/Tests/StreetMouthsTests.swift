import XCTest
import simd
@testable import EstuaryKit

final class StreetMouthsTests: XCTestCase {
    private func plan(_ arms:[(Point,Point,Double)], network:StreetNetworkMap = .init(regional:[]))
        -> (StreetMouths,CitySurvey.Graph) {
        let graph = CitySurvey.Graph(segments:arms.enumerated().map { i,e in
            .init(a:e.0,b:e.1,road:i,component:0,footpath:e.2<3)
        },occupied:[],components:[])
        return (StreetMouths(graph,widths:arms.map { $0.2 },network:network),graph)
    }

    func testTeeFacesTheRightWayRegardlessOfSurveyDirection() {
        let center = Point(130,-240)
        // Rotate the entire plan, preserving the handedness at both ends.
        for i in 0..<32 {
            let angle = Double(i)*Double.pi/16
            let east = Point(cos(angle),sin(angle))*80
            let south = Point(-east.y,east.x)
            let (layout,graph) = plan([(center-south,center,12),(center,center+south,12),
                                        (center+east,center,7)])
            let start = layout.cut(center,toward:center+south,width:12)
            let end = layout.cut(center,toward:center-south,width:12,atEnd:true)
            XCTAssertEqual(start.positive,3.5,accuracy:0.001)
            XCTAssertEqual(end.packed(),start.packed())
            XCTAssertEqual(start.negative,0)
            XCTAssertFalse(start.stop)
            let side = layout.cut(center,toward:center+east,width:7,atEnd:true)
            XCTAssertTrue(side.stop)
            XCTAssertEqual(Int(side.packed()),65536 + 48*257)
            XCTAssertEqual(Int(side.packed(4)),65536 + 16*257)
            XCTAssertEqual(side.packed(6),0)
            layout.corners(graph) { _ in XCTFail("A tee has no uncovered outside bend") }
        }
    }

    func testOutsideSectorOnlyCoversBendAndPathEndsAtSidewalk() throws {
        let (plan,graph) = plan([(.zero,Point(0,60),8),(.zero,Point(60,0),8),(.zero,Point(-60,0),2.7)])
        var corners = [StreetMouths.Corner]()
        plan.corners(graph) { corners.append($0) }
        XCTAssertEqual(corners.count,1)
        let turn = try XCTUnwrap(corners.first)
        XCTAssertEqual(turn.radius,5.65,accuracy:0.001)
        XCTAssertEqual(turn.cosine,sqrt(0.5),accuracy:0.001)
        XCTAssertLessThan(turn.outward.x,0)
        XCTAssertLessThan(turn.outward.y,0)
        XCTAssertEqual(plan.footwayInset(.zero,toward:Point(-60,0)),5.2,accuracy:0.001)
    }

    func testConnectorOpensAnActualNodeButNotTheStreetBelow() {
        var network = StreetNetworkMap(regional:[])
        network.append(.zero,Point(30,0),.connector)
        network.append(Point(-30,60),Point(50,60),.connector)
        let (layout,_) = plan([(Point(0,-60),.zero,9),(.zero,Point(0,60),9),(Point(0,60),Point(0,120),9)],network:network)
        XCTAssertGreaterThan(layout.cut(.zero,toward:Point(0,60),width:9).positive,0)
        XCTAssertEqual(layout.cut(Point(0,60),toward:Point(0,120),width:9).packed(),0)
    }

    func testSkewBridgeKeepsBothParapetsClearOfTheReceivingStreet() {
        for i in 0..<32 {
            let theta = Double(i)*Double.pi/16
            let axis = Point(cos(theta),sin(theta))
            let side = Point(axis.y,-axis.x)
            let arm = side*0.8+axis*0.6
            var landing = StreetMouths.Landing()
            landing.include(axis:axis,width:10,arm:.init(arm,12))
            landing.include(axis:axis,width:10,arm:.init(-arm,12))
            XCTAssertGreaterThan(landing.positive,landing.negative)
            let right = axis*landing.setback(1)+side*6.7
            let left = axis*landing.setback(-1)-side*5
            for point in [right,left] {
                let clearance = simd_length(point-arm*simd_dot(arm,point))
                XCTAssertEqual(clearance,6.7,accuracy:0.001)
            }
            XCTAssertGreaterThan(landing.paint,landing.positive)
        }
    }

    func testWideApproachTapersIntoOuterBendWithoutCreatingAStop() {
        let (layout,_) = plan([(.zero,Point(0,-100),11.3),(.zero,Point(100,0),7.6)])
        let broad = layout.cut(.zero,toward:Point(0,-100),width:11.3)
        let narrow = layout.cut(.zero,toward:Point(100,0),width:7.6)
        XCTAssertEqual(broad.taper,2.5,accuracy:0.001)
        XCTAssertEqual(narrow.taper,0)
        XCTAssertEqual(Int(broad.packed())>>17,10)
        XCTAssertEqual(Int(broad.packed()) & (1<<16),0)
        XCTAssertEqual(broad.packed(20),0)
        XCTAssertEqual(max(narrow.positive,narrow.negative),3.8,accuracy:0.001)
    }

    func testCentreStripeContinuesAcrossATeeOnlyOnTheThroughRoad() {
        let host = Point(0,100)
        let minor = Point(100,0)
        let (tee,_) = plan([(.zero,host,12),(.zero,-host,12),(.zero,minor,7)])
        let through = tee.cut(.zero,toward:host,width:12)
        XCTAssertNotEqual(Int(through.packed()) & (1<<21),0)
        XCTAssertEqual(through.packed(20),0)
        XCTAssertFalse(tee.cut(.zero,toward:minor,width:7).median)
        let (cross,_) = plan([(.zero,host,12),(.zero,-host,12),(.zero,minor,7),(.zero,-minor,7)])
        XCTAssertFalse(cross.cut(.zero,toward:host,width:12).median)
    }
}
