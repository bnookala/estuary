import Foundation
import simd
import XCTest
@testable import EstuaryKit

final class StreetFoldTests: XCTestCase {
    func testCollectorOvershootRejoinsOppositeLocalAndKeepsEveryAccess() throws {
        typealias Graph = CitySurvey.Graph
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (base,_) = try Directory.cruiseAssets(url:url,seed:148_447_388)
        let tile = CruiseColumn(1085,row:-2890,directory:&base,procedural:true)
        let plan = CitySurvey(tile,Landscape(directory:base,cruise:tile))
        let local = try XCTUnwrap(plan.roads.firstIndex { $0.width<8 })
        let collector = try XCTUnwrap(plan.roads.firstIndex { $0.width>=10 })
        for i in 0..<8 {
            let angle = Double(i)*Double.pi/4
            let u = Point(cos(angle),sin(angle)), v = Point(-u.y,u.x)*(i%2==0 ? 1.0:-1.0)
            let tee = Point(128,316)
            let bend = tee-v*20, corner = bend-u*23
            let ends = [tee+v*98,tee+u*42-v*15,corner+v*165-u*66]
            func link(_ p:Point,_ q:Point,_ id:Int,walk:Bool = false) -> Graph.Segment {
                .init(a:p,b:q,road:id,component:0,footpath:walk)
            }
            let legs = [link(ends[0],tee,collector),link(tee,ends[1],local),
                        link(tee,bend,collector),link(corner,bend,collector),link(corner,ends[2],local)]
            func layout(_ extra:[Graph.Segment] = [],clear:(Point,Point)->Bool = { _,_ in true }) -> Graph {
                let graph = Graph(segments:legs+extra,occupied:[],components:[])
                var reserve = Clearing()
                return graph.refiningBlocks(plan,clear:clear,reserve:&reserve)
            }
            let blocked = layout(clear:{ _,_ in false })
            XCTAssertEqual(blocked.segments.map(\.a),legs.map(\.a))
            XCTAssertEqual(blocked.segments.map(\.b),legs.map(\.b))
            for walk in [true,false] {
                let branch = layout([link(bend,bend-v*85,local,walk:walk)])
                XCTAssertNotNil(ApproachIndex(plan,branch).streets[ApproachIndex.node(bend)])
            }
            let changed = layout()
            let nodes = ApproachIndex(plan,changed).streets
            XCTAssertNil(nodes[ApproachIndex.node(bend)])
            XCTAssertNil(nodes[ApproachIndex.node(corner)])
            XCTAssertEqual(nodes[tee]?.count,3)
            var road = StreetNetworkMap(regional:[])
            for e in changed.segments { road.append(e.a,e.b,.metro) }
            for p in ends {
                let route = try XCTUnwrap(road.route(from:tee,to:p))
                XCTAssertLessThan(simd_distance(try XCTUnwrap(route.last),p),0.02)
            }
            let path = try XCTUnwrap(road.route(from:ends[2],to:ends[1]))
            let directions = zip(path,path.dropFirst()).map { simd_normalize($1-$0) }
            for (a,b) in zip(directions,directions.dropFirst()) {
                XCTAssertGreaterThan(simd_dot(a,b),0.91)
            }
        }
    }
}
