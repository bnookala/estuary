import simd
import XCTest
@testable import EstuaryKit

final class TerrainStreetTests: XCTestCase {
    private func site(_ geo: String,_ family: String) -> Directory.Stop {
        Directory.Stop(name:"Hill",geo:geo,family:family,x:0,y:150,z:0,grade:0,w:920,d:700,i:2,camera:[])
    }

    func testTwoAxisGradeAndStationTrack() throws {
        func ridge(_ p: Point) -> Double {
            150 + p.x*0.23 - p.y*0.16 + 0.001*p.x*p.x
        }
        var town = site("valley","boulevard_cuts")
        town.relief = try XCTUnwrap(StreetRelief(site:town,sample:ridge))
        XCTAssertGreaterThan(town.streetSlope(.zero).x,0)
        XCTAssertLessThan(town.streetSlope(.zero).y,0)
        XCTAssertNotEqual(town.streetSlope(Point(-800,0)),town.streetSlope(Point(800,0)))
        for x in stride(from:-2000.0,through:2000,by:70) {
            let p = Point(x,120*sin(x/126)), q = p+Point(55,40)
            XCTAssertLessThanOrEqual(abs(town.elevation(p)-town.elevation(q)),Alignment.road.grade*simd_distance(p,q))
            XCTAssertLessThan(simd_length(town.streetSlope(p)),Alignment.road.grade)
        }
        var snow = site("snow","station_chain")
        snow.relief = try XCTUnwrap(StreetRelief(site:snow,sample:ridge))
        XCTAssertEqual(snow.elevation(Point(1420,0)),snow.y)
        XCTAssertEqual(snow.elevation(Point(-1420,0)),snow.y)
        XCTAssertNil(StreetRelief(site:site("wetland","lane_grid"),sample:ridge))
    }

    func testHillsideChoosesLowerEarthworkAndKeepsBothGates() {
        let town = site("hills","high_streets")
        var plan = DistrictPlan(town,.init(population:7000,density:.suburban),1500,430,0,0)
        let original = plan
        plan.fitValley { p in
            town.y + 0.32*abs(p.y-original.valley(p.x)-100)
        }
        XCTAssertGreaterThan(plan.valley(0),original.valley(0)+45)
        XCTAssertEqual(plan.valley(1500),0)
        XCTAssertEqual(plan.valley(-1500),0)
    }

    func testConsolidationKeepsAccessAndHigherTiers() {
        let town = site("basin","basin_corridors")
        var grid = [RoadEdge]()
        for j in -6...6 {
            for i in -6...6 {
                let p = Point(Double(i),Double(j))*90
                if i<6 { grid.append(.init(a:p,b:p+Point(90,0),form:j==0 ? .distributor:.street)) }
                if j<6 { grid.append(.init(a:p,b:p+Point(0,90),form:.street)) }
            }
        }
        let joined = consolidateBlocks(grid,site:town,seed:1847,formal:false)
        XCTAssertLessThan(joined.count,grid.count-10)
        XCTAssertEqual(joined.filter { $0.form == .distributor }.count,12)
        var neighbors = [Point:[Point]]()
        for e in joined {
            neighbors[e.a,default:[]].append(e.b)
            neighbors[e.b,default:[]].append(e.a)
        }
        XCTAssertTrue(neighbors.values.allSatisfy { $0.count>=2 })
        var seen = Set<Point>(), stack = [Point.zero]
        while let p = stack.popLast() {
            if seen.insert(p).inserted { stack += neighbors[p] ?? [] }
        }
        XCTAssertEqual(seen.count,13*13)
    }
}
