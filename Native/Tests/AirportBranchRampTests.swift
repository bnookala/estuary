import XCTest
import simd
@testable import EstuaryKit

final class AirportBranchRampTests: XCTestCase {
    private func distance(_ p: Point, to part: SiteModel.Part) -> Double {
        let v = p - part.position, u = part.axis
        let local = Point(simd_dot(v,u),simd_dot(v,Point(-u.y,u.x)))
        return simd_length(simd_max(.zero,simd_abs(local)-Point(part.width,part.depth)/2))
    }

    func testWestRemoteStandsAcrossAllRunwayAndShoreLayouts() throws {
        for family in [AirportPlan.Family.delta,.orchard] {
            for crossing in AirportPlan.CrossingLayout.allCases {
                for offshore in [false,true] {
                    let project = offshore ? AirportReclamation(bridgeLength:4200) : nil
                    let plan = AirportPlan(center:.zero,elevation:9,yaw:0,seed:1847,
                                           family:family,crossing:crossing,reclamation:project)
                    try checkRamp(plan)
                }
            }
        }
    }

    func testPassingLaneMeetsAllFourFeedersAndClearsApproachLights() throws {
        for offshore in [false,true] {
            let plan = AirportPlan(center:.zero,elevation:9,yaw:0,seed:1847,family:.delta,crossing:.parallel,
                                   reclamation:offshore ? AirportReclamation(bridgeLength:4200):nil)
            let field = Airfield(plan)
            let parts = field.assemble().model.parts
            let outer = plan.runways[0], inner = plan.runways[1]
            let far = outer.taxi+118
            let pavement = parts.filter { $0.mesh == "surface" && $0.color == 0x626564 && ($0.depth == 25 || $0.depth == 36) }
            let lane = try XCTUnwrap(pavement.first { abs($0.position.y-far)<0.001 && $0.width>2200 })
            for x in AirportShoreline.taxiways {
                let feeder = Point(x,far)
                XCTAssertLessThan(distance(feeder,to:lane),0.01)
                XCTAssertTrue(pavement.contains { $0.depth == (x == 1160 ? 36:25) && abs($0.axis.y)>0.99 && distance(feeder,to:$0)<0.01 })
            }
            if offshore {
                XCTAssertLessThan(far+lane.depth/2,AirportShoreline.northBank-40)
            } else {
                let turn = try XCTUnwrap(pavement.first {
                    $0.position.x>2100 && distance(Point(2220,inner.z),to:$0)<0.01
                })
                XCTAssertGreaterThan(turn.position.x-turn.extent.x,inner.end+300)
            }
        }
    }

    private func checkRamp(_ plan: AirportPlan) throws {
        let name = "\(plan.family) \(plan.crossingLayout) \(plan.reclamation == nil ? "inland" : "island")"
        let field = Airfield(plan)
        let parts = field.assemble().model.parts
        let surfaces = parts.filter { $0.mesh == "surface" }
        let apron = try XCTUnwrap(surfaces.first {
            $0.color == field.slab && $0.position.x < -970 && $0.position.x > -1200 && $0.depth >= 1000
        },name)
        let strips = plan.runways
        // Check the outer edges as well as the stands. The diagonal island
        // narrows toward the west gate, while the grid has a taxiway to the west.
        for sign in [-1.0,1] {
            for i in -22...22 {
                let p = apron.position + Point(sign*apron.extent.x,Double(i)*apron.extent.y/22)
                XCTAssertTrue(plan.contains(plan.world(p),margin:-25),"\(name) apron edge \(p)")
                XCTAssertFalse(strips.contains { $0.inMovementArea(p,margin:20) },"\(name) apron edge \(p)")
            }
        }

        let yellow = surfaces.filter { $0.color == field.yellow }
        let leads = yellow.filter { $0.depth == 1.4 && $0.position.x < -970 && $0.position.x > -1200 }
            .sorted { $0.position.y < $1.position.y }
        let collector = yellow.filter { abs($0.position.x+970) < 0.01 && abs($0.axis.y) > 0.99 }
        let roads = surfaces.filter { $0.color == field.asphalt }
        XCTAssertTrue(roads.contains { distance(Point(-1135,0),to:$0) < 0.01 },"\(name) missing service road")
        XCTAssertEqual(leads.count,11,name)
        for (index,lead) in leads.enumerated() {
            let z = Double(index-5)*100
            let entry = Point(-970,z), stop = Point(-1106,z)
            // Surface strokes include a 5 cm cap at each end.
            let extent = lead.axis*((lead.width-0.1)/2) * (lead.axis.x < 0 ? -1.0 : 1.0)
            XCTAssertLessThan(simd_distance(lead.position+extent,entry),0.01,name)
            XCTAssertLessThan(simd_distance(lead.position-extent,stop),0.01,name)
            XCTAssertTrue(collector.contains { distance(entry,to:$0) < 0.01 },"\(name) disconnected at \(entry)")
            XCTAssertLessThan(distance(entry,to:apron),0.01,name)

            // Reserve the largest jet even at a vacant stand. The common
            // aircraft mesh fits a 19.4 m radius with its nose 18.85 m ahead.
            let center = stop + Point(18.85*1.8,0)
            let radius = 19.4*1.8
            let edge = apron.extent - simd_abs(center-apron.position)
            XCTAssertGreaterThan(min(edge.x,edge.y),radius,"\(name) off apron at \(center)")
            XCTAssertFalse(roads.contains { distance(center,to:$0) <= radius },"\(name) road at \(center)")
        }

        let jets = parts.filter {
            $0.mesh == "airliner" && $0.position.x < -970 && $0.position.x > -1200 && abs($0.position.y) < 600
        }
        XCTAssertFalse(jets.isEmpty,name)
        for jet in jets {
            let nose = jet.position + jet.axis*(18.85*jet.width)
            XCTAssertLessThanOrEqual(jet.width,1.8,name)
            XCTAssertEqual(jet.axis.x,-1,accuracy:0.001,name)
            XCTAssertEqual(nose.x,-1106,accuracy:0.01,name)
            XCTAssertTrue(leads.contains { abs($0.position.y-nose.y) < 0.01 },"\(name) off stand at \(nose)")
        }
    }
}
