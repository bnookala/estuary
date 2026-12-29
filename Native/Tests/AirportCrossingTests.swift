import XCTest
import simd
@testable import EstuaryKit

final class AirportCrossingTests: XCTestCase {
    // Match the two far-corner offsets applied by World.metal.
    private func covers(_ part: SiteModel.Part, _ p: Point) -> Bool {
        let q = p-part.position, u = part.axis
        let t = simd_dot(q,Point(-u.y,u.x))/part.depth+0.5
        guard t >= -1e-6 && t <= 1+1e-6 else { return false }
        let x = simd_dot(q,u)
        return x >= -part.width/2+Double(part.wall.x)*t-0.0001 &&
               x <= part.width/2+Double(part.wall.y)*t+0.0001
    }

    func testAllCombinationsUseTheirOwnSurveyedAxes() throws {
        for family in [AirportPlan.Family.rotunda,.courtyard,.necklace] {
            for layout in AirportPlan.CrossingLayout.allCases {
                let plan = AirportPlan(center:Point(510,-30),elevation:2,yaw:-0.66,seed:1847,family:family,crossing:layout)
                let strips = plan.runways
                let field = Airfield(plan)
                let parts = field.assemble().model.parts
                let primary = plan.activeRunways, transverse = strips.filter(\.isCrosswind)
                XCTAssertEqual(primary.count,2)
                XCTAssertEqual(transverse.count,layout == .parallel ? 0:layout == .diagonal ? 1:2)
                XCTAssertEqual(plan.halfSize,Point(2700,2100))
                XCTAssertEqual(plan.layout.contactStands,parts.filter { $0.width==4.6 && $0.mesh=="drum" }.count)
                let pavement = parts.filter { $0.mesh=="surface" && $0.color==field.asphalt && abs($0.y-0.6)<1e-6 }
                let lanes = parts.filter { $0.mesh=="surface" && $0.color==0x626564 && $0.depth==25 }
                for r in strips {
                    XCTAssertEqual(abs(r.number(yaw:plan.yaw,reverse:false)-r.number(yaw:plan.yaw,reverse:true)),18)
                    for end in [r.start,r.end] {
                        let part = try XCTUnwrap(pavement.first { covers($0,r.point(end)) })
                        XCTAssertEqual(part.yaw,r.angle,accuracy:1e-6)
                        XCTAssertEqual(part.depth,r.width,accuracy:1e-6)
                    }
                    // A runway is continuous at every station. Each taxiway
                    // resumes on the other side wherever it shares pavement.
                    let taxi = lanes.filter { abs(sin($0.yaw-r.angle))<1e-6 }
                    for x in stride(from:r.start+80,through:r.end-80,by:13) {
                        XCTAssertTrue(pavement.contains { covers($0,r.point(x)) })
                        if x>=r.start+126 && x<=r.end-126 {
                            let lane = r.point(x,offset:173)
                            XCTAssertTrue(taxi.contains { covers($0,lane) } || pavement.contains { covers($0,lane) })
                        }
                    }
                    // The parallel now turns to meet the runway at both
                    // ends. Survey the curved path as well as the tangent.
                    for sign in [-1.0,1] {
                        let x = sign>0 ? r.start+80:r.end-80
                        let b = r.point(x,offset:173)
                        for d in stride(from:0.0,through:127,by:1) {
                            let p = r.point(x,offset:d)
                            XCTAssertTrue(lanes.contains { covers($0,p) } || pavement.contains { covers($0,p) })
                        }
                        for degrees in 0...90 {
                            let theta = Double(degrees)*Double.pi/180
                            let p = r.point(x+sign*46*(1-cos(theta)),offset:127+46*sin(theta))
                            XCTAssertTrue(lanes.contains { covers($0,p) } || pavement.contains { covers($0,p) })
                        }
                        let feedsHangars = r.isCrosswind && layout == .diagonal && sign>0
                        XCTAssertEqual(taxi.contains { covers($0,b) },feedsHangars,"Taxiway end at \(b)")
                    }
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
                    let covering = pavement.filter { covers($0,point) }
                    XCTAssertEqual(covering.count,1)
                    XCTAssertEqual(covering.first?.yaw,0)
                }
                let entrance = parts.filter { $0.mesh=="surface" && $0.kind == 6 && $0.depth==16 }
                XCTAssertTrue(entrance.contains { $0.position.y+$0.extent.y>2095 && abs($0.position.x)<25 })
            }
        }
    }

    func testIntersectionFootprintIsOneClearSheetOfAsphalt() {
        for layout in AirportPlan.CrossingLayout.allCases where layout != .parallel {
            for island in [false,true] {
                let works = island ? AirportReclamation(bridgeLength:4200):nil
                let plan = AirportPlan(center:.zero,elevation:9,yaw:0.57,seed:1847,
                                       family:.fanCore,crossing:layout,reclamation:works)
                let field = Airfield(plan)
                let parts = field.assemble().model.parts.filter { $0.mesh=="surface" }
                let pavement = parts.filter { $0.color==field.asphalt && abs($0.y-0.6)<1e-6 }
                var expected = plan.runways.reduce(0.0) { $0+$1.length*$1.width }
                for a in plan.activeRunways {
                    for b in plan.runways where b.isCrosswind {
                        guard let p = a.intersection(with:b) else { continue }
                        let sine = simd_dot(a.axis,b.normal)
                        expected -= a.width*b.width/abs(sine)
                        // Probe the actual parallelogram, including both edge
                        // stripes, tyre streaks and the four acute corners.
                        let near = parts.filter {
                            simd_distance(p,$0.position) < simd_length($0.extent)+100
                        }
                        for i in [-0.499,-0.47,-0.1,0,0.1,0.47,0.499] {
                            for j in [-0.499,-0.47,-0.1,0,0.1,0.47,0.499] {
                                let q = p + (a.axis*(j*b.width) - b.axis*(i*a.width))/sine
                                let layers = near.filter { covers($0,q) }
                                XCTAssertEqual(layers.map(\.color),[field.asphalt],"\(layout) \(island) \(q)")
                            }
                        }
                    }
                }
                let area = pavement.reduce(0.0) { total,p in
                    let far = p.width + Double(p.wall.y)-Double(p.wall.x)
                    return total + (p.width+far)*p.depth/2
                }
                XCTAssertEqual(area,expected,accuracy:0.01,"\(layout) \(island)")
            }
        }
    }

    func testTaxiwayPaintAndShouldersStopAtTheRunwayEdges() {
        let taxiColors: Set<Int> = [0x626564,0x898984,0xffc548,0xe4bb62]
        for layout in AirportPlan.CrossingLayout.allCases where layout != .parallel {
            for island in [false,true] {
                let works = island ? AirportReclamation(bridgeLength:4200):nil
                let plan = AirportPlan(center:.zero,elevation:9,yaw:0,seed:1847,
                                       family:.rotunda,crossing:layout,reclamation:works)
                let taxi = plan.model().parts.filter { $0.mesh=="surface" && taxiColors.contains($0.color) }
                for a in plan.runways {
                    for b in plan.runways where a.isCrosswind != b.isCrosswind {
                        guard let p = a.intersection(with:b) else { continue }
                        let sine = simd_dot(a.axis,b.normal)
                        let q = p + a.axis*((b.taxi-b.z)/sine)
                        let near = taxi.filter { simd_distance(q,$0.position) < simd_length($0.extent)+70 }
                        for side in [-15.0,-11.5,0,11.5,15] {
                            for lateral in [-0.499,0,0.499] {
                                let point = q + (a.axis*side-b.axis*(lateral*a.width))/sine
                                XCTAssertFalse(near.contains { covers($0,point) },"\(layout) \(island) \(point)")
                            }
                        }
                    }
                }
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
