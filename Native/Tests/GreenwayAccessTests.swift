import XCTest
import simd
@testable import EstuaryKit

final class GreenwayAccessTests:XCTestCase {
    private func frontage(_ width:Double = 2.7) -> HomeFrontage {
        let graph = CitySurvey.Graph(segments:[
            .init(a:.zero,b:Point(60,0),road:0,component:0,footpath:width==2.7)
        ],occupied:[],components:[])
        let mouths = StreetMouths(graph,widths:[width],network:nil)
        return HomeFrontage(graph,roads:1,widths:[width],mouths:mouths)
    }

    func testDoorCanMeetAVisibleGreenwayWithoutEnablingNewLots() throws {
        let f = frontage(), paths = [0:[PublicSpace.Edge(a:Point(8,0),b:Point(48,0),margin:1.35)]]
        for side in [-1.0,1.0] {
            let door = Point(25,7*side), inward = Point(0,side)
            XCTAssertNil(f.gap(0,from:door,inward:inward,width:2,infill:true))
            XCTAssertNil(f.pedestrianGap(0,from:door,inward:inward,width:2,walks:[:]))
            let d = try XCTUnwrap(f.pedestrianGap(0,from:door,inward:inward,width:2,walks:paths))
            XCTAssertEqual(d,6,accuracy:1e-9)
        }
    }

    func testBothEdgesAndLapFitInsideTheCutAtEachEnd() {
        let f = frontage()
        for reverse in [false,true] {
            let a = Point(8,0), b = Point(48,0)
            let paths = [0:[PublicSpace.Edge(a:reverse ? b:a,b:reverse ? a:b,margin:1.35)]]
            func distance(_ x:Double,_ inward:Point = Point(0,1)) -> Double? {
                f.pedestrianGap(0,from:Point(x,5.35),inward:inward,width:2,walks:paths)
            }
            XCTAssertNil(distance(8.9))
            XCTAssertNil(distance(47.1))
            XCTAssertNil(distance(25,Point(0,-1)))
            // At x=12.3 the full strip reaches the path but the outside
            // corner of its lap would protrude past the junction cut.
            XCTAssertNil(distance(12.3,Point(0.6,0.8)))
            XCTAssertEqual(distance(12.6,Point(0.6,0.8)) ?? 0,6.1,accuracy:1e-9)
        }
    }

    func testDoorAtEndOfGreenwayCanStillUseAdjoiningLocalCurb() throws {
        let graph = CitySurvey.Graph(segments:[
            .init(a:.zero,b:Point(40,0),road:0,component:0,footpath:true),
            .init(a:Point(40,0),b:Point(64,0),road:0,component:0,footpath:false)
        ],occupied:[],components:[])
        let widths = [2.7,7.5]
        let mouths = StreetMouths(graph,widths:widths,network:nil)
        let f = HomeFrontage(graph,roads:1,widths:widths,mouths:mouths)
        let segment = PublicSpace.Edge(a:Point(8,0),b:Point(37,0),margin:1.35)
        let door = Point(44,10), n = Point(0,1)
        XCTAssertNotNil(HomeGarden.footway([segment],from:door,inward:n,width:18))
        XCTAssertNil(HomeFrontage.pathGap(segment,from:door,inward:n,width:1.65))
        XCTAssertEqual(try XCTUnwrap(f.pedestrianGap(0,from:door,inward:n,width:1.65,
            walks:[0:[segment]],existingAccess:true)),4.95,accuracy:0.00001)
        XCTAssertNil(f.gap(0,from:Point(23,10),inward:n,width:3.3,streetOnly:true))
        XCTAssertNil(f.pedestrianGap(0,from:Point(38,10),inward:n,width:1.65,
                                     walks:[0:[segment]],existingAccess:true))
    }

    func testOrdinaryStreetAndArterialAccessStayUnchanged() {
        let door = Point(26,13), inward = Point(0,1)
        for width in [7.5,10,12.6] {
            let f = frontage(width)
            XCTAssertEqual(f.pedestrianGap(0,from:door,inward:inward,width:2,walks:[:]),
                           f.gap(0,from:door,inward:inward,width:2,infill:true))
        }
    }
}
