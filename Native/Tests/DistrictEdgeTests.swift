import Foundation
import simd
import XCTest
@testable import EstuaryKit

final class DistrictEdgeTests: XCTestCase {
    func testDensityGradientAndMatchingTileMargins() {
        var left = DistrictEdge(), right = DistrictEdge()
        let seam = Point(CruiseColumn.width/2,0)
        for x in -12...3 {
            for y in -5...5 {
                let p = Point(Double(x)*128+64,Double(y)*128+64)
                left.include(p+seam,area:128*128)
                right.include(p-seam,area:128*128)
            }
        }
        XCTAssertEqual(left.exposure(seam),0,accuracy:1e-8)
        for i in -4...4 {
            let offset = Point(12*Double(i),31)
            XCTAssertEqual(left.exposure(seam+offset),right.exposure(offset-seam),accuracy:1e-8)
        }
        let inside = right.exposure(Point(256,0)-seam)
        let outer = right.exposure(Point(512,0)-seam)
        XCTAssertLessThan(inside,outer)
        XCTAssertGreaterThan(outer,0.5)
        XCTAssertEqual(right.exposure(Point(768,0)-seam),1,accuracy:1e-8)
    }

    func testPartialFrontagesUseOnlySurvivingStreets() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Assets/Port.esk")
        var (d,_) = try Directory.cruiseAssets(url:url,seed:148_447_388)
        let tile = CruiseColumn(1086,row:-2890,directory:&d,procedural:true)
        let terrain = Landscape(directory:d,cruise:tile)
        let plan = CitySurvey(tile,terrain)
        let graph = CitySurvey.Graph(plan,valid:{ _,_,_ in true },available:{ !terrain.isWet($0) })
        let fringe = DistrictEdge(plan,graph)
        let occupied = Set(graph.occupied)
        let curbs = Dictionary(grouping:graph.segments.filter { !$0.footpath },by:{ $0.road })
        XCTAssertFalse(fringe.frontages.isEmpty)
        for (index,f) in fringe.frontages {
            XCTAssertFalse(occupied.contains(index))
            let outline = plan.blocks[index].outline
            let a = outline[(f.side+outline.count-1)%outline.count].p
            let b = outline[f.side]
            let axis = simd_normalize(b.p-a)
            let low = a+axis*f.lo, high = a+axis*f.hi
            let spans = try XCTUnwrap(curbs[b.incoming])
            XCTAssertTrue(spans.contains { s in
                func onCurb(_ p:Point) -> Bool {
                    simd_distance(s.a,p)+simd_distance(s.b,p) < simd_distance(s.a,s.b)+0.001
                }
                return onCurb(low) && onCurb(high)
            })
        }
    }
}
