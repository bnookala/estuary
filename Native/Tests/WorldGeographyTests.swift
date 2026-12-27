import Foundation
import XCTest
@testable import EstuaryKit

final class WorldGeographyTests: XCTestCase {
    func testSharedEdgesAndRevisitsUseTheSameWorldSample() {
        let seed: UInt32 = 0x7eb5_1962
        let terrain = WorldGeography(seed: seed)
        let relief = RegionalRelief(seed: seed)
        let width = CruiseColumn.width
        for key in [0, -913, 30_000_000, -30_000_000] {
            let origin = Point(Double(key), Double(key - 2)) * width
            for axis in [Point(0, 1), Point(1, 0)] {
                let tangent = Point(-axis.y, axis.x)
                for i in -256...256 {
                    let shift = tangent * Double(i * 64)
                    let p = origin + axis * (width / 2) + shift
                    let q = origin + axis * width - axis * (width / 2) + shift
                    let a = terrain.sample(p, detail: relief.detail(p.x, p.y))
                    XCTAssertEqual(a, WorldGeography(seed: seed).sample(q))
                    XCTAssertEqual(a.level, terrain.height(p))
                    XCTAssertTrue(a.level.isFinite)
                }
            }
        }
        XCTAssertNotEqual(terrain.sample(.zero), WorldGeography(seed: seed &+ 1).sample(.zero))
    }

    func testTributariesDescendIntoTrunksAndFadeAtDivides() {
        for seed: UInt32 in [0, 4345, 219_366_927, .max] {
            let terrain = WorldGeography(seed: seed)
            // Follow the centrelines in basin coordinates, before the
            // terrain warp. Test both sides and both flow directions.
            let offset = RegionalRelief(seed: seed).noise(0, 311)
            let outlet = -92_000 * offset
            let pitch = 13_800 + 4_200 * offset
            XCTAssertLessThan(terrain.basinProfile(across: 0, along: outlet).floor, Alignment.sea)
            for side in [-1.0, 1.0] {
                for direction in [-1.0, 1.0] {
                    let confluence = (2 - (side < 0 ? 0.41 : 0.86)) * pitch
                    var floor = -Double.infinity
                    for i in 0...100 {
                        let upstream = confluence * Double(i) / 100
                        let trunk = terrain.basinProfile(across: 0, along: outlet + direction * upstream)
                        XCTAssertGreaterThan(trunk.floor, floor)
                        XCTAssertEqual(trunk.river, 1, accuracy: 1e-9)
                        floor = trunk.floor
                    }
                    for i in 1...100 {
                        let bank = Double(i) * 100
                        let along = outlet + direction * (confluence + 0.72 * bank)
                        let branch = terrain.basinProfile(across: side * bank, along: along)
                        XCTAssertGreaterThan(branch.floor, floor)
                        XCTAssertEqual(branch.river, 1, accuracy: 1e-9)
                        floor = branch.floor
                    }
                    let divide = terrain.basinProfile(across: side * 23_500, along: outlet)
                    XCTAssertEqual(divide.river, 0)
                    XCTAssertEqual(divide.valley, 0)
                }
            }
        }
    }

    func testMultipleWorldsHaveBuildableLandAndDistinctEnvironments() {
        var sea = 0, plains = 0, peaks = 0, snow = 0, arid = 0, wetlands = 0, rivers = 0
        var count = 0
        for seed: UInt32 in [0, 1, 1_612_475, .max] {
            let terrain = WorldGeography(seed: seed)
            for x in -32...32 {
                for y in -32...32 {
                    let p = Point(Double(x * 14_017), Double(y * 15_793))
                    let s = terrain.sample(p)
                    count += 1
                    let masks = [s.moisture, s.arid, s.snow, s.wetland, s.river, s.coast,
                                 s.fertility, s.minerals, s.waterAccess, s.suitability]
                    XCTAssertTrue(masks.allSatisfy { (0...1).contains($0) })
                    if s.level <= Alignment.sea {
                        XCTAssertEqual(s.suitability, 0)
                        sea += 1
                    } else {
                        if s.level < 150 && s.suitability > 0.4 { plains += 1 }
                        if s.level > 900 { peaks += 1 }
                        if s.snow > 0.5 { snow += 1 }
                        if s.arid > 0.5 { arid += 1 }
                        if s.wetland > 0.4 { wetlands += 1 }
                        if s.river > 0.5 { rivers += 1 }
                    }
                }
            }
        }
        XCTAssertGreaterThan(sea, count / 10)
        XCTAssertGreaterThan(plains, count / 10)
        for n in [peaks, snow, arid, wetlands, rivers] { XCTAssertGreaterThan(n, count / 500) }
    }
}
