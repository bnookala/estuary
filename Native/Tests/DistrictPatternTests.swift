import Foundation
import simd
import XCTest
@testable import EstuaryKit

final class DistrictPatternTests: XCTestCase {
    func testCollectorAndLocalFrontagesDoNotCollapseOntoOneGrid() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Assets/Port.esk")
        let (source,_) = try Directory.cruiseAssets(url:url,seed:93_180_043)
        for x in 0...1 {
            var d = source
            let tile = CruiseColumn(x,row:0,directory:&d,procedural:true)
            let plan = CitySurvey(tile,Landscape(directory:d,cruise:tile))
            let graph = CitySurvey.Graph(plan,valid:{ _,_,_ in true },available:{ _ in true })
            var lengths = [Double](repeating:0,count:9)
            var maxDrift = 0.0
            for span in graph.segments where !span.footpath {
                let delta = span.b-span.a, axis = plan.roads[span.road].axis
                // Combine opposite and perpendicular streets into one
                // survey. Ten degree bands ignore tiny heading noise.
                let bearing = atan2(axis.y,axis.x)-tile.metro.angle
                let bucket = (Int((bearing*18/Double.pi).rounded())%9+9)%9
                lengths[bucket] += simd_length(delta)
                maxDrift = max(maxDrift,abs(delta.x*axis.y-delta.y*axis.x))
            }
            let total = lengths.reduce(0,+)
            XCTAssertGreaterThan(total,1_000_000)
            XCTAssertLessThan(try XCTUnwrap(lengths.max()),total*0.65)
            XCTAssertLessThan(maxDrift,1e-5)
        }
    }
}
