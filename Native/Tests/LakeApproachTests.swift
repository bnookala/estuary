import Foundation
import simd
import XCTest
@testable import EstuaryKit

final class LakeApproachTests: XCTestCase {
    func testDeckLengthCountsTheSpanEndingAtAWetSample() {
        let samples = [0.0,14,36,58,80].map { (metres:Double) -> RouteSample in
            RouteSample(point:Point(metres,0),distance:metres,ground:0,
                        level:24,water:metres == 36,creek:metres == 80)
        }
        let route = Route(samples:samples,cost:0)
        XCTAssertEqual(route.waterLength(),44)
        XCTAssertEqual(route.waterLength(to:30),16)
        XCTAssertEqual(route.waterLength(from:63),17)
        XCTAssertEqual(route.waterLength(from:36,to:58),0)
        XCTAssertEqual(route.waterLength(from:22,to:65),21)
    }

    func testTownGateCanMoveInlandWithoutMovingEitherRegionalPass() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let seed:UInt32 = 3_266_867_263
        var (directory,_) = try Directory.cruiseAssets(url:url,seed:seed)
        let x = -96660, z = 39252
        let origin = Point(Double(x),Double(z))*CruiseColumn.width
        let pools = Hydrology(seed:seed,around:origin)
        let tile = CruiseColumn(x,row:z,directory:&directory,procedural:true,basins:pools)
        let terrain = Landscape(directory:directory,cruise:tile)
        let site = try XCTUnwrap(terrain.activeSites.first)
        let profiles = Dictionary(uniqueKeysWithValues:terrain.activeSites.map { s in
            let base = SettlementProfile.defaults(s,seed:tile.seed)
            let profile = SettlementProfile(population:tile.populations[s.name] ?? base.population,density:base.density)
            return (s.name,profile)
        })
        let builder = Settlements(map:terrain,profiles:profiles)
        var bytes = Data()
        _ = try builder.corridor(tile,to:&bytes,directory:&directory)
        XCTAssertNotNil(tile.northPass)
        XCTAssertNotNil(tile.southPass)
        XCTAssertTrue(RouteContinuity.servesTowns(tile,roads:builder.roads))
        // The former road left the north gate, curved across more than
        // 500 m of lake and then turned inland. Check the full approach
        // area while allowing real stream crossings farther downstream.
        var inspected = 0
        for e in builder.roads {
            guard let heights = e.levels else { continue }
            let length = simd_distance(e.a,e.b)
            XCTAssertLessThanOrEqual(abs(heights.y-heights.x),0.07*length+1e-6)
            let midpoint = (e.a+e.b)/2
            if simd_distance(midpoint,site.center)<1900 {
                XCTAssertFalse(terrain.isWet(midpoint))
                inspected += 1
            }
        }
        XCTAssertGreaterThan(inspected,20)
    }
}
