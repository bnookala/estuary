import XCTest
import simd
@testable import EstuaryKit

final class AirportReclamationTests: XCTestCase {
    private let seed: UInt32 = 1847
    private let key = RegionIndex(5, 30)

    private func assets() throws -> Directory {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        return try Directory.cruiseAssets(url:url,seed:seed).0
    }

    func testSeededIslandServesARealCoastalCity() throws {
        let source = try assets()
        let tile = try CruiseBake(key.x, row:key.y, directory:source)
        XCTAssertTrue(tile.validation.isValid)
        let field = try XCTUnwrap(tile.column.airport)
        let project = try XCTUnwrap(field.reclamation)
        let world = WorldGeography(seed: seed)
        XCTAssertGreaterThan(project.bridgeLength, 1600)
        XCTAssertEqual(field.elevation, AirportReclamation.level)
        XCTAssertEqual(field.family, .terraces)
        XCTAssertLessThan(world.height(tile.column.origin + field.center), Alignment.sea)
        XCTAssertGreaterThan(world.height(tile.column.origin + field.mainland), 0)
        XCTAssertFalse(tile.column.towns.isEmpty)
        let map = Landscape(directory:tile.directory, cruise:tile.column)
        for x in stride(from:-2700.0, through:2700, by:100) {
            for z in stride(from:-2100.0, through:2100, by:100) {
                let p = field.world(Point(x,z))
                XCTAssertEqual(map.ground(p), field.elevation, accuracy:0.001)
                XCTAssertFalse(map.isWet(p))
            }
        }
        // Check the entire strait, beyond the toe of the retaining wall.
        for x in stride(from:-2700.0, through:2700, by:135) {
            for side in [-1.0, 1] {
                let p = field.world(Point(x, side*2340))
                XCTAssertEqual(map.waterLevel(p), Alignment.sea)
                XCTAssertEqual(map.waterLevel(field.world(Point(side*2940, x*0.75))), Alignment.sea)
            }
        }
        let shore = field.halfSize.y + project.bridgeLength
        for point in [Point(0,shore),Point(-42,shore+45),Point(42,shore+45),Point(0,shore+90)] {
            let p = field.world(point)
            XCTAssertEqual(map.ground(p), field.elevation, accuracy:0.001)
            XCTAssertFalse(map.isWet(p))
        }
        XCTAssertEqual(map.waterLevel((field.access+field.mainland)/2), Alignment.sea)
        // The exact wall mesh replaces coarse triangles that would otherwise
        // form an irregular sandbar outside the perimeter road.
        let d = tile.directory
        tile.bytes.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let vertices = raw.baseAddress!.advanced(by:d.vertices).assumingMemoryBound(to:Float.self)
            let indices = raw.baseAddress!.advanced(by:d.indices).assumingMemoryBound(to:UInt32.self)
            for i in 0..<d.indexCount {
                let v = Int(indices[i]) * 7
                if field.contains(Point(Double(vertices[v]),Double(vertices[v+2])),margin:85) {
                    return XCTFail("Coarse terrain overlaps the engineered island")
                }
            }
        }
    }

    func testFlightPitchesAgreeOnReclaimedGroundAndWater() throws {
        var d = try assets()
        let column = CruiseColumn(key.x, row:key.y, directory:&d, procedural:true)
        let field = try XCTUnwrap(column.airport)
        let origin = column.origin
        for pitch in [128,256,512] {
            let grid = FlightTerrain(seed:seed, origin:origin, pitch:pitch)
            XCTAssertEqual(Double(grid.island.x), field.center.x, accuracy:0.002)
            XCTAssertEqual(Double(grid.island.y), field.center.y, accuracy:0.002)
            let side = Int(CruiseColumn.width)/pitch+1
            var dry = 0, wet = 0
            for (i,node) in grid.nodes.enumerated() {
                let x = i % side, z = i / side
                let p = Point(Double(x-side/2), Double(z-side/2))*Double(pitch)
                let j = 2*z*(2*side-1)+2*x
                let water = grid.water.isEmpty ? node.land.w > 0 : grid.water[j>>3] & (1<<(j&7)) != 0
                if field.contains(p) {
                    dry += 1
                    XCTAssertFalse(water)
                    XCTAssertEqual(node.height, Float(field.elevation))
                    XCTAssertEqual(node.city, .zero)
                } else if field.contains(p,margin:345), !field.contains(p,margin:130) {
                    wet += 1
                    XCTAssertTrue(water)
                    XCTAssertEqual(node.height, Float(Alignment.sea))
                }
            }
            XCTAssertGreaterThan(dry, 50)
            XCTAssertGreaterThan(wet, 5)
        }
    }
}
