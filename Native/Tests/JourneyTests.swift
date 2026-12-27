import Foundation
import XCTest
import simd
@testable import EstuaryKit

final class JourneyTests: XCTestCase {
    private typealias Tile = (origin: Point, network: StreetNetworkMap)

    func testTwoTownCentresAndMetroShareAThroughRoute() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Assets/Port.esk")
        let (base,_) = try Directory.cruiseAssets(url:url,seed:93_180_043)

        // Keep only the transport surveys. The two independent terrain and
        // building buffers need never be resident at the same time.
        func survey(_ x:Int,_ name:String) throws -> (Tile,Point,Point) {
            let tile = try CruiseBake(x,row:0,directory:base)
            let network = try XCTUnwrap(tile.directory.streetNetwork)
            let origin = tile.column.origin
            let towns = tile.column.towns.map { tile.directory.stops[$0] }
            let town = try XCTUnwrap(towns.first { $0.name==name })
            XCTAssertTrue(network.isValid)
            return ((origin,network),origin+town.center,tile.column.metro.center)
        }

        let (west,kingsfield,metro) = try survey(0,"Kingsfield")
        let (east,dunmere,_) = try survey(1,"Dunmere")
        let tiles = [west,east]
        for start in [kingsfield,metro] {
            let path = try XCTUnwrap(StreetNetworkMap.route(from:start,to:dunmere,tiles:tiles))
            XCTAssertLessThan(simd_distance(start,try XCTUnwrap(path.first)),200)
            XCTAssertLessThan(simd_distance(dunmere,try XCTUnwrap(path.last)),200)

            // Independently witness every hop on its owning tile. A line
            // drawn between two near misses must never count as a junction.
            var index = [Point:Int]()
            for (i,p) in path.enumerated() { index[p] = i }
            var owners = Array(repeating:Set<Int>(),count:path.count-1)
            var kinds = Set<StreetNetworkMap.Kind>()
            for (owner,tile) in tiles.enumerated() {
                for e in tile.network.edges {
                    guard let a = index[e.a+tile.origin], let b = index[e.b+tile.origin],
                          abs(a-b)==1 else { continue }
                    owners[min(a,b)].insert(owner)
                    kinds.insert(e.kind)
                }
            }
            XCTAssertTrue(owners.allSatisfy { !$0.isEmpty })
            let seam = CruiseColumn.width/2
            XCTAssertTrue(path.indices.dropFirst().dropLast().contains { i in
                path[i].x==seam && owners[i-1].contains(0) && owners[i].contains(1)
            })
            XCTAssertTrue(kinds.contains(.regional))
            if start==metro { XCTAssertTrue(kinds.contains(.metro)) }
        }
    }
}
