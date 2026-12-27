import Foundation
import XCTest
@testable import EstuaryKit

final class CoastalStreetTests: XCTestCase {
    func testValleyBetweenProbesAndRampClearance() {
        // The endpoints and midpoint are dry. Only the terrain diagonal at
        // x+z=64 catches this submerged notch in the height field.
        let a = Point(10,26), b = Point(54,26)
        func valley(_ p:Point) -> Double { abs(p.x+p.y-64)-5 }
        func low(_ from:Point, _ to:Point, _ start:Double, _ end:Double) -> Bool {
            WorldValidation.lowRoad(from,to,start:start,end:end,step:64,ground:valley)
        }
        XCTAssertTrue(low(a,b,22,24))
        XCTAssertTrue(low(b,a,24,22))
        XCTAssertFalse(low(a,b,23,25))
        XCTAssertFalse(low(b,a,25,23))
        XCTAssertFalse(low(a,b,24,24))
    }

    func testNearSeaHillTownsStayDryWithoutRerolling() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Assets/Port.esk")
        let cases: [(UInt32,Int,Int)] = [(911549083,553,-553),(4029975910,6165,-445)]
        for (seed,x,z) in cases {
            let (base,_) = try Directory.cruiseAssets(url:url,seed:seed)
            let tile = try CruiseBake(x,row:z,directory:base)
            XCTAssertEqual(tile.column.revision,0,"Seed \(seed)")
            XCTAssertTrue(tile.column.towns.contains(6))
            XCTAssertTrue(tile.validation.isValid)
            XCTAssertLessThanOrEqual(tile.validation.maxRoadGrade,Alignment.road.grade)
            let town = tile.directory.stops[6]
            for i in -10...10 {
                for j in -10...10 {
                    let p = town.center+Point((town.w+150)*Double(i)/10,(town.d+150)*Double(j)/10)
                    XCTAssertGreaterThanOrEqual(town.streetDatum(p),1.5-1e-8)
                }
            }
        }
    }
}
