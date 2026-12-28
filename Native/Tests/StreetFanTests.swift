import Foundation
import simd
import XCTest
@testable import EstuaryKit

final class StreetFanTests:XCTestCase {
    func testThreePointedApproachesBecomeOneCrossStreetAndATee() throws {
        let file = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (src,_) = try Directory.cruiseAssets(url:file,seed:2_771_845_844)
        let tile = try CruiseBake(-50155,row:-74734,directory:src)
        let net = try XCTUnwrap(tile.directory.streetNetwork)
        let tip = Point(14585.09,-13533.03), fork = Point(14579.87,-13526.38)
        XCTAssertFalse(net.edges.contains { $0.a==tip || $0.b==tip || $0.a==fork || $0.b==fork })
        let a = Point(14491.91,-13414.22), b = Point(14571.97,-13383.99)
        let cross = try XCTUnwrap(net.route(from:a,to:b))
        XCTAssertEqual(cross.count,3)
        let tee = try XCTUnwrap(cross.dropFirst().first)
        let other = Point(14495.40,-13262)
        XCTAssertEqual(net.route(from:tee,to:other),[tee,other])
        let lane = simd_normalize(other-tee)
        XCTAssertLessThan(abs(simd_dot(lane,simd_normalize(b-a))),0.5)
        let facing = Point(14588.29,-13569.38)
        XCTAssertEqual(net.route(from:facing,to:b),[facing,b])
    }

    func testFanCannotMoveAcrossAnObstructedStreet() throws {
        let file = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (src,_) = try Directory.cruiseAssets(url:file,seed:148_447_388)
        let tile = CruiseColumn(1085,row:-2890,directory:&src,procedural:true)
        let plan = CitySurvey(tile,Landscape(directory:src,cruise:tile))
        let local = try XCTUnwrap(plan.roads.firstIndex { $0.width<8 })
        let main = try XCTUnwrap(plan.roads.firstIndex { $0.width>10 })
        let tip = Point(-4,-8), fork = Point.zero, left = Point(70,140), right = Point(-20,140)
        let far = Point(40,280), gap = Point(0,-45)
        func street(_ a:Point,_ b:Point,_ id:Int) -> CitySurvey.Graph.Segment {
            .init(a:a,b:b,road:id,component:0,footpath:false)
        }
        let original = CitySurvey.Graph(segments:[
            street(tip,fork,main), street(fork,left,main), street(tip,right,local),
            street(fork,far,local), street(left,Point(170,140),main), street(left,Point(100,230),main),
            street(right,Point(-120,140),main), street(right,Point(-30,240),local),
            street(gap,Point(10,-137.5),local)
        ],occupied:[],components:[])
        var reserve = Clearing()
        let blocked = original.refiningBlocks(plan,clear:{ a,b in !(a.y==140 && b.y==140) },reserve:&reserve)
        XCTAssertEqual(blocked.segments.map(\.a),original.segments.map(\.a))
        XCTAssertEqual(blocked.segments.map(\.b),original.segments.map(\.b))
        let open = original.refiningBlocks(plan,clear:{ _,_ in true },reserve:&reserve)
        let nodes = ApproachIndex(plan,open).streets
        XCTAssertNil(nodes[tip])
        XCTAssertNil(nodes[fork])
        XCTAssertEqual(nodes[Point(20,140)]?.count,3)
        XCTAssertTrue(nodes[gap]?.contains { $0.point==right } == true)
    }
}
