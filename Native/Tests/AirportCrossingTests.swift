import XCTest
import simd
@testable import EstuaryKit

final class AirportCrossingTests: XCTestCase {
    func testAllCombinationsUseTheirOwnSurveyedAxes() throws {
        for family in [AirportPlan.Family.rotunda,.courtyard,.necklace] {
            for layout in AirportPlan.CrossingLayout.allCases {
                let plan = AirportPlan(center:Point(510,-30),elevation:2,yaw:-0.66,seed:1847,family:family,crossing:layout)
                let strips = plan.runways
                let parts = plan.model().parts
                let primary = plan.activeRunways, transverse = strips.filter(\.isCrosswind)
                XCTAssertEqual(primary.count,2)
                XCTAssertEqual(transverse.count,layout == .parallel ? 0:layout == .diagonal ? 1:2)
                XCTAssertEqual(plan.halfSize,Point(2700,2100))
                XCTAssertEqual(plan.layout.contactStands,parts.filter { $0.width==4.6 && $0.mesh=="drum" }.count)
                let pavement = parts.filter { $0.mesh=="surface" && $0.width>2000 && $0.depth>=45 && $0.depth<=60 }
                XCTAssertEqual(pavement.count,strips.count)
                for r in strips {
                    let strip = try XCTUnwrap(pavement.first { abs($0.width-r.length)<0.01 && $0.depth==r.width })
                    XCTAssertEqual(simd_distance(strip.position,Point(r.x,r.z)),0,accuracy:1e-6)
                    XCTAssertEqual(strip.yaw,r.angle,accuracy:1e-6)
                    XCTAssertEqual(abs(r.number(yaw:plan.yaw,reverse:false)-r.number(yaw:plan.yaw,reverse:true)),18)
                    let taxi = try XCTUnwrap(parts.first { $0.mesh=="surface" && $0.depth==25 &&
                        simd_distance($0.position,r.point(r.x,offset:173)) < 0.01 })
                    XCTAssertEqual(taxi.yaw,r.angle,accuracy:1e-6)
                    XCTAssertGreaterThan(taxi.width,r.length-162)
                    // No static aircraft, lights or structures on the through paths.
                    for part in parts where part.mesh != "surface" {
                        XCTAssertFalse(r.inMovementArea(part.position,margin:0),
                                       "\(family) \(layout) \(part.mesh) \(part.position)")
                    }
                }
                let crossings = transverse.map { other in primary.compactMap { $0.intersection(with:other) } }
                XCTAssertEqual(crossings.map(\.count),layout == .parallel ? []:layout == .offset ? [0,2]:layout == .grid ? [2,2]:[2])
                for point in crossings.flatMap({$0}) {
                    XCTAssertTrue(plan.contains(plan.world(point)))
                    let covering = pavement.filter {
                        let d = point - $0.position
                        return abs(simd_dot(d,$0.axis)) < $0.width/2 &&
                            abs(simd_dot(d,Point(-$0.axis.y,$0.axis.x))) < $0.depth/2
                    }
                    XCTAssertEqual(covering.count,2)
                    let top = try XCTUnwrap(covering.max { $0.y < $1.y })
                    XCTAssertEqual(top.yaw,0)
                }
                let entrance = parts.filter { $0.mesh=="surface" && $0.kind == 6 && $0.depth==16 }
                XCTAssertTrue(entrance.contains { $0.position.y+$0.extent.y>2095 && abs($0.position.x)<25 })
            }
        }
    }

    func testCrosswindApproachFollowsTheRotatedThreshold() {
        let plan = AirportPlan(center:Point(2100,400),elevation:24,yaw:0.36,seed:1847,family:.courtyard)
        let diagonal = plan.runways.last!
        XCTAssertEqual(diagonal.number(yaw:0,reverse:false),2)
        XCTAssertEqual(diagonal.number(yaw:0,reverse:true),20)
        let center = plan.world(diagonal.point(diagonal.start-2600))
        let ceiling = UrbanFabric.approachLimit(plan,center:center,dx:.zero,dz:.zero)
        XCTAssertEqual(ceiling,35+2600*0.028,accuracy:1e-6)
    }
}
