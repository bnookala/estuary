import XCTest
import simd
@testable import EstuaryKit

final class CourtEdgeTests: XCTestCase {
    private let front = Point(37,-16), axis = Point(0.6,0.8), inward = Point(-0.8,0.6)

    private func local(_ p:Point) -> Point {
        Point(simd_dot(p-front,axis),simd_dot(front-p,inward))
    }

    private func height(_ p:Point) -> Double {
        let q = local(p)
        return 12+0.01*q.x+0.02*q.y
    }

    private func walk(_ x:Double,_ depth:Double,_ plots:[EntrancePlot]) -> EntryWalk {
        let run = depth+0.35
        return EntryWalk(center:front+axis*x-inward*(run/2),start:12.18+0.01*x+0.02*run,
                         rise: -0.02*run,width:1.5,depth:run,color:0xb1a797,level:2,
                         yaw:atan2(axis.y,axis.x),planting:plots)
    }

    func testMirroredCurbMatchesBothCornerGradesWithoutEnteringSidewalk() {
        for slope in [-0.075,0.075] {
            // The paving query allows five centimetres beneath the curb.
            let plots = EntrancePlot.fit(shrubs:[],front:front,axis:axis,halfWidth:6,
                gap:5.35,landing:1.5,seed:5,ground:height,blocked:{ _ in false },
                paved:{ p in
                    let q = self.local(p)
                    return q.y>5.05+slope*q.x
                },row:8)
            guard plots.count==2 else { return XCTFail("Expected two surveyed halves") }
            var entry = walk(0,5,plots)
            entry.alignCourt(inward:inward)
            XCTAssertEqual(entry.planting[0].curb.y,entry.planting[1].curb.x)
            for p in entry.planting {
                XCTAssertTrue(p.stone)
                XCTAssertFalse(p.stepping)
                for i in 0...12 {
                    let u = Double(i)/12
                    let extra = blend(p.curb.x,p.curb.y,u)
                    XCTAssertGreaterThan(extra,0)
                    XCTAssertLessThan(extra,1.8)
                    let tip = p.center+axis*(p.width*(u-0.5))-inward*(p.depth/2+extra)
                    let q = local(tip)
                    XCTAssertLessThanOrEqual(abs(q.x),6+1e-8)
                    let gap = 5+slope*q.x-q.y
                    XCTAssertGreaterThanOrEqual(gap,0)
                    XCTAssertLessThan(gap,0.03)
                    let y = p.start+p.bank*(u-0.5)-p.rise*extra/p.depth
                    XCTAssertEqual(y,height(tip)+0.065,accuracy:1e-8)
                }
            }
        }
    }

    private func panel(_ lo:Double,_ hi:Double,_ d:Double) -> EntrancePlot {
        let x = (lo+hi)/2
        return EntrancePlot(center:front+axis*x-inward*(d/2),width:hi-lo,depth:d,
                            start:12.065+0.01*x+0.02*d,rise: -0.02*d,
                            bank:0.01*(hi-lo),tint:0x728552,bed:false)
    }

    func testNoTaperAcrossMissingCurbReservationWaterOrGradeBreak() {
        let base = [panel(-6,0,4.3),panel(0,6,5)]
        func obstruction(_ q:Point) -> Bool { abs(q.x-3)<0.1 && q.y>4.7 }
        for condition in 0...6 {
            var plots = base
            CourtEdge.survey(&plots,front:front,axis:axis,half:6,ground:{ p in
                if obstruction(self.local(p)) {
                    if condition==0 { return 0 }
                    if condition==1 { return self.height(p)+0.06 }
                }
                return self.height(p)
            },blocked:{ condition==2 && obstruction(self.local($0)) },paved:{ p in
                let q = self.local(p)
                if condition==3 { return false }
                if condition==4 { return q.y>6.2 }
                if condition==5 && abs(q.x)<0.01 { return q.y>4.65 }
                return (condition==6 && obstruction(q)) || q.y>5.05+0.075*q.x
            })
            XCTAssertEqual(plots,base,"Failure case \(condition) must keep both rectangles intact")
        }
    }

    func testSteppingPathStaysInsideAsymmetricTitlesAndKeepsTheLawnPlane() throws {
        var row = EntranceRow()
        // One metre of side garden on the left, three on the right.
        row.entries = [(front,16,walk(0,8,[panel(-8,9,8)])),
                       (front+axis*20,16,walk(20,8,[panel(9,28,8)]))]
        row.finish(axis:axis)
        for (i,entry) in row.entries.enumerated() {
            let step = try XCTUnwrap(entry.walk.planting.first(where:{ $0.stepping }))
            let lawn = try XCTUnwrap(entry.walk.planting.first(where:{ !$0.stone }))
            XCTAssertEqual(step.tint,lawn.tint)
            XCTAssertEqual(step.width,i==0 ? 0.3:0.9,accuracy:1e-8)
            XCTAssertEqual(local(step.center).x+(i==0 ? 0.5 : -0.5)*step.width,9,accuracy:1e-8)
            XCTAssertEqual(step.width+lawn.width,i==0 ? 17:19,accuracy:1e-8)
            for p in [step,lawn] {
                for side in [-0.5,0.5] {
                    let edge = p.center+axis*(p.width*side)-inward*(p.depth/2)
                    XCTAssertGreaterThanOrEqual(local(edge).x,(i==0 ? -8.0:9.0)-1e-8)
                    XCTAssertLessThanOrEqual(local(edge).x,(i==0 ? 9.0:28.0)+1e-8)
                    XCTAssertEqual(p.start+p.bank*side,height(edge)+0.065,accuracy:1e-8)
                }
            }
        }
    }
}
