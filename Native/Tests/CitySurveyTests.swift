import XCTest
import simd
@testable import EstuaryKit

final class CitySurveyTests: XCTestCase {
    private func survey(_ east:Int) throws -> CitySurvey {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Assets/Port.esk")
        let data = try Data(contentsOf:url)
        let end = 8 + data.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset:4,as:UInt32.self)) }
        var d = try JSONDecoder().decode(Directory.self,from:data[8..<end])
        d.seed = 1847
        let tile = CruiseColumn(east,directory:&d)
        let map = Landscape(directory:d,cruise:tile)
        return CitySurvey(tile,map)
    }

    func testInheritedWidthsAndCombinations() {
        var joined = 0
        for i in 0..<100 {
            let seed = UInt32(i)
            let old = CitySurvey.frontage(249,pitch:17,pressure:0,seed:seed)
            let newer = CitySurvey.frontage(249,pitch:17,pressure:0.78,seed:seed)
            var n = 0
            for parcel in newer {
                XCTAssertEqual(parcel.lo,old[n].lo)
                XCTAssertEqual(parcel.id,old[n].id)
                n += parcel.parents
                XCTAssertEqual(parcel.hi,old[n-1].hi)
                if parcel.parents>1 { joined += 1 }
            }
            XCTAssertEqual(n,old.count)
            XCTAssertEqual(newer.last?.hi,249)
        }
        XCTAssertGreaterThan(joined,100)
    }

    private func key(_ p:Point) -> SIMD2<Int> {
        SIMD2(Int((p.x*100).rounded()),Int((p.y*100).rounded()))
    }

    func testStraightSurveysSplitAtRealJunctions() throws {
        let plan = try survey(0)
        // Isolate the street geometry before applying the airport and route reserves.
        let graph = CitySurvey.Graph(plan,valid:{_,_,_ in true},available:{_ in true})
        var degrees = [SIMD2<Int>:Int](), lengths = [Int:Double]()
        var directions = Set<Int>(), maxDrift = 0.0
        for s in graph.segments {
            degrees[key(s.a), default:0] += 1
            degrees[key(s.b), default:0] += 1
            let d = s.b-s.a, axis = plan.roads[s.road].axis
            maxDrift = max(maxDrift,abs(d.x*axis.y-d.y*axis.x))
            lengths[s.road, default:0] += simd_length(d)
            if simd_length(d)>80 {
                directions.insert(Int((atan2(axis.y,axis.x)*180/Double.pi).rounded()) % 180)
            }
        }
        let paths = graph.segments.filter { $0.footpath }
        XCTAssertFalse(paths.isEmpty)
        XCTAssertTrue(paths.allSatisfy { plan.roads[$0.road].width<9 })
        let served = Set(graph.segments.filter { plan.roads[$0.road].width>=10 }.map(\.component))
        XCTAssertTrue(Set(graph.components).isSubset(of:served))
        let t = degrees.values.filter { $0==3 }.count, x = degrees.values.filter { $0==4 }.count
        let long = lengths.values.filter { $0>500 }.count
        print("Metro survey before reservations, \(t) three-arm, \(x) four-arm, \(long) lines over 500 m, max lateral drift \(maxDrift) m")
        XCTAssertGreaterThan(t,1000)
        XCTAssertGreaterThan(x,500)
        XCTAssertGreaterThan(long,100)
        XCTAssertGreaterThan(directions.count,60)
        XCTAssertLessThan(maxDrift,0.00001)
        XCTAssertFalse(degrees.values.contains(1))
    }

    func testBothSidesSurveyTheSameCity() throws {
        // The same strip of lots is computed twice, with distinct local
        // origins. Test the full corners and their order, not just the seed.
        func strip(_ east:Int) throws -> [SIMD2<Int>:[SIMD2<Int>]] {
            let shift = Point(Double(east)*CruiseColumn.width,0)
            var result = [SIMD2<Int>:[SIMD2<Int>]]()
            for b in try survey(east).blocks {
                let p = b.center+shift
                if abs(p.x-CruiseColumn.width*0.5)<220 && abs(p.y)<14000 {
                    result[key(p)] = b.outline.map { key($0.p+shift) }
                }
            }
            return result
        }
        let west = try strip(0), east = try strip(1)
        XCTAssertGreaterThan(west.count,20)
        print("Cross-tile survey, \(west.count) west vs \(east.count) east")
        XCTAssertEqual(west.filter { east[$0.key] != $0.value }.count,0)
        XCTAssertEqual(west.count,east.count)
    }
}
