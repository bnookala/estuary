import XCTest
import simd
@testable import EstuaryKit

final class EntranceRowTests:XCTestCase {
    private let origin = Point(37,-16), axis = Point(0.6,0.8), inward = Point(-0.8,0.6)

    // Along the street the ground rises 1%, toward the houses it falls 2%.
    private func plot(_ lo:Double,_ hi:Double,_ far:Double,near:Double = 0,bed:Bool = false) -> EntrancePlot {
        let mid = (lo+hi)/2
        return EntrancePlot(center:origin+axis*mid-inward*((near+far)/2),
                            width:hi-lo,depth:far-near,start:12+0.01*mid+0.02*far+(bed ? 0.128:0.065),
                            rise: -0.02*(far-near),bank:0.01*(hi-lo),tint:bed ? 0x725841:0x738c53,bed:bed)
    }

    private func add(_ x:Double,_ depth:Double,_ plots:[EntrancePlot],to row:inout EntranceRow) {
        let front = origin+axis*x, run = depth+0.35
        let walk = EntryWalk(center:front-inward*(run/2),start:12.18+0.01*x+0.02*run,
                             rise: -0.02*run,width:1.5,depth:run,color:0xb1a797,level:2,
                             yaw:atan2(axis.y,axis.x),planting:plots)
        row.entries.append((front,16,walk))
    }

    private func checkPlane(_ p:EntrancePlot,depth:Double) {
        for x in [-0.5,0.5] {
            for z in [-0.5,0.5] {
                let q = p.center+axis*(x*p.width)+inward*(z*p.depth)-origin
                let d = -simd_dot(q,inward)
                XCTAssertEqual(d,z<0 ? depth:0,accuracy:1e-8)
                let y = 12.065+0.01*simd_dot(q,axis)+0.02*d
                XCTAssertEqual(p.start+p.bank*x+p.rise*(z+0.5),y,accuracy:1e-8)
            }
        }
    }

    private func pair(_ a:Double,_ b:Double,spacing:Double = 18) -> EntranceRow {
        var row = EntranceRow()
        add(0,a,[plot(-9,9,a)],to:&row)
        add(spacing,b,[plot(spacing-9,spacing+9,b)],to:&row)
        return row
    }

    func testDeepPassageSplitsOnlyTheSurveyedWings() throws {
        var row = pair(8,8)
        row.finish(axis:axis)
        XCTAssertEqual(row.entries.count,2)
        for (index,entry) in row.entries.enumerated() {
            let plots = entry.walk.planting
            XCTAssertEqual(plots.count,2)
            let stone = try XCTUnwrap(plots.first(where:{ $0.stone }))
            XCTAssertGreaterThan(stone.width,0)
            XCTAssertLessThanOrEqual(stone.width,1+1e-8)
            let side = index==0 ? 1.0 : -1.0
            XCTAssertEqual(simd_dot(stone.center-origin,axis)+side*stone.width/2,9,accuracy:1e-8)
            var edge = -9.0
            for p in plots.sorted(by:{ simd_dot($0.center-$1.center,axis)<0 }) {
                XCTAssertEqual(simd_dot(p.center-entry.front,axis)-p.width/2,edge,accuracy:1e-8)
                edge += p.width
                checkPlane(p,depth:8)
            }
            XCTAssertEqual(edge,9,accuracy:1e-8)
        }
    }

    func testLongShallowRowGainsOnePassageButTightWallsStayClear() {
        var row = pair(4,4)
        add(36,4,[plot(27,45,4)],to:&row)
        row.finish(axis:axis)
        XCTAssertEqual(row.entries.flatMap { $0.walk.planting }.filter(\.stone).count,2)

        var narrow = EntranceRow()
        add(0,8,[plot(-8.4,8.4,8)],to:&narrow)
        add(16.8,8,[plot(8.4,25.2,8)],to:&narrow)
        narrow.finish(axis:axis)
        XCTAssertFalse(narrow.entries.flatMap { $0.walk.planting }.contains(where:{ $0.stone }))
    }

    func testShallowPairVacancyAndOffsetSidewalkKeepTheirLawns() {
        for var row in [pair(4,4),pair(8,8,spacing:18.75),pair(8,6)] {
            let original = row.entries.map { $0.walk.planting }
            row.finish(axis:axis)
            XCTAssertEqual(row.entries.map { $0.walk.planting },original)
        }
    }

    func testSkewedCourtRetainsBedAndClipsOnlyAtTheSidewalk() {
        let bed = plot(2,5,3,near:1,bed:true)
        for left in [4.3,5.0] {
            var row = EntranceRow()
            add(0,5,[plot(-8,0,left),plot(0,8,9.3-left),bed],to:&row)
            row.finish(axis:axis)
            let plots = row.entries[0].walk.planting
            XCTAssertEqual(plots.filter(\.bed),[bed])
            XCTAssertEqual(plots.filter(\.stone).count,2)
            for p in plots where p.stone {
                XCTAssertEqual(p.width,8)
                checkPlane(p,depth:4.3)
            }
        }
    }

    func testSmallCurbStepPreservesGrassOnBothSides() {
        let plots = [plot(-8,0,5),plot(0,8,4.8)]
        var row = EntranceRow()
        add(0,5,plots,to:&row)
        row.finish(axis:axis)
        XCTAssertEqual(row.entries[0].walk.planting,plots)
    }
}
