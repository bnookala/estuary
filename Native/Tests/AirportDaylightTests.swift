import XCTest
import simd
@testable import EstuaryKit

final class AirportDaylightTests: XCTestCase {
    func testAllCurvedCheckInHallsHaveFramedRoofLightsInsideTheEnvelope() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (directory,bytes) = try Directory.cruiseAssets(url:url,seed:1847)
        for core in TerminalCore.all {
            for hall in core.halls {
                let mesh = try XCTUnwrap(directory.meshes[hall.key])
                var glass = 0, bars = 0
                let scale = SIMD3<Float>(900,Float(hall.height),1000)
                bytes.withUnsafeBytes { raw in
                    let data = raw.baseAddress!.advanced(by:mesh.offset).assumingMemoryBound(to:Float.self)
                    func point(_ i:Int) -> SIMD3<Float> {
                        SIMD3(data[i],data[i+1],data[i+2])*scale
                    }
                    for i in stride(from:0,to:mesh.count*7,by:21) {
                        let a = point(i), b = point(i+7), c = point(i+14)
                        guard min(a.y,b.y,c.y)>=0, max(a.y,b.y,c.y)<=scale.y,
                              simd_length(simd_cross(b-a,c-a))>0.0001 else {
                            XCTFail("Invalid hall triangle in \(hall.key)")
                            return
                        }
                        guard min(a.y,b.y,c.y)>scale.y*0.69, data[i+4]>0 else { continue }
                        if data[i+6]==13 { glass += 1 }
                        if data[i+6]==2 && min(simd_distance(a,b),simd_distance(b,c),simd_distance(a,c))<0.5 {
                            bars += 1
                        }
                    }
                }
                // At least one pane and two half-frames per station of
                // the glazed portion. The other slope can be dark glass.
                XCTAssertGreaterThanOrEqual(glass,12*hall.bays,hall.key)
                XCTAssertGreaterThanOrEqual(bars,24*hall.bays,hall.key)
            }
        }
    }
}
