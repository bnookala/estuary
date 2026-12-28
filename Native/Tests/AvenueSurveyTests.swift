import XCTest
import simd
@testable import EstuaryKit

final class AvenueSurveyTests: XCTestCase {
    private typealias Graph = CitySurvey.Graph

    private func edge(_ a:Point,_ b:Point,_ id:Int) -> Graph.Segment {
        .init(a:a,b:b,road:id,component:5,footpath:false)
    }
    private func avenue(level:Double = 5.62) -> AvenueSurvey {
        AvenueSurvey([RoadEdge(a:Point(0,-400),b:Point(0,400),form:.avenue,
                                boulevard:true,levels:Point(repeating:level))])
    }
    private func lots() -> Graph {
        let a = Point(23,-110), b = Point(26,110)
        return .init(segments:[
            edge(a,b,0),
            edge(Point(-99,-110),a,1),edge(a,Point(110,-110),1),
            edge(Point(-99,110),b,2),edge(b,Point(110,110),2)
        ],occupied:[5,6],components:[5,5])
    }

    func testAvenueInheritsFrontageAndKeepsCrossStreets() {
        var reserve = Clearing()
        let original = lots()
        let result = avenue().adopt(original,ground:{ _ in 5 },clear:{ _,_ in true },reserve:&reserve)
        XCTAssertEqual(result.occupied,original.occupied)
        XCTAssertEqual(result.components,original.components)
        XCTAssertEqual(result.segments.count,4)
        XCTAssertFalse(result.segments.contains { $0.road==0 })
        for arm in result.segments {
            XCTAssertLessThan(min(abs(arm.a.x),abs(arm.b.x)),0.001)
            XCTAssertEqual(arm.a.y,arm.b.y,accuracy:0.001)
        }
    }

    func testNoFalseWeldAtViaductOrBlockedApproach() {
        let original = lots()
        var reserve = Clearing()
        for plan in [avenue(level:16),avenue()] {
            let high = plan.roads[0].levels!.x>10
            let result = plan.adopt(original,ground:{ _ in 5 },clear:{ _,_ in high },reserve:&reserve)
            XCTAssertEqual(result.segments.map(\.a),original.segments.map(\.a))
            XCTAssertEqual(result.segments.map(\.b),original.segments.map(\.b))
        }
    }

    func testObliqueLandingKeepsTheAvenueOpenForAFutureCrossing() {
        let p = Point(10,0)
        let graph = Graph(segments:[
            edge(p,Point(150,0),0),edge(p,Point(48,65),1)
        ],occupied:[],components:[])
        var reserve = Clearing()
        let result = avenue().adopt(graph,ground:{ _ in 5 },clear:{ _,_ in true },reserve:&reserve)
        let ends = result.segments.flatMap { [$0.a,$0.b] }
        XCTAssertEqual(ends.filter { simd_length($0)<0.01 }.count,1)
        XCTAssertEqual(ends.filter { simd_distance($0,Point(34,0))<0.01 }.count,3)
    }

    func testShallowBranchEntersSideStreetRatherThanFiveWayJunction() {
        let p = Point(13,0)
        let graph = Graph(segments:[
            edge(p,Point(138,0),0), edge(p,Point(-130,0),0), edge(p,Point(65,195),1)
        ],occupied:[],components:[])
        var reserve = Clearing()
        let result = avenue().adopt(graph,ground:{ _ in 5 },clear:{ _,_ in true },reserve:&reserve)
        XCTAssertEqual(result.segments.count,4)
        let ends = result.segments.flatMap { [$0.a,$0.b] }
        XCTAssertEqual(ends.filter { simd_length($0)<0.01 }.count,2)
        XCTAssertEqual(ends.filter { simd_distance($0,Point(34,0))<0.01 }.count,3)
        XCTAssertTrue(reserve.contains(Point(34,0)))
    }
}
