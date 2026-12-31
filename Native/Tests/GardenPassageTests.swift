import XCTest
import simd
@testable import EstuaryKit

final class GardenPassageTests: XCTestCase {
    // The second wall is recessed. A quarter of the passage fits on the
    // first title and three quarters on the second. Both face one curb.
    private func row(_ left:Double,_ right:Double) -> EntranceRow {
        var row = EntranceRow()
        func add(_ x:Double,_ lo:Double,_ hi:Double,_ depth:Double,_ width:Double) {
            let mid = (lo+hi)/2
            let lawn = EntrancePlot(center:Point(mid,depth/2),width:hi-lo,depth:depth,
                start:15+mid*0.01,rise:depth*0.02,bank:(hi-lo)*0.01,tint:0x728552,bed:false)
            let walk = EntryWalk(center:Point(x,depth/2),start:15.1+x*0.01,rise:depth*0.02,
                width:width,depth:depth,color:0xb1a797,level:2,yaw:0,planting:[lawn])
            row.entries.append((Point(x,depth),16,walk))
        }
        add(0,-8,9,8,left)
        add(20,9,28,8.5,right)
        row.finish(axis:Point(1,0))
        return row
    }

    func testBothTitlesAgreeOnTheFinishAndWidthAtStaggeredDoors() throws {
        for (a,b,width,grass) in [(1.5,1.5,1.2,true),(2.0,1.5,1.45,false),
                                  (1.5,2.0,1.45,false),(2.0,2.0,1.65,false)] {
            let paths = row(a,b).entries.flatMap { $0.walk.planting }.filter(\.stone)
            XCTAssertEqual(paths.count,2)
            let left = try XCTUnwrap(paths.first), right = try XCTUnwrap(paths.last)
            XCTAssertEqual(left.stepping,grass)
            XCTAssertEqual(right.stepping,grass)
            XCTAssertEqual(left.tint,right.tint)
            XCTAssertEqual(left.width,width*0.25,accuracy:1e-8)
            XCTAssertEqual(right.width,width*0.75,accuracy:1e-8)
            XCTAssertEqual(left.center.x+left.width/2,9,accuracy:1e-8)
            XCTAssertEqual(right.center.x-right.width/2,9,accuracy:1e-8)
            XCTAssertEqual(left.start+left.bank/2,right.start-right.bank/2,accuracy:1e-8)
            for path in paths {
                XCTAssertEqual(path.center.y-path.depth/2,0,accuracy:1e-8)
                XCTAssertEqual(path.bank/path.width,0.01,accuracy:1e-8)
                XCTAssertEqual(path.rise/path.depth,0.02,accuracy:1e-8)
            }
        }
    }
}
