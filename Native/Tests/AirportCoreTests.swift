import XCTest
import simd
@testable import EstuaryKit

final class AirportCoreTests: XCTestCase {
    func testCurbLoopsAndGateSchedules() throws {
        let cases: [(AirportPlan.Family,Int,Int)] = [(.radialCore,4,57),(.fanCore,3,65),(.midfieldCore,3,97)]
        for (family,halls,stands) in cases {
            let plan = AirportPlan(center:.zero,elevation:20,yaw:0,seed:1847,family:family)
            let field = Airfield(plan)
            let path = field.coreTerminals()
            XCTAssertEqual(path.first,path.last)
            XCTAssertEqual(plan.layout.primaryStands,stands)
            XCTAssertEqual(plan.layout.hallCount,halls)
            let parts = field.model.parts
            let stops = parts.filter { $0.mesh == "surface" && ($0.depth == 1.3 || $0.depth == 1.32) && $0.color == field.yellow }
            XCTAssertEqual(stops.count,stands)
            let parking = parts.filter { $0.mesh == "saloon" && $0.y > 10 }
            XCTAssertGreaterThan(parking.count,200)
            for (i,lead) in stops.enumerated() {
                let stop = lead.position-lead.axis*((lead.width-0.1)/2)
                for other in stops.prefix(i) {
                    let b = other.position-other.axis*((other.width-0.1)/2)
                    XCTAssertGreaterThan(simd_distance(stop,b),44,"\(family) \(stop) and \(b)")
                }
                XCTAssertFalse(path.contains { simd_distance($0,stop) < 40 })
            }
        }
    }

    func testPublicRoadsAndTerminalClearances() throws {
        for family in [AirportPlan.Family.radialCore,.fanCore,.midfieldCore] {
            let field = Airfield(AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:family))
            let loop = field.coreTerminals()
            let parts = field.model.parts
            let roads = parts.filter { $0.mesh=="surface" && $0.color==field.asphalt }
            let leads = parts.filter { $0.mesh=="surface" && ($0.depth==1.3 || $0.depth==1.32) && $0.color==field.yellow }
            let noses = leads.map { $0.position-$0.axis*(($0.width-0.1)/2) }
            func clearance(_ p:Point,_ road:SiteModel.Part) -> Double {
                let d = p-road.position
                let u = road.axis, v = Point(-u.y,u.x)
                let offset = Point(abs(simd_dot(d,u))-road.width/2,abs(simd_dot(d,v))-road.depth/2)
                return simd_length(simd_max(offset,.zero))
            }
            // Count all stands, including unoccupied gates, and measure to
            // the road shoulders. This includes garage exits and slip roads.
            for road in roads {
                XCTAssertTrue(noses.allSatisfy { clearance($0,road)>70 })
            }
            for p in loop {
                XCTAssertTrue(roads.contains { clearance(p,$0)<0.01 })
            }
            let planting = parts.filter { ["elm","crown","fanpalm"].contains($0.mesh) && $0.y<5 }
            for p in planting {
                XCTAssertFalse(roads.contains { clearance(p.position,$0)<p.width/2 })
            }
            if family == .radialCore {
                XCTAssertTrue(parts.contains { $0.mesh=="garageSectors" })
                let portal = try XCTUnwrap(parts.first { $0.kind==40 && $0.position==Point(0,470) })
                XCTAssertGreaterThan(portal.y,7)
                // Through lanes are centered on either side of the median.
                for z in stride(from:418.0,through:521,by:2) {
                    for sign in [-1.0,1] {
                        let p = Point(sign*12,z)
                        XCTAssertTrue(roads.contains { clearance(p,$0)<0.01 })
                    }
                }
            } else if family == .midfieldCore {
                let vaults = parts.filter { $0.mesh=="barrel" && $0.depth>700 }
                XCTAssertEqual(vaults.count,2)
                XCTAssertTrue(vaults.allSatisfy { $0.extent.y<20 && $0.extent.x>400 })
            } else {
                for x in [-187.0,-126,126,187] {
                    XCTAssertTrue(roads.contains { clearance(Point(x,32),$0)<0.01 })
                }
            }
        }
    }

    func testBridgeApproachesAndRailSeams() throws {
        for length in [1750.0,3800,4200,4800,5400] {
            let project = AirportReclamation(bridgeLength:length)
            let plan = AirportPlan(center:Point(2150,-1620),elevation:AirportReclamation.level,
                                   yaw:3.06,seed:1847,family:.terraces,reclamation:project)
            let field = Airfield(plan)
            field.islandWorks(project)
            let tracks = field.model.parts.filter { $0.kind == 7 && $0.position.x == 18 }
            XCTAssertEqual(tracks.count,3)
            XCTAssertEqual(simd_distance(plan.access,plan.mainland),length,accuracy:0.001)
            for part in tracks { XCTAssertLessThanOrEqual(abs(part.rise)/part.depth,Alignment.railway.grade) }
            XCTAssertGreaterThan(tracks[1].y+plan.elevation,Alignment.deck)
            for (a,b) in zip(tracks,tracks.dropFirst()) {
                XCTAssertEqual(a.position.y+a.depth/2,b.position.y-b.depth/2,accuracy:1e-5)
                XCTAssertEqual(a.y+a.rise/2,b.y-b.rise/2,accuracy:1e-5)
            }
            XCTAssertEqual(tracks[0].position.y-tracks[0].depth/2,plan.halfSize.y)
            XCTAssertEqual(tracks[2].position.y+tracks[2].depth/2,plan.halfSize.y+length)
        }
    }
}
