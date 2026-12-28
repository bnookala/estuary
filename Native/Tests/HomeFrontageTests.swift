import XCTest
@testable import EstuaryKit

final class HomeFrontageTests: XCTestCase {
    func testRetiredShortcutUsesCollectorCurb() throws {
        let graph = CitySurvey.Graph(segments:[
            .init(a:Point(0,0),b:Point(100,0),road:0,component:0,footpath:true),
            .init(a:Point(0,0),b:Point(85,18),road:1,component:0,footpath:false),
            .init(a:Point(85,18),b:Point(100,0),road:2,component:0,footpath:false)
        ],occupied:[],components:[])
        let widths = [2.7,12.6,10.0]
        let mouths = StreetMouths(graph,widths:widths,network:.init(regional:[]))
        XCTAssertTrue(mouths.repeatsSidewalk(Point(0,0),Point(100,0)))
        let front = HomeFrontage(graph,roads:3,widths:widths,mouths:mouths)
        let gap = try XCTUnwrap(front.gap(0,from:Point(48,-12),inward:Point(0,-1),width:1.65))
        XCTAssertGreaterThan(gap,13)
        XCTAssertLessThan(gap,17)
        XCTAssertNil(front.gap(0,from:Point(150,-12),inward:Point(0,-1),width:1.65))
    }
}
