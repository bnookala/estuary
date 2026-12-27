import Foundation
import XCTest
@testable import EstuaryKit

final class InlandWaterTests: XCTestCase {
    private func survey(_ x:Int) throws -> (Landscape,Directory) {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (d,_) = try Directory.cruiseAssets(url:url,seed:UInt32(4) &* 0x66546713)
        let column = CruiseColumn(x,row:-3,directory:&d,procedural:true)
        return (Landscape(directory:d,cruise:column),d)
    }

    func testRiverBankAndWaterLineAcrossIndependentTiles() throws {
        let (a,_) = try survey(63)
        let (b,_) = try survey(64)
        let half = CruiseColumn.width/2
        var wet = 0, dry = 0
        // Include shoreline intersections between the 64 m mesh vertices.
        for z in stride(from:-half,through:half,by:8) {
            let p = Point(half,z), q = Point(-half,z)
            XCTAssertEqual(a.ground(p),b.ground(q))
            XCTAssertEqual(a.waterLevel(p),b.waterLevel(q))
            XCTAssertEqual(a.isWet(p),b.isWet(q))
            if let h = a.waterLevel(p) {
                if h>Alignment.sea {
                    wet += 1
                    XCTAssertFalse(a.oceanShore(p))
                }
            } else { dry += 1 }
        }
        XCTAssertGreaterThan(wet,0)
        XCTAssertGreaterThan(dry,0)
    }

    func testMetalWaterTrianglesMatchSurveyAtInteriorPoints() throws {
        let (map,source) = try survey(63)
        var d = source
        var data = Data()
        map.write(to:&data,directory:&d)
        let mesh = try XCTUnwrap(d.inlandWater)
        XCTAssertTrue(mesh.valid(in:data))
        var wet = 0, dry = 0
        data.withUnsafeBytes { (raw:UnsafeRawBufferPointer) in
            let f = raw.baseAddress!.advanced(by:mesh.vertices).assumingMemoryBound(to:Float.self)
            for i in stride(from:0,to:mesh.count*7,by:21) {
                // Unequal dyadic weights exercise both diagonals without
                // a rounding-dependent choice of shore or mesh triangle.
                func sample(_ k:Int) -> Double {
                    0.5*Double(f[i+k])+0.375*Double(f[i+k+7])+0.125*Double(f[i+k+14])
                }
                let p = Point(sample(0),sample(2)), stage = max(Alignment.sea,sample(1))
                let bed = map.ground(p)
                if stage>bed {
                    wet += 1
                    XCTAssertEqual(map.waterLevel(p) ?? -.infinity,stage,accuracy:0.00001)
                } else {
                    dry += 1
                    XCTAssertNil(map.waterLevel(p))
                }
            }
        }
        XCTAssertGreaterThan(wet,0)
        XCTAssertGreaterThan(dry,0)
    }
}
