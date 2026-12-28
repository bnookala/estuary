import Foundation
import simd
import XCTest
@testable import EstuaryKit

final class UrbanGrovesTests: XCTestCase {
    func testFootprintsAcrossBitsetRowsAndTileEdges() {
        var mask = PlantingMask()
        mask.reserve(Point(-15,-9),Point(1025,10))
        for x in [-10,0,511,512,960,1025] {
            XCTAssertTrue(mask.contains(Point(Double(x),0)))
        }
        XCTAssertFalse(mask.contains(Point(1025,16)))
        XCTAssertFalse(mask.contains(Point(1040,0)))
        XCTAssertFalse(mask.contains(Point(-24,-8)))
        mask.reserve(Point(-16400,45),Point(-16380,50))
        XCTAssertTrue(mask.contains(Point(-16383,46)))
        XCTAssertFalse(mask.contains(Point(16383,46)))
        XCTAssertTrue(mask.contains(Point(16384,0)))
    }

    func testSmallGrovesUseTheFixedBuiltEdge() {
        var mask = PlantingMask()
        XCTAssertFalse(mask.besideDevelopment(Point(16380,0)))
        XCTAssertFalse(mask.besideDevelopment(.zero))
        mask.reserve(Point(25,-8),Point(50,8))
        XCTAssertTrue(mask.besideDevelopment(.zero))
        XCTAssertFalse(mask.besideDevelopment(Point(30,0)))
        XCTAssertFalse(mask.besideDevelopment(Point(-48,0)))
    }

    func testRotatedRoadAndFieldAreKeptClear() {
        var bytes = Data()
        let road:[Float] = [100,0,50,.pi/2,8,1,90,43,0,0,0,0,0,0,0,0]
        let field:[Float] = [330,0,100,0,-111,0,14,39,0,0,0,0,-5,-110,110,120]
        let batch = Directory.Batch(x:0,z:0,mesh:"surface",level:0,offset:bytes.store(road+field),count:2,global:false)
        var mask = PlantingMask()
        mask.protect([batch],bytes)
        XCTAssertTrue(mask.contains(Point(144,50)))
        XCTAssertFalse(mask.contains(Point(100,80)))
        XCTAssertTrue(mask.contains(Point(236,187)))
    }

    func testUnbuiltSlopeCarriesTreesAtCruiseDistance() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (d,_) = try Directory.cruiseAssets(url:url,seed:148_447_388)
        let tile = try CruiseBake(1085,row:-2890,directory:d)
        let atlas = try XCTUnwrap(tile.directory.farCity)
        var count = 0, covered = 0
        tile.bytes.withUnsafeBytes { b in
            let pixels = b.baseAddress!.advanced(by:atlas.offset).assumingMemoryBound(to:UInt8.self)
            for g in tile.directory.draws[atlas.firstDraw..<atlas.endDraw] where g.mesh=="crown" {
                let data = b.baseAddress!.advanced(by:g.offset).assumingMemoryBound(to:Float.self)
                for j in 0..<g.count {
                    let v = data.advanced(by:j*16)
                    if !(15000...16320).contains(v[0]) || !(4390...5230).contains(v[2]) { continue }
                    count += 1
                    let x = Int(v[0]*FarCity.cellsPerMetre+1536)-atlas.x
                    let y = Int(v[2]*FarCity.cellsPerMetre+1536)-atlas.z
                    if x>=0, y>=0, x<atlas.width, y<atlas.height {
                        let pixel = pixels[y*atlas.width+x]
                        if pixel>=16 && (2...3).contains(pixel & 15) { covered += 1 }
                    }
                }
            }
        }
        XCTAssertGreaterThan(count,150)
        XCTAssertGreaterThan(covered,count/2)
    }
}
