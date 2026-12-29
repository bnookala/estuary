import XCTest
import simd
@testable import EstuaryKit

final class AirportTerracesTests: XCTestCase {
    func testBothHallsSpanTheTwoConcourses() {
        let plan = AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:.terraces)
        let field = Airfield(plan)
        let loop = field.terraceTerminals()
        let parts = field.model.parts
        let halls = parts.filter { $0.mesh == "block" && $0.y == 9.8 && $0.height == 2.2 }
        let ribbons = parts.filter { $0.kind == 40 && $0.depth == 66 }
        XCTAssertEqual(halls.count,2)
        XCTAssertEqual(halls.count,plan.layout.hallCount)
        XCTAssertEqual(parts.filter { $0.mesh == "timberCanopy" }.count,1)
        XCTAssertEqual(parts.filter { $0.mesh == "barrel" && $0.depth == 144 }.count,15)
        XCTAssertEqual(loop.first,loop.last)
        let docks = parts.filter { $0.mesh == "drum" && $0.width == 4.6 }
        XCTAssertEqual(docks.count,34)
        XCTAssertEqual(docks.count,plan.layout.primaryStands)
        for side in [-1.0,1] {
            let wing = ribbons.filter { $0.position.x*side > 0 }.sorted { $0.position.y < $1.position.y }
            guard wing.count == 3 else { return XCTFail("Each concourse has two bars and a diagonal gallery") }
            XCTAssertGreaterThan(abs(wing[1].axis.x),0.2)
            XCTAssertGreaterThan((wing[2].position.x-wing[0].position.x)*side,40)
            for (a,b) in zip(wing,wing.dropFirst()) {
                let distance = simd_distance(a.position+a.axis*(a.width/2),b.position-b.axis*(b.width/2))
                XCTAssertLessThan(distance,7)
            }
            let along = docks.filter { side*$0.position.x > 520 && abs($0.position.y-23)<495 }
            XCTAssertEqual(along.count,15)
            for roof in halls {
                // Every hall must meet its gallery on both ends. The
                // southerly wing moves outward beyond the angled segment.
                let spine = roof.position.y < 0 ? wing[0]:wing[2]
                XCTAssertTrue(parts.contains { p in
                    guard p.kind == 40 && p.depth == 47 && p.position.y == roof.position.y else { return false }
                    return side*p.position.x+p.extent.x >= side*spine.position.x &&
                        side*p.position.x-p.extent.x <= side*roof.position.x + roof.extent.x
                })
            }
        }
    }

    func testSteppedGateLeadsAndCoachLoops() {
        let field = Airfield(AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:.terraces))
        _ = field.terraceTerminals()
        let parts = field.model.parts
        let leads = parts.filter { $0.mesh == "surface" && ($0.depth == 1.3 || $0.depth == 1.32) && $0.color == field.yellow }
        XCTAssertEqual(leads.count,34)
        let angled = leads.filter { abs($0.axis.x)>0.1 && abs($0.axis.y)>0.1 }
        XCTAssertEqual(angled.count,6)
        for lead in leads where abs(lead.axis.x)>0.1 {
            let end = lead.position+lead.axis*((lead.width-0.1)/2)
            XCTAssertEqual(abs(end.x),696,accuracy:1e-5)
        }
        let roads = parts.filter { $0.mesh == "surface" && $0.color == field.asphalt }
        for road in roads {
            // Include the whole shoulder of the bypass and both coach
            // loops. Their outer edge must stay inside the planted bank.
            XCTAssertLessThan(abs(road.position.x)+road.extent.x,410)
        }
        XCTAssertTrue(roads.contains { $0.position.y == 8 && $0.width>245 })
        XCTAssertTrue(roads.contains { abs($0.position.x)>385 && $0.position.y>400 })
    }

    func testApproachRoadPassesBelowTheSouthernHall() {
        let field = Airfield(AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:.terraces))
        _ = field.terraceTerminals()
        let parts = field.model.parts
        for x in [-31.0,31] {
            for z in stride(from:182.0,through:292,by:5) {
                let over = parts.filter { p in
                    abs(p.position.x-x) < p.extent.x+8 && abs(p.position.y-z) < p.extent.y
                }
                XCTAssertTrue(over.contains { $0.mesh == "surface" && $0.color == field.asphalt })
                XCTAssertFalse(over.contains { $0.mesh != "surface" && $0.y < 6 })
            }
        }
        XCTAssertTrue(parts.contains { p in
            p.kind == 2 && p.position.x == 0 && p.y == 12 && p.position.y+p.extent.y == 720
        })
    }
}
