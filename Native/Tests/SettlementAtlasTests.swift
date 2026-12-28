import XCTest
import simd

@testable import EstuaryKit

final class SettlementAtlasTests: XCTestCase {
    func testRegionAndTownSurveysSurviveReentry() {
        let base = Point(-111, 257) * MetroScale.span
        let a = SettlementAtlas(seed: 0xb107_416c, around: base + Point(-81_911, 81_911))
        let b = SettlementAtlas(seed: 0xb107_416c, around: base + Point(81_911, -81_911))
        XCTAssertEqual(a.center, b.center)
        XCTAssertEqual(a.airport, b.airport)
        XCTAssertEqual(a.reclamation, b.reclamation)
        XCTAssertEqual(a.angle, b.angle)
        XCTAssertEqual(a.hints, b.hints)
        XCTAssertEqual(a.urbanWeight, b.urbanWeight)
        for i in -2...2 {
            for j in -2...2 {
                let tile = base + Point(Double(i), Double(j)) * CruiseColumn.width
                let initial = a.towns(around: tile)
                for retry in 1...3 { _ = a.towns(around: tile, revision: retry) }
                XCTAssertEqual(initial, b.towns(around: tile + Point(16_380, -16_380)))
                XCTAssertEqual(initial, a.towns(around: tile))
                XCTAssertTrue(a.towns(around: tile, revision: 3).isEmpty)
            }
        }
    }

    func testSeededOriginIsNotAReservedCapital() {
        var weights = Set<Double>()
        var profiles = Set<Int>()
        var dry = 0
        var empty = 0
        var airports = 0
        var offCenter = 0
        var quality = 0.0
        for i in 0..<48 {
            let seed = UInt32(i) &* 0xd293_bd0d
            let atlas = SettlementAtlas(seed: seed, around: .zero)
            let world = WorldGeography(seed: seed)
            weights.insert(atlas.urbanWeight)
            if atlas.urbanWeight == 0 {
                XCTAssertFalse(atlas.hasAirport)
                XCTAssertTrue(atlas.hints.isEmpty)
                empty += 1
                continue
            }
            dry += 1
            profiles.insert(atlas.profile)
            XCTAssertGreaterThan(atlas.viableSites, 0)
            let site = world.sample(atlas.center)
            quality += site.suitability
            XCTAssertGreaterThanOrEqual(site.level, 5)
            XCTAssertLessThan(site.level, 355)
            XCTAssertLessThanOrEqual(simd_reduce_max(abs(atlas.center)), 47_000)
            if simd_length(atlas.center) > CruiseColumn.width { offCenter += 1 }
            for point in atlas.hints {
                XCTAssertLessThanOrEqual(simd_reduce_max(abs(point)), 67_000)
                XCTAssertGreaterThanOrEqual(world.height(point), 5)
                XCTAssertGreaterThan(simd_distance(point, atlas.airport), 4900)
            }
            if atlas.hasAirport {
                airports += 1
                let tile = (atlas.airport / CruiseColumn.width).rounded(.toNearestOrAwayFromZero)
                let local = atlas.airport - tile * CruiseColumn.width
                XCTAssertLessThan(simd_reduce_max(abs(local)), 12_500)
                if atlas.reclamation == nil {
                    XCTAssertGreaterThan(world.height(atlas.airport), 5)
                } else {
                    XCTAssertLessThan(world.height(atlas.airport), Alignment.sea)
                }
                XCTAssertGreaterThanOrEqual(simd_distance(atlas.airport, atlas.center), 8499)
            }
        }
        XCTAssertEqual(weights, [0, 0.12, 0.40, 1])
        XCTAssertGreaterThan(profiles.count, 3)
        XCTAssertGreaterThan(empty, 2)
        XCTAssertGreaterThan(offCenter, 4)
        XCTAssertGreaterThan(airports, 2)
        XCTAssertGreaterThan(quality / Double(max(1, dry)), 0.5)
    }

    func testVillageFootprintsHaveRealTerrainAndClearance() {
        var multiple = 0
        var vacant = 0
        var farFromAxis = 0
        var families = Set<Int>()
        for i in 0..<16 {
            let seed = UInt32(i) &* 0xe702_173b
            let origin = Point(Double(i - 7), Double(-i * 19)) * MetroScale.span
            let atlas = SettlementAtlas(seed: seed, around: origin)
            let world = WorldGeography(seed: seed)
            for x in -2...2 {
                for y in -2...2 {
                    let tile = origin + Point(Double(x), Double(y)) * CruiseColumn.width
                    let towns = atlas.towns(around: tile)
                    XCTAssertLessThanOrEqual(towns.count, 2)
                    if towns.isEmpty { vacant += 1 }
                    if towns.count == 2 {
                        multiple += 1
                        XCTAssertNotEqual(towns[0].template, towns[1].template)
                        XCTAssertGreaterThanOrEqual(towns[1].location.x - towns[0].location.x, 5400)
                        XCTAssertGreaterThanOrEqual(
                            simd_distance(towns[0].location, towns[1].location), 9600)
                    }
                    for town in towns {
                        let local = town.location - tile
                        if abs(local.y) > 6500 { farFromAxis += 1 }
                        XCTAssertLessThanOrEqual(simd_reduce_max(abs(local)), CruiseColumn.width / 2 - 5800)
                        XCTAssertGreaterThan(simd_distance(town.location, atlas.airport), 7700)
                        if atlas.urbanWeight > 0 {
                            XCTAssertGreaterThan(simd_distance(town.location, atlas.center), 6800)
                        }
                        XCTAssertGreaterThan(town.population, 0)
                        XCTAssertGreaterThanOrEqual(town.elevation, 5)
                        XCTAssertEqual(town.elevation, world.height(town.location), accuracy: 0.0001)
                        XCTAssertFalse(town.name.isEmpty)
                        XCTAssertFalse([0, 11].contains(town.template))
                        families.insert(town.template)
                    }
                }
            }
        }
        XCTAssertGreaterThan(multiple, 2)
        XCTAssertGreaterThan(vacant, 2)
        XCTAssertGreaterThan(farFromAxis, 2)
        XCTAssertGreaterThan(families.count, 4)
    }
}
