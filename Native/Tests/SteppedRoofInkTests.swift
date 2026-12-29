import Foundation
import XCTest
@testable import EstuaryKit

final class SteppedRoofInkTests:XCTestCase {
    func testAtlasMatchesSteppedRoofColoursAcrossWidthsAndSurfaceRoles() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (directory,bytes) = try Directory.cruiseAssets(url:url,seed:1847)
        let colours = [0x5e5c58,0x6b6964,0x797674,0x868380,0x93908c,0xa09e98,
                       0x6e4234,0x945c40,0x4a6c5c,0x4b5c6c,0x61584c,0x878174]
        var parts = [Float]()
        for i in 0..<8192 {
            let j = i%(colours.count*3), role = j%3
            let x = Float(j%6*80), z = Float(j/6*80)
            let payload = -Float(colours[j/3] | role)
            let part:[Float] = [x,0,z,0,Float(32+role*7),16,32,19,
                               0.5,0.5,0.5,0,-1048576,payload,0,0]
            parts.append(contentsOf:part)
        }
        directory.draws.append(.init(x:512,z:512,mesh:"block",level:0,offset:bytes.store(parts),
                                     count:8192,global:false,skyline:false))
        FarCity.bake(from:0,bytes:&bytes,directory:&directory)
        let atlas = try XCTUnwrap(directory.farCity)
        for j in 0..<(colours.count*3) {
            let x = FarCity.side/2+Int(Float(j%6*80)*FarCity.cellsPerMetre)-atlas.x
            let z = FarCity.side/2+Int(Float(j/6*80)*FarCity.cellsPerMetre)-atlas.z
            XCTAssertEqual(bytes[atlas.offset+z*atlas.width+x] & 15,UInt8(4+j/3))
        }
    }
}
