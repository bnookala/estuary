import Foundation
import XCTest
@testable import EstuaryKit

final class RouteContinuityTests: XCTestCase {
    func testProjectionCrossingIsNotAJunction() {
        let west = Point(-16_384,0), east = Point(16_384,0)
        let neighborhood = RoadEdge(a:Point(0,-90),b:Point(0,90),form:.street)
        let bypass = RoadEdge(a:west,b:east,form:.country)
        let entries = [west,east]
        XCTAssertFalse(RouteContinuity.connected(entries:entries,centers:[.zero],roads:[neighborhood,bypass]))
        let link = RoadEdge(a:west,b:neighborhood.a,form:.distributor)
        XCTAssertTrue(RouteContinuity.connected(entries:entries,centers:[.zero],roads:[neighborhood,bypass,link]))
        XCTAssertFalse(RouteContinuity.connected(entries:entries,centers:[.zero],roads:[neighborhood,link]))
        XCTAssertFalse(RouteContinuity.connected(entries:entries,centers:[.zero],roads:[bypass,link]))
    }

    func testAllTownsAndEntriesMustShareAComponent() {
        let a = Point(-5100,0), b = Point(5100,0)
        let west = Point(-16_384,0), east = Point(16_384,0)
        var roads = [RoadEdge(a:west,b:a,form:.country),RoadEdge(a:a,b:a+Point(7,80),form:.lane),
                     RoadEdge(a:b,b:east,form:.country),RoadEdge(a:b,b:b-Point(17,90),form:.farm)]
        XCTAssertFalse(RouteContinuity.connected(entries:[west,east],centers:[a,b],roads:roads))
        roads.append(.init(a:b,b:a,form:.divided))
        XCTAssertTrue(RouteContinuity.connected(entries:[west,east],centers:[a,b],roads:roads))
        XCTAssertFalse(RouteContinuity.connected(entries:[west,east,Point(320,0)],centers:[a,b],roads:roads))
        XCTAssertTrue(RouteContinuity.connected(entries:[],centers:[],roads:[]))
        XCTAssertFalse(RouteContinuity.connected(entries:[west],centers:[],roads:[]))
    }

    func testGeneratedTileRetainsConnectionBeyondTheSeam() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Assets/Port.esk")
        var (directory,_) = try Directory.cruiseAssets(url:url,seed:1_968_414_193)
        let tile = CruiseColumn(175,row:-335,directory:&directory,procedural:true)
        let terrain = Landscape(directory:directory,cruise:tile)
        let profiles = Dictionary(uniqueKeysWithValues:terrain.activeSites.map { site in
            let base = SettlementProfile.defaults(site,seed:tile.seed)
            return (site.name,SettlementProfile(population:tile.populations[site.name]!,density:base.density))
        })
        let builder = Settlements(map:terrain,profiles:profiles)
        var bytes = Data()
        _ = try builder.corridor(tile,to:&bytes,directory:&directory)
        XCTAssertTrue(RouteContinuity.servesTowns(tile,roads:builder.roads))
        let pass = try XCTUnwrap([tile.roadEast,tile.roadWest,tile.northPass,tile.southPass].compactMap { $0 }.first)
        let withoutTown = builder.roads.filter { $0.a == pass || $0.b == pass || $0.form.tier == .local }
        XCTAssertTrue(withoutTown.contains(where:{ $0.a == pass || $0.b == pass }))
        XCTAssertFalse(RouteContinuity.servesTowns(tile,roads:withoutTown))
    }
}
