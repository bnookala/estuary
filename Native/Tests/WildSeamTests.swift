import Foundation
import XCTest
@testable import EstuaryKit

final class WildSeamTests: XCTestCase {
    func testIndependentWatershedsAgreeOnPasses() {
        var eastRoads = 0, southRoads = 0, rails = 0, gaps = 0
        let east = Point(CruiseColumn.width,0), south = Point(0,CruiseColumn.width)
        for i in 0..<192 {
            let seed = UInt32(truncatingIfNeeded: (i + 97) &* 717_845_627)
            let x = (i+110)*5+2, z = (-111-i)*5+2
            let origin = Point(Double(x),Double(z))*CruiseColumn.width
            func routes(_ p: Point) -> WatershedRoutes {
                let atlas = SettlementAtlas(seed:seed,around:p)
                return WatershedRoutes(seed:seed,tile:p,atlas:atlas)
            }
            let a = routes(origin), b = routes(origin+east), c = routes(origin+south)
            XCTAssertEqual(a.east,b.west.map { $0+east },"Seed \(seed)")
            XCTAssertEqual(a.eastRail,b.westRail.map { $0+east },"Seed \(seed)")
            XCTAssertEqual(a.south,c.north.map { $0+south },"Seed \(seed)")
            if a.east != nil { eastRoads += 1 }
            if a.south != nil { southRoads += 1 }
            if a.eastRail != nil { rails += 1 }
            if a.east == nil && a.south == nil { gaps += 1 }
        }
        // Ensure this test exercises roads of both orientations, rail, and wilderness.
        XCTAssertGreaterThan(min(eastRoads,southRoads,rails,gaps),0)
    }

    private func compare(_ a: CruiseBake,_ b: CruiseBake,south: Bool) throws {
        let left = a.column, right = b.column
        let p = south ? left.southPass:left.roadEast
        let q = south ? right.northPass:right.roadWest
        XCTAssertEqual(p.map { left.origin+$0 },q.map { right.origin+$0 })
        if !south {
            XCTAssertEqual(left.railEast.map { left.origin+$0 },right.railWest.map { right.origin+$0 })
            if let pass = left.railEast {
                let from = try XCTUnwrap(a.directory.regionalRail?.stops.last)
                let to = try XCTUnwrap(b.directory.regionalRail?.stops.first)
                XCTAssertEqual(from.role,.boundary)
                XCTAssertEqual(to.role,.boundary)
                XCTAssertEqual(from.p,pass)
                XCTAssertEqual(from.p+left.origin,to.p+right.origin)
                XCTAssertEqual(from.level,to.level)
                XCTAssertEqual(from.axis,to.axis)
            }
        }
        let n = a.directory.side
        XCTAssertEqual(n,b.directory.side)
        guard n == b.directory.side else { return }
        // Inspect the packed Metal data including normals and biome coverage.
        // Only the coordinate perpendicular to the boundary reverses sign.
        a.bytes.withUnsafeBytes { (u:UnsafeRawBufferPointer) in
            b.bytes.withUnsafeBytes { (v:UnsafeRawBufferPointer) in
                let lhs = u.baseAddress!.advanced(by:a.directory.vertices).assumingMemoryBound(to:Float.self)
                let rhs = v.baseAddress!.advanced(by:b.directory.vertices).assumingMemoryBound(to:Float.self)
                for k in 0..<n {
                    let i = (south ? (n-1)*n+k:k*n+n-1)*7
                    let j = (south ? k:k*n)*7
                    for component in 0..<7 {
                        let sign:Float = component==(south ? 2:0) ? -1:1
                        if lhs[i+component] != rhs[j+component]*sign {
                            XCTFail("Seam \(left.index) → \(right.index), vertex \(k), component \(component)")
                            return
                        }
                    }
                }
            }
        }
    }

    func testBakedCornerOfFourIndependentPlanningRegions() throws {
        // Regression seed with both road directions, a rail crossing and open land.
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Assets/Port.esk")
        let (base,_) = try Directory.cruiseAssets(url:url,seed:468_588_041)
        func bake(_ x: Int,_ z: Int) throws -> CruiseBake {
            let tile = try CruiseBake(x,row:z,directory:base)
            XCTAssertTrue(tile.column.procedural)
            XCTAssertTrue(tile.validation.isValid)
            return tile
        }
        // Load southeast first so the survey cannot depend on a west-to-east prefetch.
        let se = try bake(3003,-3002), nw = try bake(3002,-3003)
        let sw = try bake(3002,-3002), ne = try bake(3003,-3003)
        XCTAssertNotNil(nw.column.roadEast)
        XCTAssertNotNil(nw.column.southPass)
        XCTAssertNotNil(nw.column.railEast)
        try compare(nw,ne,south:false)
        try compare(sw,se,south:false)
        try compare(nw,sw,south:true)
        try compare(ne,se,south:true)
    }
}
