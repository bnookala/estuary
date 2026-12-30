import Foundation
import simd
import XCTest
@testable import EstuaryKit

final class PierHeadTests: XCTestCase {
    func testDeckBoundsAndPassage() {
        for seed:UInt32 in 0..<8 {
            let site = PierHead.pavilion(seed:seed)
            XCTAssertEqual(site.parts,PierHead.pavilion(seed:seed).parts)
            for part in site.parts {
                let outer = simd_abs(part.position)+part.extent
                XCTAssertLessThanOrEqual(outer.x,16)
                XCTAssertLessThanOrEqual(outer.y,7.5)
                XCTAssertLessThanOrEqual(part.y+part.height,6.7)
                // A clear 4.8 m path from the approach to
                // the rail at the far end. Posts stand outside it.
                if part.y<3 && part.position.y > -7 {
                    XCTAssertGreaterThanOrEqual(abs(part.position.x)-part.extent.x,2.4)
                }
            }
        }
    }

    func testCopingBenchesAndLampsClearTheGangway() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (assets,payload) = try Directory.cruiseAssets(url:url,seed:17)
        let center = Point(50,-125)
        for length in [28.0,41.9,42,48,64,99] {
            for axis in [Point(1,0),Point(-0.6,0.8)] {
                var directory = assets, bytes = payload, batch = CivicBatch()
                let prior = directory.draws.count
                PierHead.promenade(length:length,pier:true,center:center,axis:axis,deck:0,to:&batch)
                batch.write(to:&bytes,directory:&directory)
                var pieces = 0
                for draw in directory.draws.dropFirst(prior) {
                    bytes.withUnsafeBytes { raw in
                        for i in 0..<draw.count {
                            let p = raw.baseAddress!.advanced(by:draw.offset+i*64).assumingMemoryBound(to:Float.self)
                            let at = Point(Double(p[0]),Double(p[2]))
                            let station = abs(simd_dot(at-center,axis))
                            let half = Double(p[4])/2
                            XCTAssertGreaterThanOrEqual(station-half,PierHead.entry/2-0.001)
                            XCTAssertLessThanOrEqual(station+half,length/2+0.101)
                            pieces += 1
                        }
                    }
                }
                XCTAssertEqual(pieces,2+2*Int(length/21))
            }
        }
    }

    func testRejectHighWaterUnderAnyPartOfThePromenade() {
        let a = Point(3,1), b = Point(3,81), n = Point(1,0)
        XCTAssertTrue(PierHead.dry(a,b,inland:n,deck:1.55,water:{ $0.x>3 ? nil:0 }))
        XCTAssertFalse(PierHead.dry(a,b,inland:n,deck:1.55,water:{
            $0.x<0 && abs($0.y-26)<2 ? 1.45:0
        }))
    }
}
