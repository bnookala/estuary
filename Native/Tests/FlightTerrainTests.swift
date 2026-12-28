import XCTest
@testable import EstuaryKit

final class FlightTerrainTests: XCTestCase {
    private let seed: UInt32 = 93_180_043

    // Match the shader's bit addressing, including the extra node at the
    // end of every row. Each following row starts one bit later in a byte.
    private func wet(_ grid: FlightTerrain, _ index: Int) -> Bool {
        grid.water[index >> 3] & (1 << (index & 7)) != 0
    }

    func testBaseHasSeaCoverageWithoutDrainageMask() {
        let world = WorldGeography(seed: seed)
        let origin = Point(CruiseColumn.width, 0)
        let grid = FlightTerrain(seed: seed, origin: origin, pitch: 512)
        XCTAssertEqual(MemoryLayout<FlightTerrain.Node>.stride, 12)
        XCTAssertEqual(grid.nodes.count, 65 * 65)
        XCTAssertTrue(grid.water.isEmpty)
        XCTAssertTrue(grid.nodes.contains { $0.land.w == 0 })
        XCTAssertTrue(grid.nodes.contains { $0.land.w == 255 })
        for (i, sample) in grid.nodes.enumerated() {
            let p = origin + Point(Double(i % 65 - 32), Double(i / 65 - 32)) * 512
            let h = world.height(p)
            XCTAssertEqual(sample.height, Float(max(Alignment.sea, h)))
            XCTAssertEqual(sample.land.w, h < Alignment.sea ? 255 : 0)
        }
    }

    func testRefinementPreservesSharedSurfaceAndWaterSamples() {
        let fine = FlightTerrain(seed: seed, origin: .zero, pitch: 128)
        let medium = FlightTerrain(seed: seed, origin: .zero, pitch: 256)
        XCTAssertEqual(fine.nodes.count, 257 * 257)
        XCTAssertEqual(medium.nodes.count, 129 * 129)
        XCTAssertEqual(fine.water.count, (513 * 513 + 7) / 8)
        XCTAssertEqual(medium.water.count, (257 * 257 + 7) / 8)
        let world = WorldGeography(seed: seed)
        let hydro = Hydrology(seed: seed, around: .zero)
        var inland = 0
        for i in fine.nodes.indices {
            let x = i % 257, y = i / 257
            let p = Point(Double(x - 128), Double(y - 128)) * 128
            let h = world.height(p)
            let sample = hydro.sample(p, ground: h)
            if sample.surface != nil && h > Alignment.sea { inland += 1 }
            XCTAssertEqual(fine.nodes[i].height, Float(sample.surface ?? sample.bed))
            XCTAssertEqual(wet(medium, i), sample.surface != nil)
            XCTAssertEqual(wet(medium, i), wet(fine, 2 * (y * 513 + x)))
            if (x | y) & 1 == 0 {
                XCTAssertEqual(fine.nodes[i], medium.nodes[y / 2 * 129 + x / 2])
            }
        }
        XCTAssertGreaterThan(inland, 0)
    }

    func testNeighboursAcrossPlanningRegionAgree() {
        // Both axes cross a MetroScale boundary here. Check a 128 m mesh
        // against 256 m neighbours, including independent drainage surveys.
        let origin = Point(2, -3) * CruiseColumn.width
        let local = FlightTerrain(seed: seed, origin: origin, pitch: 128)
        let east = FlightTerrain(seed: seed, origin: origin + Point(CruiseColumn.width, 0), pitch: 256)
        let south = FlightTerrain(seed: seed, origin: origin + Point(0, CruiseColumn.width), pitch: 256)
        for i in 0...128 {
            XCTAssertEqual(local.nodes[2 * i * 257 + 256], east.nodes[i * 129])
            XCTAssertEqual(local.nodes[256 * 257 + 2 * i], south.nodes[i])
        }
        for i in 0...256 {
            XCTAssertEqual(wet(local, 2 * i * 513 + 512), wet(east, i * 257))
            XCTAssertEqual(wet(local, 512 * 513 + 2 * i), wet(south, i))
        }
    }
}
