import Foundation
import simd
import XCTest
@testable import EstuaryKit

final class BoulevardCircleTests: XCTestCase {
    private let site = Directory.Stop(name:"Avenues",geo:"hills",family:"boulevard_cuts",
        x:0,y:100,z:0,grade:0.058,w:980,d:940,i:3,camera:[])

    private func spokes(_ n: Int) -> [RoadEdge] {
        (0..<n).map { i in
            let theta = 2 * Double.pi * Double(i)/Double(n)
            let p = Point(102*cos(theta),127*sin(theta))
            return i%2==0 ? RoadEdge(a:p,b:.zero,form:.avenue):RoadEdge(a:.zero,b:p,form:.distributor)
        }
    }

    func testEveryArmJoinsOneGradedRingAndRoutesAroundIsland() throws {
        for n in [4,6,8] {
            var roads = spokes(n)
            let entries = roads.map { $0.a+$0.b }
            let circle = try XCTUnwrap(BoulevardCircle.insert(at:.zero,streets:&roads,site:site))
            XCTAssertTrue(validGeometry(roads,site:site))
            XCTAssertFalse(roads.contains { $0.a == .zero || $0.b == .zero })
            XCTAssertEqual(Set(circle.ring.map(\.a)),Set(circle.ring.map(\.b)))
            XCTAssertEqual(circle.ring.count,Set(circle.ring.map(\.a)).count)
            for e in circle.ring {
                XCTAssertGreaterThan(simd_length((e.a+e.b)/2),circle.island+4.7)
            }
            let map = StreetNetworkMap(regional:roads)
            for p in entries.dropFirst() {
                let route = try XCTUnwrap(map.route(from:entries[0],to:p))
                XCTAssertGreaterThanOrEqual(route.count,4)
                for node in route { XCTAssertGreaterThan(simd_length(node),circle.island) }
            }
            let faces = StreetNetwork(roads,hubs:[]).faces()
            XCTAssertTrue(faces.contains { $0.area>0 && $0.sides.count==circle.ring.count })
        }
    }

    func testNoIslandOnUnservedShortOrOverGradeApproach() {
        var short = spokes(6)
        short[0] = .init(a:Point(29,0),b:.zero,form:.avenue)
        let steep = Directory.Stop(name:site.name,geo:site.geo,family:site.family,
            x:0,y:100,z:0,grade:0.081,w:980,d:940,i:3,camera:[])
        for (survey,town) in [(spokes(3),site),(short,site),(spokes(8),steep)] {
            var roads = survey
            XCTAssertNil(BoulevardCircle.insert(at:.zero,streets:&roads,site:town))
            XCTAssertEqual(roads.map(\.a),survey.map(\.a))
            XCTAssertEqual(roads.map(\.b),survey.map(\.b))
        }
    }
}
