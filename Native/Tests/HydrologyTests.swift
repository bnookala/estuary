import Foundation
import XCTest
@testable import EstuaryKit

final class HydrologyTests: XCTestCase {
    func testChannelLookupAcrossBinCorners() throws {
        let seed: UInt32 = 93_180_043
        let hydro = Hydrology(seed:seed,around:.zero)
        let world = WorldGeography(seed:seed)
        var crossings = 0
        // Four separate channel lists meet at each half-pitch corner.
        // Follow rivers through all four quadrants on the same bed.
        for y in -32..<32 {
            for x in -32..<32 {
                let p = Point(Double(x),Double(y))*512+256
                let h = world.height(p)
                let sample = hydro.sample(p,ground:h)
                guard sample.kind == .river, let stage = sample.surface, stage-sample.bed>0.1 else { continue }
                crossings += 1
                for d in [Point(1,1),Point(-1,1),Point(-1,-1),Point(1,-1)] {
                    let near = hydro.sample(p+d*0.000001,ground:h)
                    XCTAssertEqual(near.bed,sample.bed,accuracy:0.001)
                    XCTAssertEqual(try XCTUnwrap(near.surface),stage,accuracy:0.001)
                }
            }
        }
        XCTAssertGreaterThan(crossings,10)
    }

    func testFloodFindsLowestSaddle() {
        var z = [Double](repeating:20,count:49)
        for j in 2...4 {
            for i in 2...4 { z[j*7+i] = 2 }
        }
        z[3] = 0
        z[10] = 9
        z[38] = 13
        z[45] = 0
        let head = Hydrology.fill(z,side:7)
        XCTAssertEqual(head[24],9,accuracy:0.0001)
        XCTAssertGreaterThan(head[24],head[17])
        XCTAssertGreaterThan(head[17],head[10])
        for i in z.indices { XCTAssertGreaterThanOrEqual(head[i],z[i]) }
    }

    func testCatchmentsAndWaterAtStreamingEdges() {
        let seed = UInt32(4) &* 0x66546713
        let origin = Point(63,-3)*32768
        let geo = WorldGeography(seed:seed)
        let a = Hydrology(seed:seed,around:origin)
        var routed = 0, rivers = 0, lakes = 0, peak = 0.0
        for j in -32...32 {
            for i in -32...32 {
                let p = origin+Point(Double(i),Double(j))*512
                let cell = a.drainage(at:p)
                if let receiver = cell.downstream {
                    XCTAssertLessThan(a.drainage(at:receiver).level,cell.level)
                    routed += 1
                }
                peak = max(peak,cell.area)
                let h = geo.height(p)
                let result = a.sample(p,ground:h)
                XCTAssertLessThanOrEqual(result.bed,h)
                if let stage = result.surface { XCTAssertGreaterThan(stage,result.bed) }
                if result.kind == .river { rivers += 1 }
                if result.kind == .lake { lakes += 1 }
            }
        }
        XCTAssertGreaterThan(routed,2000)
        XCTAssertGreaterThan(peak,10)
        XCTAssertGreaterThan(rivers,10)
        XCTAssertGreaterThan(lakes,10)
        for axis in [Point(1,0),Point(0,1)] {
            let b = Hydrology(seed:seed,around:origin+axis*32768)
            let tangent = Point(-axis.y,axis.x)
            for j in -256...256 {
                let p = origin+axis*16384+tangent*Double(j*64)
                let h = geo.height(p)
                XCTAssertEqual(a.sample(p,ground:h),b.sample(p,ground:h))
                XCTAssertEqual(a.drainage(at:p).downstream,b.drainage(at:p).downstream)
            }
        }
    }
}
