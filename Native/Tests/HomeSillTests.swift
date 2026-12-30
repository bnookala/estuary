import XCTest
import simd
@testable import EstuaryKit

final class HomeSillTests:XCTestCase {
    private func pieces(_ walk:HomeApproach, foundation:Double) throws -> [[Float]] {
        var batch = CivicBatch()
        XCTAssertTrue(walk.porch(foundation:foundation,to:&batch))
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (directory,bytes) = try Directory.cruiseAssets(url:url,seed:1)
        batch.write(to:&bytes,directory:&directory)
        return directory.draws.flatMap { draw in
            bytes.withUnsafeBytes { raw in
                (0..<draw.count).map { i in
                    let start = draw.offset+i*64
                    return Array(raw[start..<(start+64)].bindMemory(to:Float.self))
                }
            }
        }
    }

    func testFlatYardClosesDropToPorchWithOneSolidWalk() throws {
        let walk = HomeApproach(start:.zero,axis:Point(0,1),depth:6,y:10.155,rise:0,bank:0)
        let parts = try pieces(walk,foundation:10)
        XCTAssertEqual(parts.count,1)
        let slab = try XCTUnwrap(parts.first)
        XCTAssertEqual(slab[7],6)
        XCTAssertEqual(slab[0]-slab[6]/2,-6,accuracy:0.001)
        XCTAssertEqual(slab[1]+slab[5],10.155,accuracy:0.001)
        XCTAssertLessThan(slab[1],10)
    }

    func testRiserBacksOnlyTheExistingLandingOnACrossFall() throws {
        let walk = HomeApproach(start:.zero,axis:Point(1,0),depth:5,y:10.155,rise:0.1,bank:0.06)
        // One side of the tilted walk sits above the level porch, one below.
        let parts = try pieces(walk,foundation:10.215)
        XCTAssertEqual(parts.count,2)
        let slab = try XCTUnwrap(parts.first { $0[7]==6 })
        let sill = try XCTUnwrap(parts.first { $0[7]==0 })
        XCTAssertEqual(slab[1]+slab[5]+slab[14],10.255,accuracy:0.001)
        XCTAssertEqual(slab[15],0.06,accuracy:0.001)
        XCTAssertGreaterThan(sill[2]-sill[6]/2,slab[2]+slab[6]/2)
        XCTAssertLessThan(sill[2]+sill[6]/2,5.18)
        XCTAssertEqual(sill[4],slab[4])
        XCTAssertLessThan(sill[1],10.225)
        XCTAssertLessThan(sill[1]+sill[5],10.255)
        XCTAssertGreaterThan(sill[1]+sill[5],10.25)
    }

    func testLowPorchStepsDownFromBothEdgesOfTheApproach() throws {
        for drop in [0.18,0.24,0.38,0.56] {
            for rise in [-0.12,0.12] {
                let walk = HomeApproach(start:.zero,axis:Point(1,0),depth:6,
                                        y:10.04+drop-rise,rise:rise,bank:0.06)
                let parts = try pieces(walk,foundation:10)
                let slab = try XCTUnwrap(parts.first { $0[7]==6 })
                let treads = parts.filter { $0[7]==0 }.sorted { $0[2]<$1[2] }
                XCTAssertFalse(treads.isEmpty)
                var edge = slab[6], high = slab[1]+slab[5]+slab[14]+0.03
                for t in treads {
                    let level = t[1]+t[5]
                    XCTAssertEqual(t[2]-t[6]/2,edge,accuracy:0.001)
                    XCTAssertGreaterThan(high,level)
                    XCTAssertLessThanOrEqual(high-level,0.175)
                    if edge==slab[6] { XCTAssertGreaterThan(high-0.06,level) }
                    edge += t[6]
                    high = level
                }
                XCTAssertEqual(edge,6,accuracy:0.001)
                XCTAssertGreaterThan(high,10.04)
                XCTAssertLessThanOrEqual(high-10.04,0.175)
            }
        }
    }
}
