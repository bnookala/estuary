import Foundation
import XCTest
import simd
@testable import EstuaryKit

final class BridgeAlignmentTests:XCTestCase {
    func testLandingCurveReservesRoomForASideStreetAndRejectsShortApproaches() throws {
        let landing = Point(140,0), side = Point(140,-80), deck = Point(158,18)
        let approach = StreetNetworkMap.BridgeCurve.approach
        let points = try XCTUnwrap(approach(.zero,landing,deck,side))
        XCTAssertEqual(points.first,.zero)
        XCTAssertEqual(points.last,landing)
        XCTAssertGreaterThan(simd_length(points[1]),80)
        let axes = zip(points,points.dropFirst()).map { simd_normalize($1-$0) }
        for (u,v) in zip(axes,axes.dropFirst()) {
            XCTAssertGreaterThan(simd_dot(u,v),0.98)
        }
        XCTAssertNil(approach(Point(75,0),landing,deck,side))
        XCTAssertNil(approach(.zero,landing,deck,Point(60,-30)))
        XCTAssertNil(approach(.zero,landing,Point(164,1),side))
    }

    func testReplacedLaneStopsServingLotsWithoutClosingTheRestOfTheStreet() {
        var frontages = TurningCourt.Frontages()
        let graph = CitySurvey.Graph(segments:[
            .init(a:.zero,b:Point(48,0),road:3,component:0,footpath:true),
            .init(a:Point(48,0),b:Point(120,0),road:3,component:0,footpath:false)
        ],occupied:[],components:[])
        frontages.refresh([3],graph:graph)
        let live = frontages.range(3,from:.zero,along:Point(1,0),lo:0,hi:120)
        XCTAssertEqual(live.0,48)
        XCTAssertEqual(live.1,120)
        XCTAssertEqual(frontages.range(3,from:.zero,along:Point(1,0),lo:0,hi:40).1,0)
    }

    func testApproachUsesOpenSideOfFieldAndPreservesWalkingPath() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (source,_) = try Directory.cruiseAssets(url:url,seed:148_447_388)
        let tile = try CruiseBake(1085,row:-2890,directory:source)
        let net = try XCTUnwrap(tile.directory.streetNetwork)
        let avenue = Point(-6907.12,-1062.81), tee = Point(-6900.73,-1216.75)
        let corner = Point(-6805.49,-1195.19), bridge = Point(-6771.65,-1367.16)
        // The former approach required turning onto the cross street,
        // then off it after ninety-eight metres. Keep the cross street.
        let path = try XCTUnwrap(net.route(from:avenue,to:bridge))
        XCTAssertEqual(path,[avenue,tee,bridge])
        XCTAssertTrue(net.edges.contains { ($0.a==corner && $0.b==tee) || ($0.a==tee && $0.b==corner) })
        XCTAssertFalse(net.edges.contains { ($0.a==corner && $0.b==bridge) || ($0.a==bridge && $0.b==corner) })
        let span = try XCTUnwrap(net.edges.first { $0.kind == .connector && ($0.a==bridge || $0.b==bridge) })
        let next = span.a==bridge ? span.b:span.a
        XCTAssertGreaterThan(simd_dot(simd_normalize(bridge-tee),simd_normalize(next-bridge)),0.965)
        let midpoint = (corner+bridge)/2
        XCTAssertTrue(tile.directory.publicSpaces.contains { simd_distance($0.center,midpoint)<80 })
        var walk = 0.0, marked = 0.0
        let axis = simd_normalize(corner-bridge), side = Point(-axis.y,axis.x)
        tile.bytes.withUnsafeBytes { (raw:UnsafeRawBufferPointer) in
            for g in tile.directory.draws where g.mesh=="surface" && !g.global {
                let f = raw.baseAddress!.advanced(by:g.offset).assumingMemoryBound(to:Float.self)
                let lead = simd_normalize(avenue-tee)
                for i in stride(from:0,to:g.count*16,by:16) where f[i+7]==43 {
                    let offset = Point(Double(f[i]),Double(f[i+2]))-tee
                    let distance = simd_dot(offset,lead)
                    if distance>0 && distance<simd_distance(avenue,tee) && simd_length(offset-lead*distance)<0.1 {
                        marked += Double(f[i+6])-1.3
                    }
                }
                for i in stride(from:0,to:g.count*16,by:16) where f[i+7]==6 && abs(f[i+4]-2.7)<0.01 {
                    let offset = Point(Double(f[i]),Double(f[i+2]))-midpoint
                    if abs(simd_dot(offset,side))<0.1 && abs(simd_dot(offset,axis))<88 {
                        walk += Double(f[i+6])-1.3
                    }
                }
            }
        }
        XCTAssertGreaterThan(walk,145)
        XCTAssertEqual(marked,simd_distance(avenue,tee),accuracy:0.1)
    }
}
