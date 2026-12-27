import Foundation
import XCTest
import simd
@testable import EstuaryKit

final class DrainageSeamTests: XCTestCase {
    func testExtendedTributaryStaysJoinedOnEmittedTriangles() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (directory,_) = try Directory.cruiseAssets(url:url,seed:1_710_910_066)
        let tile = CruiseColumn(105,row:-5,directory:&directory,procedural:true)
        let map = Landscape(directory:directory,cruise:tile)
        var bytes = Data()
        map.write(to:&bytes,directory:&directory)
        let mesh = try XCTUnwrap(directory.inlandWater)
        XCTAssertTrue(mesh.valid(in:bytes))

        // A connected mathematical centreline can break on the 64 m lattice.
        // Follow only wet edges of triangles submitted to Metal. Two wet
        // samples across the unused diagonal do not imply connectivity.
        let spring = Point(3435398,-148649)-tile.origin
        let below = Point(3435930,-150531)-tile.origin
        var neighbours = [Point:[Point]]()
        bytes.withUnsafeBytes { (raw:UnsafeRawBufferPointer) in
            let f = raw.baseAddress!.advanced(by:mesh.vertices).assumingMemoryBound(to:Float.self)
            for i in stride(from:0,to:mesh.count*7,by:21) {
                var wet = [Point]()
                for j in [i,i+7,i+14] where f[j+3]>0 {
                    let p = Point(Double(f[j]),Double(f[j+2]))
                    if simd_distance(p,(spring+below)/2)<1300 { wet.append(p) }
                }
                for p in wet {
                    for q in wet where p != q { neighbours[p,default:[]].append(q) }
                }
            }
        }
        var queue = neighbours.keys.filter { simd_distance($0,spring)<64 }
        XCTAssertFalse(queue.isEmpty)
        var visited = Set(queue)
        while let p = queue.popLast() {
            for q in neighbours[p] ?? [] where visited.insert(q).inserted { queue.append(q) }
        }
        XCTAssertTrue(visited.contains { simd_distance($0,below)<64 })
    }
}
