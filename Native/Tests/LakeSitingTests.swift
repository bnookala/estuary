import Foundation
import XCTest
@testable import EstuaryKit

final class LakeSitingTests: XCTestCase {
    func testOccupiedBasinRetainsDryTownAndBorderLinks() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let seed:UInt32 = 964_145_020
        let (source,_) = try Directory.cruiseAssets(url:url,seed:seed)
        var original = source
        let proposal = CruiseColumn(50816,row:-55279,directory:&original,procedural:true)
        let world = WorldGeography(seed:seed)
        let pools = Hydrology(seed:seed,around:proposal.origin)
        let proposed = try XCTUnwrap(proposal.towns.first)
        let p = proposal.origin+original.stops[proposed].center
        XCTAssertEqual(pools.sample(p,ground:world.height(p)).kind,.lake)
        XCTAssertNotNil(proposal.airport)

        let tile = try CruiseBake(proposal.key,row:proposal.row,directory:source)
        XCTAssertTrue(tile.validation.isValid)
        XCTAssertNotNil(tile.column.roadWest)
        XCTAssertEqual(tile.column.roadWest,proposal.roadWest)
        XCTAssertEqual(tile.column.roadEast,proposal.roadEast)
        XCTAssertNil(tile.column.airport)
        XCTAssertFalse(tile.column.towns.isEmpty)
        XCTAssertEqual(tile.column.townCenters,tile.column.towns.map { tile.directory.stops[$0].center })
        XCTAssertNotEqual(tile.column.townCenters,proposal.townCenters)
        for id in tile.column.towns {
            let q = tile.column.origin+tile.directory.stops[id].center
            XCTAssertTrue(pools.canSettle(q,world:world))
            XCTAssertNil(pools.sample(q,ground:world.height(q)).surface)
        }
    }
}
