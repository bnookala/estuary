import XCTest
import simd
@testable import EstuaryKit

final class FlightCityTests: XCTestCase {
    private let seed: UInt32 = 93_180_043

    private func assets() throws -> Directory {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        return try Directory.cruiseAssets(url:url,seed:seed).0
    }

    // Seed 93180043 has a shared east/west regional pass at z = 3520.
    // Check the entire 128 m approach on each independently built side.
    // A 21 m road straddling two rows of 32 m texels contributes >= 83/255.
    private func checkPass(_ city: FlightCity, east: Bool) {
        let n = FlightCity.side
        guard city.pixels.count == n*n else { return XCTFail("Missing road atlas") }
        let row = n/2+3520*n/Int(CruiseColumn.width)
        for offset in 0..<4 {
            let x = east ? n-1-offset:offset
            for y in row-1...row {
                XCTAssertGreaterThanOrEqual(city.pixels[y*n+x].w,83)
            }
        }
    }

    func testAerialSurveyKeepsOnlyFilteredCoverageAndBoundedDryTowers() throws {
        let directory = try assets()
        let metro = MetroScale(seed:seed,around:.zero,procedural:true)
        let water = Hydrology(seed:seed,around:.zero)
        func build() -> FlightCity {
            FlightCity(seed:seed,origin:.zero,metro:metro,basins:water,directory:directory)
        }
        let city = build()
        checkPass(city,east:true)
        XCTAssertEqual(city.pixels.count,FlightCity.side*FlightCity.side)
        XCTAssertEqual(MemoryLayout<FlightCity.Tower>.stride,48)
        let mipBytes = (city.pixels.count*4-1)/3*MemoryLayout<SIMD4<UInt8>>.stride
        XCTAssertLessThanOrEqual(mipBytes+FlightCity.maxTowers*48,11*1024*1024/2)
        XCTAssertTrue(city.pixels.contains { $0.w>0 && $0.w<255 })
        XCTAssertTrue(city.pixels.allSatisfy { max($0.x,$0.y,$0.z)<=$0.w })
        XCTAssertLessThanOrEqual(city.towers.count,FlightCity.maxTowers)
        XCTAssertTrue(city.towers.contains { $0.size.y>100 })
        let terrain = WorldGeography(seed:seed)
        for tower in city.towers {
            let p = Point(Double(tower.origin.x),Double(tower.origin.z))
            XCTAssertLessThan(max(abs(p.x),abs(p.y)),CruiseColumn.width/2)
            XCTAssertNil(water.sample(p,ground:terrain.height(p)).surface)
            XCTAssertGreaterThan(tower.size.y,50)
            XCTAssertLessThanOrEqual(max(tower.size.x,tower.size.z),60)
        }
        var replay = build()
        XCTAssertTrue(city.pixels == replay.pixels)
        XCTAssertEqual(city.towers,replay.towers)
        var expected = city.pixels
        var count = 0
        replay.consumeMipmaps { level, size, bytes in
            XCTAssertEqual(level,count)
            XCTAssertEqual(size,FlightCity.side >> level)
            let data = bytes.assumingMemoryBound(to:SIMD4<UInt8>.self)
            XCTAssertTrue(UnsafeBufferPointer(start:data,count:size*size).elementsEqual(expected))
            if size > 1 {
                // Independent out-of-place box filter for all four channels.
                var next = [SIMD4<UInt8>]()
                for y in stride(from:0,to:size,by:2) {
                    for x in stride(from:0,to:size,by:2) {
                        let i = y*size+x
                        let top = SIMD4<Float>(expected[i])+SIMD4<Float>(expected[i+1])
                        let bottom = SIMD4<Float>(expected[i+size])+SIMD4<Float>(expected[i+size+1])
                        next.append(SIMD4<UInt8>((top+bottom)*0.25+0.5))
                    }
                }
                expected = next
            }
            count += 1
        }
        XCTAssertEqual(count,11)
        XCTAssertTrue(replay.pixels.isEmpty)
    }

    func testSparseLotPackingAndStreetPriority() {
        let east = Point(1,0)
        let center = Point(0,4) // Two texels in adjacent pages at the centre seam.
        var lots = FlightLots()
        lots.mark(Point(-20_000,0),axis:east,length:16,width:8,material:.road)
        XCTAssertTrue(lots.words.isEmpty)
        lots.mark(center,axis:east,length:16,width:8,material:.roof)
        XCTAssertEqual(lots.words.count,1024+2*1024)
        let left = Int(lots.words[16*32+15]), right = Int(lots.words[16*32+16])
        XCTAssertEqual(lots.words[left+7],2<<30)
        XCTAssertEqual(lots.words[right],2)
        lots.mark(Point(4,4),axis:east,length:8,width:8,material:.road)
        lots.mark(center,axis:east,length:16,width:8,material:.shade)
        XCTAssertEqual(lots.words[left+7],2<<30)
        XCTAssertEqual(lots.words[right],3)
        XCTAssertEqual(lots.words.count,3072)
    }

    func testOptionalLotsPreserveAtlasAndTowers() throws {
        let directory = try assets()
        let metro = MetroScale(seed:seed,around:.zero,procedural:true)
        let water = Hydrology(seed:seed,around:.zero)
        func build(_ detailed: Bool) -> FlightCity {
            FlightCity(seed:seed,origin:.zero,metro:metro,basins:water,directory:directory,
                       foregroundLots:detailed)
        }
        let base = build(false), near = build(true)
        XCTAssertNil(base.lots)
        XCTAssertTrue(near.pixels == base.pixels)
        XCTAssertEqual(near.towers,base.towers)
        let words = try XCTUnwrap(near.lots?.words)
        XCTAssertGreaterThan(words.count,1024)
        XCTAssertLessThanOrEqual(words.count,1024*1025)
        XCTAssertTrue(words == build(true).lots?.words)
    }

    func testRunwayFollowsAirportTransformInNorthwestOriginTexture() throws {
        var directory = try assets()
        let origin = Point(CruiseColumn.width,0)
        let water = Hydrology(seed:seed,around:origin)
        let metro = MetroScale(seed:seed,around:origin,procedural:true)
        let city = FlightCity(seed:seed,origin:origin,metro:metro,basins:water,directory:directory)
        checkPass(city,east:false)
        let tile = CruiseColumn(1,directory:&directory,procedural:true,basins:water)
        let airport = try XCTUnwrap(tile.airport)
        let runway = try XCTUnwrap(airport.runways.first)
        let p = airport.world(Point(runway.x,runway.z))
        let pixel = (p/CruiseColumn.width+0.5)*Double(FlightCity.side)
        let i = Int(pixel.y)*FlightCity.side+Int(pixel.x)
        guard city.pixels.indices.contains(i) else { return XCTFail("Missing runway") }
        let ink = city.pixels[i]
        XCTAssertGreaterThan(ink.w,235)
        XCTAssertLessThan(ink.x,90)
        for tower in city.towers {
            XCTAssertFalse(airport.contains(Point(Double(tower.origin.x),Double(tower.origin.z))))
        }
    }

    func testUnsettledTileRequiresNoTextureOrInstances() throws {
        let origin = Point(3,2)*CruiseColumn.width
        let city = FlightCity(seed:seed,origin:origin,
                              metro:MetroScale(seed:seed,around:origin,procedural:true),
                              basins:Hydrology(seed:seed,around:origin),directory:try assets(),foregroundLots:true)
        XCTAssertEqual(city.lots?.words,[])
        XCTAssertTrue(city.pixels.isEmpty)
        XCTAssertTrue(city.towers.isEmpty)
    }
}
