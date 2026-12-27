import Foundation
import XCTest
@testable import EstuaryKit

final class BranchServiceTests: XCTestCase {
    func testTerminatingServiceTransfersOneCarAtATime() throws {
        // A single town in a tile with only an eastern rail connection.
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Assets/Port.esk")
        let (assets,_) = try Directory.cruiseAssets(url:url,seed:2_457_849_372)
        let west = try CruiseBake(-6146,row:-13700,directory:assets)
        let east = try CruiseBake(-6145,row:-13700,directory:assets)
        XCTAssertNil(west.column.railWest)
        XCTAssertNotNil(west.column.railEast)
        XCTAssertTrue(try XCTUnwrap(west.directory.regionalRail).stops.contains { $0.passenger })
        XCTAssertLessThanOrEqual(west.validation.maxRailGrade,0.03)
        let l = west.directory.tracks.filter { $0.departure != nil }
        let r = east.directory.tracks.filter { $0.departure != nil }
        XCTAssertEqual(l.count,2*(7+11)) // passenger and freight, in each direction
        XCTAssertEqual(l.count,r.count)
        func point(_ tile:CruiseBake,_ t:Directory.Track,_ index:Int) -> SIMD4<Float> {
            tile.bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset:t.offset+index*16,as:SIMD4<Float>.self) }
        }
        for (i,pair) in zip(l,r).enumerated() {
            let (a,b) = pair, forward = i%2==0
            let before = forward ? a:b, after = forward ? b:a
            let time = try XCTUnwrap(before.departure)+Float(before.count-1)
            XCTAssertEqual(before.period,after.period)
            XCTAssertEqual(time,after.departure)
            XCTAssertNotNil(before.playback(time-0.25))
            XCTAssertNil(after.playback(time-0.25))
            XCTAssertNil(before.playback(time))
            XCTAssertNotNil(after.playback(time))
            let u = point(west,a,forward ? a.count-1:0)
            let v = point(east,b,forward ? 0:b.count-1)
            XCTAssertEqual(u.x,v.x+Float(CruiseColumn.width),accuracy:0.01)
            for axis in 1...3 { XCTAssertEqual(u[axis],v[axis],accuracy:0.01) }
        }
    }
}
