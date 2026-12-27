import Foundation
import XCTest
import simd
@testable import EstuaryKit

final class FarCityTests: XCTestCase {
    func testFilteredRoadCoverageAndOpenGround() {
        // A lane thinner than a texel must survive at either side of a
        // pixel boundary. The total area should be insensitive to phase.
        for angle: Float in [0,0.63,1.16] {
            for phase: Float in [0,0.25,0.5] {
                var data = [UInt8](repeating:0,count:32*32)
                data.withUnsafeMutableBufferPointer { p in
                    FarCity.paint(p,32,32,SIMD2(16+phase,16),SIMD2(0.26,7.5),angle,1)
                }
                let coverage = data.reduce(0) { $0+Int($1>>4) }
                XCTAssertEqual(Double(coverage)/15,0.52*15,accuracy:0.9)
                XCTAssertEqual(data[0],0)
                XCTAssertTrue(data.allSatisfy { $0==0 || $0 & 15==1 })
            }
        }
        // Crossing the tile edge clips the footprint without writing into
        // the other side of the row. A second pass must be idempotent.
        var data = [UInt8](repeating:0,count:16*16)
        func edge() {
            data.withUnsafeMutableBufferPointer {
                FarCity.paint($0,16,16,SIMD2(-0.5,7.5),SIMD2(2,1),0,13)
            }
        }
        edge()
        XCTAssertEqual(data.filter{$0==253}.count,4)
        XCTAssertEqual(data[7*16+15],0)
        let baseline = data
        edge()
        XCTAssertEqual(data,baseline)
    }

    func testTowerSurvivesAndRuntimeStorageIsBounded() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Assets/Port.esk")
        let raw = try Data(contentsOf:url)
        let end = 8 + raw.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset:4,as:UInt32.self)) }
        var d = try JSONDecoder().decode(Directory.self,from:raw[8..<end])
        d.draws.removeAll()
        var bytes = Data()
        let tower: [Float] = [0,0,0,0,32,129,30,2,0.5,0.6,0.7,0,0,0,0,0]
        let lot: [Float] = [220,0,328,0,19,9,16,41,0.68,0.3,0.1,0,0,0,0,0]
        d.draws.append(.init(x:512,z:512,mesh:"block",level:0,offset:bytes.store(tower),
                             count:1,global:false,skyline:true))
        FarCity.bake(from:0,bytes:&bytes,directory:&d)
        XCTAssertNil(d.farCity)
        let values = Array(repeating:lot,count:8192).flatMap{$0}
        let houses = bytes.store(values)
        d.draws.append(.init(x:512,z:512,mesh:"residence",level:0,offset:houses,
                             count:8192,global:false,skyline:false))
        let count = bytes.count
        FarCity.bake(from:0,bytes:&bytes,directory:&d)
        let atlas = try XCTUnwrap(d.farCity)
        XCTAssertEqual(atlas.offset,count)
        XCTAssertEqual(bytes.count%256,0)
        XCTAssertLessThan(bytes.count-count,256*256)
        let a = 1536-atlas.x, b = 1536-atlas.z
        XCTAssertEqual(bytes[atlas.offset+a+b*atlas.width],0)
        XCTAssertGreaterThan(bytes[atlas.offset+a+20+(b+30)*atlas.width],0)
        let towerData = bytes.withUnsafeBytes { $0.load(fromByteOffset:11*4,as:Float.self) }
        let houseData = bytes.withUnsafeBytes { $0.load(fromByteOffset:houses+11*4,as:Float.self) }
        XCTAssertEqual(towerData,0)
        XCTAssertEqual(houseData,8)
    }
}
