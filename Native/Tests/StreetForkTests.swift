import Foundation
import simd
import XCTest
@testable import EstuaryKit

final class StreetForkTests: XCTestCase {
    private typealias Graph = CitySurvey.Graph

    private func survey() throws -> (CitySurvey, Int) {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (base,_) = try Directory.cruiseAssets(url:url,seed:148_447_388)
        let tile = CruiseColumn(1085,row:-2890,directory:&base,procedural:true)
        let plan = CitySurvey(tile,Landscape(directory:base,cruise:tile))
        return (plan,try XCTUnwrap(plan.roads.firstIndex { $0.width<8 }))
    }

    func testSkewTeesSeparateOnEitherSideWithoutMovingDestinations() throws {
        let (plan,road) = try survey()
        for i in 0..<12 {
            let angle = Double(i)*Double.pi/6
            let u = Point(cos(angle),sin(angle))
            let v = Point(-u.y,u.x)*(i%2==0 ? 1.0:-1.0)
            let p = Point(384.5,-122.4)
            let q = p+u*7+v*2
            let ends = [p-u*100,p+u*125,p+v*108,p+u*149+v*45]
            func link(_ x:Point,_ y:Point) -> Graph.Segment {
                Graph.Segment(a:x,b:y,road:road,component:0,footpath:false)
            }
            let g = Graph(segments:[link(ends[0],p),link(p,ends[1]),link(p,q),link(q,ends[2]),link(ends[3],q)],
                          occupied:[],components:[])
            var reserve = Clearing()
            let blocked = g.refiningBlocks(plan,clear:{ _,_ in false },reserve:&reserve)
            XCTAssertEqual(g.segments.map(\.a),blocked.segments.map(\.a))
            XCTAssertEqual(g.segments.map(\.b),blocked.segments.map(\.b))
            let result = g.refiningBlocks(plan,clear:{ _,_ in true },reserve:&reserve)
            let nodes = ApproachIndex(plan,result).streets
            let tees = nodes.filter { $0.value.count==3 }
            XCTAssertEqual(tees.count,2)
            let other = try XCTUnwrap(tees.keys.first { $0 != p })
            XCTAssertGreaterThan(simd_distance(p,other),24)
            XCTAssertLessThan(abs(simd_dot(simd_normalize(other-p),u)),0.01)
            for e in ends { XCTAssertEqual(nodes[ApproachIndex.node(e)]?.count,1) }
        }
    }

    func testFiveWayBecomesCrossAndSideStreetWithAllFiveEndsReachable() throws {
        let (plan,road) = try survey()
        func link(_ a:Point,_ b:Point) -> Graph.Segment {
            .init(a:a,b:b,road:road,component:0,footpath:false)
        }
        let p = Point.zero, a = Point(-3,0), b = Point(3,0)
        let ends = [Point(-105,0),Point(95,0),Point(0,-120),Point(0,135),Point(-140,58)]
        let g = Graph(segments:[link(a,p),link(p,b),link(ends[0],a),link(b,ends[1]),
                                link(a,ends[2]),link(ends[3],b),link(p,ends[4])],occupied:[],components:[])
        var reserve = Clearing()
        XCTAssertEqual(g.refiningBlocks(plan,clear:{ _,_ in false },reserve:&reserve).segments.count,7)
        let result = g.refiningBlocks(plan,clear:{ _,_ in true },reserve:&reserve)
        let nodes = ApproachIndex(plan,result).streets
        XCTAssertEqual(nodes[p]?.count,4)
        XCTAssertEqual(nodes[Point(0,38)]?.count,3)
        var network = StreetNetworkMap(regional:[])
        for line in result.segments { network.append(line.a,line.b,.metro) }
        for e in ends { XCTAssertEqual(try XCTUnwrap(network.route(from:p,to:e)).last,e) }
    }
}
