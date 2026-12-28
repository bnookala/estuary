import XCTest
import simd
@testable import EstuaryKit

final class AirportCoreTests: XCTestCase {
    func testCurbLoopsAndGateSchedules() throws {
        let cases: [(AirportPlan.Family,Int,Int)] = [(.radialCore,4,57),(.fanCore,3,65),(.midfieldCore,3,95)]
        for (family,halls,stands) in cases {
            let plan = AirportPlan(center:.zero,elevation:20,yaw:0,seed:1847,family:family)
            let field = Airfield(plan)
            let path = field.coreTerminals()
            XCTAssertEqual(path.first,path.last)
            XCTAssertEqual(plan.layout.contactStands,stands)
            XCTAssertEqual(plan.layout.hallCount,halls)
            let parts = field.model.parts
            let stops = parts.filter { $0.mesh == "surface" && $0.depth == 1.3 && $0.color == field.yellow }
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
