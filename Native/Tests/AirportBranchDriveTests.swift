import XCTest
import simd
@testable import EstuaryKit

final class AirportBranchDriveTests: XCTestCase {
    func testCurbsStayOnTheirOwnPavementAndReachStationWalks() {
        for family in AirportPlan.Family.allCases where !family.hasCore && family != .starfish {
            let plan = AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:family)
            let field = Airfield(plan)
            let site = field.assemble()
            let roads = site.model.parts.filter {
                $0.mesh == "surface" && $0.color == field.asphalt && $0.depth == 20
            }
            let walls = site.model.parts.filter { $0.kind == 40 && $0.position.y < 466+family.branchExtension }
            let bridges = site.model.parts.filter { $0.kind == 2 && $0.depth == 148 }
            XCTAssertEqual(bridges.count,family == .regional ? 1:2)
            for bridge in bridges {
                let end = bridge.position.y-bridge.depth/2
                XCTAssertTrue(walls.contains { wall in
                    abs(wall.position.x-bridge.position.x)+bridge.width/2 < wall.width/2 &&
                    abs(wall.position.y-end) <= wall.depth/2
                })
            }
            // The elevated hold bars at runway crossings are also 1.3 m wide.
            let leads = site.model.parts.filter {
                $0.mesh=="surface" && ($0.depth==1.3 || $0.depth==1.31 || $0.depth==1.32) && $0.color==field.yellow && $0.y==0.31
            }
            XCTAssertEqual(leads.count,plan.layout.contactStands)
            for lead in leads {
                let nose = lead.position-lead.axis*((lead.width-0.1)/2)
                for road in roads {
                    let local = nose-road.position, u = road.axis
                    let d = Point(abs(simd_dot(local,u)),abs(simd_dot(local,Point(-u.y,u.x))))
                    XCTAssertGreaterThan(simd_length(simd_max(.zero,d-Point(road.width,road.depth)/2)),70)
                }
            }
            XCTAssertEqual(site.loop.first,site.loop.last)
            for (a,b) in zip(site.loop,site.loop.dropFirst()) {
                // Include samples between the end points on the long kerbs.
                for step in 0...10 {
                    let p = a+(b-a)*(Double(step)/10)
                    XCTAssertGreaterThan(p.y,490+family.branchExtension)
                    XCTAssertTrue(roads.contains { road in
                        let local = p-road.position, u = road.axis
                        return abs(simd_dot(local,u)) < road.width/2 &&
                            abs(simd_dot(local,Point(-u.y,u.x))) < road.depth/2-1.5
                    },"Off pavement at \(family) \(p)")
                }
            }
        }
    }

    func testNineSatelliteGatesAndUnobstructedBridgeSpan() throws {
        let plan = AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:.delta)
        let field = Airfield(plan)
        field.branchTerminals()
        let parts = field.model.parts
        let decks = parts.filter { $0.mesh == "block" && $0.width == 20 && $0.depth == 200 }
        let span = try XCTUnwrap(decks.first)
        XCTAssertGreaterThanOrEqual(span.y,28)
        let taxi = try XCTUnwrap(parts.first {
            $0.color == field.yellow && $0.depth == 1.57 &&
            abs($0.position.x-span.position.x)<$0.extent.x && abs($0.position.y-span.position.y)<80
        })
        let gates = parts.filter {
            $0.mesh == "drum" && $0.width == 4.6 && $0.position.x > 445 && abs($0.position.y-46-plan.family.branchExtension) < 72
        }
        XCTAssertEqual(gates.count,9)
        for part in parts where part.mesh != "surface" && part.y < span.y {
            let dx = abs(part.position.x-span.position.x)-part.extent.x
            let dz = abs(part.position.y-taxi.position.y)-part.extent.y
            XCTAssertTrue(dx>10 || dz>35,"Obstruction under the satellite bridge: \(part)")
        }
    }
}
