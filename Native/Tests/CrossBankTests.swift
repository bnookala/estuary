import Foundation
import XCTest
import simd
@testable import EstuaryKit

final class CrossBankTests: XCTestCase {
    func testObliqueSpanUsesChannelWidthRatherThanDryRampLength() {
        let river = { (p:Point) in abs(p.y)<80 }
        XCTAssertTrue(StreetNetworkMap.crossesChannel(Point(0,-690),Point(0,690),wet:river))
        XCTAssertTrue(StreetNetworkMap.crossesChannel(Point(-140,-300),Point(140,300),wet:river))
        XCTAssertFalse(StreetNetworkMap.crossesChannel(Point(-465,-260),Point(465,260),wet:river))
    }

    func testLocalApproachFromDunmerePeninsula() throws {
        // Before the local landing survey the closest graph path went
        // through 212 vertices and stretched more than seven kilometres.
        let (tile,network,_) = try check(seed:1_320_226_459, x:-5978, row:-2448,
                  a:Point(-5454,-9194), b:Point(-5453,-8691), limit:3600)
        // Both neighborhoods on this bank face each other across dry
        // ground. Their shortest connection should not take two bridges.
        let map = Landscape(directory:tile.directory,cruise:tile.column)
        let route = try XCTUnwrap(network.route(from:Point(-6267,-9238),to:Point(-5453,-8691)))
        let length = zip(route,route.dropFirst()).reduce(0.0) { $0+simd_distance($1.0,$1.1) }
        XCTAssertLessThan(length,1200)
        XCTAssertTrue(route.allSatisfy { !map.isWet($0) })
    }

    func testNorthfordTidalApproach() throws {
        // A river cut near sea level needs the longer marine ramps.
        let (tile,network,path) = try check(seed:604_467_687, x:-2214, row:2871,
                  a:Point(4006,-1270), b:Point(4345,-199), limit:5300)
        // Find the landings from the emitted route, independently of
        // which collector pair the engineering survey selected.
        let map = Landscape(directory:tile.directory,cruise:tile.column)
        let plan = CitySurvey(tile.column,map)
        let vertices = Set(path)
        let streets = network.edges.filter { $0.kind == .metro }
        let endpoints = Set(streets.flatMap { [$0.a,$0.b] })
        let ramp = network.edges.filter { $0.kind == .connector &&
            vertices.contains($0.a) && vertices.contains($0.b) }
        let landings = Set(ramp.flatMap { [$0.a,$0.b] }).intersection(endpoints)
        XCTAssertEqual(landings.count,2)
        for p in landings {
            let exits = streets.filter { $0.a == p || $0.b == p }
            XCTAssertLessThanOrEqual(exits.count,3)
            let feeder = try XCTUnwrap(ramp.first { $0.a == p || $0.b == p })
            let axis = simd_normalize((feeder.a == p ? feeder.b:feeder.a)-p)
            for road in exits {
                let arm = simd_normalize((road.a == p ? road.b:road.a)-p)
                XCTAssertLessThan(simd_dot(arm,axis),0.84)
            }
            XCTAssertTrue(plan.blocks.contains { block in
                let v = block.outline
                return v.indices.contains { i in
                    let a = v[(i+v.count-1)%v.count].p, b = v[i].p
                    return plan.roads[v[i].incoming].width>=9.5 &&
                        (simd_distance(a,p)<0.02 || simd_distance(b,p)<0.02)
                }
            })
        }
    }

    private func check(seed:UInt32, x:Int, row:Int, a:Point, b:Point, limit:Double) throws -> (CruiseBake,StreetNetworkMap,[Point]) {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (base,_) = try Directory.cruiseAssets(url:url,seed:seed)
        let tile = try CruiseBake(x,row:row,directory:base)
        let network = try XCTUnwrap(tile.directory.streetNetwork)
        let path = try XCTUnwrap(network.route(from:a,to:b))
        let distance = zip(path,path.dropFirst()).reduce(0.0) { $0+simd_distance($1.0,$1.1) }
        XCTAssertLessThan(distance,limit)
        XCTAssertGreaterThan(distance,0)
        XCTAssertLessThan(simd_distance(try XCTUnwrap(path.first),a),15)
        XCTAssertLessThan(simd_distance(try XCTUnwrap(path.last),b),15)
        return (tile,network,path)
    }
}
