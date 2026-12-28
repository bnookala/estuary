import XCTest
import simd
@testable import EstuaryKit

final class StreetTransitionTests: XCTestCase {
    func testMergeExtendsAcrossTerrainStripsAndReversesExactly() {
        let broad = StreetMouths.Cut(negative:4,taper:3)
        let p = StreetMouths.Profile(start:broad,finish:.init(),run:78)
        let q = StreetMouths.Profile(start:.init(),finish:broad,run:78)
        XCTAssertGreaterThan(p.count,3)
        XCTAssertEqual(p.trim(0),3)
        XCTAssertEqual(p.trim(39),1.5,accuracy:0.001)
        XCTAssertEqual(p.trim(78),0)
        func taper(_ packed:Float) -> Int { (Int(packed)>>17)&15 }
        var previous = 12
        for i in 0..<p.count {
            let x = 78*Double(i)/Double(p.count)
            let y = 78*Double(i+1)/Double(p.count)
            let strip = p.cuts(from:x,to:y)
            let other = q.cuts(from:78-y,to:78-x)
            XCTAssertEqual(strip.x,other.y)
            XCTAssertEqual(strip.y,other.x)
            XCTAssertEqual(previous,taper(strip.x))
            XCTAssertLessThanOrEqual(taper(strip.y),previous)
            XCTAssertEqual(Int(strip.x) & 255,i==0 ? 32:0)
            XCTAssertEqual(Int(strip.y) & 65535,0)
            previous = taper(strip.y)
        }
        XCTAssertEqual(previous,0)
    }

    func testKeepUsefulFootpathsAndRetireOnlyParallelShortcuts() {
        func check(_ b:Point,_ width:Double) -> Bool {
            let corner = Point(96,0)
            let graph = CitySurvey.Graph(segments:[
                .init(a:.zero,b:corner,road:0,component:0,footpath:false),
                .init(a:corner,b:b,road:1,component:0,footpath:false),
                .init(a:.zero,b:b,road:2,component:0,footpath:true)
            ],occupied:[],components:[])
            let mouths = StreetMouths(graph,widths:[width,10,2.7],network:.init(regional:[]))
            XCTAssertEqual(mouths.repeatsSidewalk(.zero,b),mouths.repeatsSidewalk(b,.zero))
            return mouths.repeatsSidewalk(.zero,b)
        }
        XCTAssertTrue(check(Point(96,18),12.6))
        XCTAssertFalse(check(Point(96,18),7.6))
        XCTAssertFalse(check(Point(96,65),12.6))
    }
}
