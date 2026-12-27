import Foundation
import XCTest
import simd
@testable import EstuaryKit

final class RailContinuityTests: XCTestCase {
    func testNorthfordVisibleTracksAndFreightEntrance() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (base,_) = try Directory.cruiseAssets(url:url,seed:604_467_687)
        let tile = try CruiseBake(-2214,row:2871,directory:base)
        let rail = try XCTUnwrap(tile.directory.regionalRail)
        let streets = try XCTUnwrap(tile.directory.streetNetwork)
        let stop = try XCTUnwrap(rail.stops.first { $0.name=="Northford" })
        let incoming = rail.links.filter { $0.from.p==stop.p || $0.to.p==stop.p }
        XCTAssertEqual(incoming.count,2)
        // Previously both approaches disappeared below rolling terrain,
        // although neither line had a surveyed tunnel.
        for link in incoming {
            let path = link.route.samples
            XCTAssertGreaterThan(try XCTUnwrap(path.map { $0.level-$0.ground }.min()),0.2)
            for (a,b) in zip(path,path.dropFirst()) {
                XCTAssertLessThanOrEqual(abs(b.level-a.level)/simd_distance(a.point,b.point),0.03)
            }
        }
        let gate = stop.at(18,94)
        let lane = try XCTUnwrap(rail.approaches.first {
            !$0.passenger && simd_distance($0.route.samples[0].point,gate)<1
        })
        let passenger = try XCTUnwrap(rail.approaches.first {
            $0.passenger && simd_distance($0.route.samples[0].point,stop.p)<100
        })
        for entry in [passenger,lane] {
            let samples = entry.route.samples
            for (a,b) in zip(samples,samples.dropFirst()) {
                XCTAssertLessThanOrEqual(abs(b.level-a.level)/simd_distance(a.point,b.point),0.07)
            }
        }
        // The original county-only driveway ran 798 m through occupied blocks.
        XCTAssertLessThan(lane.route.length,350)
        let end = try XCTUnwrap(lane.route.samples.last?.point)
        XCTAssertTrue(streets.edges.contains { e in
            e.kind == .metro && min(simd_distance(e.a,end),simd_distance(e.b,end))<0.02
        })
        let path = try XCTUnwrap(streets.route(from:gate,to:end))
        XCTAssertLessThan(simd_distance(try XCTUnwrap(path.first),gate),0.02)
        XCTAssertLessThan(simd_distance(try XCTUnwrap(path.last),end),0.02)
        for edge in streets.edges where edge.kind != .stationDrive {
            if let (t,_) = StreetNetworkMap.intersection(gate,end,edge.a,edge.b) {
                XCTAssertGreaterThan(t,0.998,"Unsplit crossing before the chosen junction")
            }
        }
    }
}
