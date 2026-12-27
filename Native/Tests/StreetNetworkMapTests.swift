import Foundation
import XCTest
import simd
@testable import EstuaryKit

final class StreetNetworkMapTests: XCTestCase {
    func testRampSubdivisionsDoNotPenalizeShorterRoute() {
        let ramp = (0...12).map { Point(Double($0)*15,0) }
        let detour = Point(90,360)
        let roads = [RoadEdge(a:ramp[0],b:detour,form:.avenue),
                     RoadEdge(a:detour,b:ramp[12],form:.avenue)]
            + zip(ramp,ramp.dropFirst()).map { RoadEdge(a:$0.0,b:$0.1,form:.avenue) }
        let network = StreetNetworkMap(regional:roads)
        XCTAssertEqual(network.route(from:ramp[0],to:ramp[12]),ramp)
        XCTAssertEqual(network.route(from:ramp[12],to:ramp[0]),Array(ramp.reversed()))
        XCTAssertEqual(network.route(from:detour,to:detour),[detour])
    }

    func testSeamRouteAndOverpass() throws {
        let h = CruiseColumn.width/2
        let a = Point(h-130,4), b = Point(h+270,4), shift = Point(2*h,0)
        let (u,v) = try XCTUnwrap(StreetNetworkMap.clip(a,b))
        let (w,x) = try XCTUnwrap(StreetNetworkMap.clip(a-shift,b-shift))
        let overpass = RoadEdge(a:Point(h-100,20),b:Point(h-100,-20),form:.expressway)
        let west = StreetNetworkMap(regional:[RoadEdge(a:u,b:v,form:.avenue),overpass])
        let east = StreetNetworkMap(regional:[RoadEdge(a:w,b:x,form:.avenue)])
        XCTAssertNil(west.route(from:a,to:overpass.a))
        let path = StreetNetworkMap.route(from:a,to:b,tiles:[(.zero,west),(shift,east)])
        XCTAssertEqual(path,[a,Point(h,4),b])
    }

    func testAvenueMeetsMetroOnlyAtGrade() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Assets/Port.esk")
        var (d,_) = try Directory.cruiseAssets(url:url,seed:1_968_414_193)
        let tile = CruiseColumn(175,row:-335,directory:&d,procedural:true)
        let terrain = Landscape(directory:d,cruise:tile)
        let survey = CitySurvey(tile,terrain)
        let graph = CitySurvey.Graph(survey,valid:{ _,_,_ in true },available:{ _ in true })
        let street = try XCTUnwrap(graph.segments.first { s in
            let p = (s.a+s.b)/2
            return !s.footpath && simd_distance(s.a,s.b)>35 && max(abs(p.x),abs(p.y))<15_000 && !terrain.isWet(p)
        })
        let p = (street.a+street.b)/2, normal = simd_normalize(street.b-street.a)
        let side = Point(-normal.y,normal.x)*15
        func network(_ lift:Double) -> StreetNetworkMap {
            var kit = CivicBatch(), clear = Clearing()
            let h = terrain.ground(p)+lift
            let avenue = RoadEdge(a:p-side,b:p+side,form:.avenue,boulevard:true,levels:Point(h,h))
            return StreetNetworkMap(regional:[avenue],survey:survey,graph:graph,map:terrain,
                                   blocked:{ _ in true },reserve:&clear,kit:&kit)
        }
        let flat = network(0.26)
        XCTAssertTrue(flat.isValid)
        XCTAssertGreaterThan(flat.regionalJunctions,0)
        XCTAssertGreaterThan(flat.servedComponents,0)
        let path = try XCTUnwrap(flat.route(from:p-side,to:street.a))
        XCTAssertTrue(path.contains { simd_distance($0,p)<0.01 })
        let high = network(14)
        XCTAssertEqual(high.regionalJunctions,0)
        XCTAssertNil(high.route(from:p-side,to:street.a))
    }
}
