import Foundation
import XCTest
@testable import EstuaryKit

final class DiagonalShoreTests: XCTestCase {
    func testLakeCornerBelowTownPadAndAdjacentShallowShore() {
        let seed: UInt32 = 1_139_161_721
        let origin = Point(79472,33734)*CruiseColumn.width
        let world = WorldGeography(seed:seed)
        let basin = Hydrology(seed:seed,around:origin)
        let point = origin+Point(-10112,-3456)
        func depth(_ q: Point) -> Double {
            let h = world.height(q)
            let water = basin.sample(q,ground:h)
            guard water.kind == .lake, let stage = water.surface else { return 0 }
            return stage-h
        }
        // This headland passes the original four approach checks.
        XCTAssertEqual(depth(point),0)
        for offset in [Point(900,0),Point(-900,0),Point(0,900),Point(0,-900)] {
            XCTAssertLessThanOrEqual(depth(point+offset),4)
        }
        let d = 900/sqrt(2.0)
        let corners = [Point(d,d),Point(d,-d),Point(-d,d),Point(-d,-d)]
        XCTAssertTrue(corners.contains { depth(point+$0)>7 })
        XCTAssertFalse(basin.canSettle(point,world:world))

        let shallow = origin+Point(-10112,-4992)
        XCTAssertTrue(corners.contains { depth(shallow+$0)>3 })
        XCTAssertTrue(basin.canSettle(shallow,world:world))
    }
}
