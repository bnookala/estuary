import XCTest
import simd
@testable import EstuaryKit

final class AirportBoulevardTests: XCTestCase {
    private func field(_ seed: UInt32) -> Airfield {
        Airfield(AirportPlan(center:.zero,elevation:0,yaw:0,seed:seed,family:.boulevard))
    }

    func testSevenHallsAndStaggeredDoubleSidedPiers() throws {
        let airport = field(1847)
        _ = airport.boulevardTerminals()
        let parts = airport.model.parts
        let sideHalls = parts.filter { $0.kind == 40 && $0.width == 88 && $0.depth >= 160 }
        XCTAssertEqual(sideHalls.count,6)
        let west = sideHalls.filter { $0.position.x < 0 }.map { $0.position.y }.sorted()
        let east = sideHalls.filter { $0.position.x > 0 }.map { $0.position.y }.sorted()
        XCTAssertEqual(west.count,3)
        XCTAssertEqual(east.count,3)
        for (a,b) in zip(west,east) { XCTAssertGreaterThan(abs(a-b),30) }
        let head = try XCTUnwrap(parts.first { $0.kind == 40 && $0.width == 475 })
        XCTAssertLessThan(head.position.y + head.extent.y,-200)
        let fingers = parts.filter { $0.kind == 40 && $0.depth == 42 && $0.width > 300 }
        XCTAssertEqual(fingers.count,6)
        XCTAssertEqual(Set(fingers.map(\.width)).count,3)
        let bridges = parts.filter { $0.mesh == "drum" && $0.width == 4.6 }
        XCTAssertEqual(bridges.count,85)
        XCTAssertEqual(bridges.count,airport.plan.layout.primaryStands)
        for finger in fingers {
            for side in [-1.0,1] {
                let gates = bridges.filter { bridge in
                    let d = bridge.position - finger.position
                    return abs(d.x) < finger.extent.x && (39...47).contains(d.y*side)
                }
                XCTAssertGreaterThanOrEqual(gates.count,4)
            }
        }
    }

    func testRoundSatellitesAndDeparturesDeck() {
        let airport = field(1847)
        _ = airport.boulevardTerminals()
        let parts = airport.model.parts
        let heads = parts.filter { $0.mesh == "drum" && $0.width == 100 }
        XCTAssertEqual(heads.count,2)
        let radial = parts.filter {
            $0.mesh == "surface" && $0.depth == 1.3 && $0.color == airport.yellow &&
                abs($0.axis.x)>0.1 && abs($0.axis.y)>0.1
        }
        XCTAssertEqual(radial.count,4)
        for lead in radial {
            let reach = (lead.width-0.1)/2
            let end = lead.position+lead.axis*reach
            let centre = lead.position-lead.axis*(reach+66)
            XCTAssertEqual(abs(end.x),862,accuracy:1e-5)
            XCTAssertTrue(heads.contains { simd_distance($0.position,centre)<0.01 })
        }
        let upper = parts.filter { $0.mesh == "surface" && $0.color == airport.asphalt && $0.width == 16.6 }
        XCTAssertFalse(upper.isEmpty)
        for side in [-1.0,1] {
            let slopes = upper.filter { $0.rise>0 && $0.position.x*side>0 }
            XCTAssertGreaterThan(slopes.count,10)
            var last = 0.3
            for p in slopes {
                XCTAssertEqual(p.y-p.rise/2,last,accuracy:0.001)
                XCTAssertLessThan(p.rise/p.depth,0.06)
                last = p.y+p.rise/2
            }
            XCTAssertEqual(last,7,accuracy:0.001)
            let straight = upper.filter { $0.position.x*side == 186 && $0.depth>500 }
            XCTAssertEqual(straight.count,1)
            for link in parts where link.kind==2 && link.width==199 {
                XCTAssertGreaterThan(link.y-0.68-last,4)
            }
        }
    }

    func testCarLoopAndFeederStayOnPavementBelowCoveredWalks() throws {
        let airport = field(1847)
        let loop = airport.boulevardTerminals()
        let parts = airport.model.parts
        XCTAssertEqual(loop.first,loop.last)
        let roads = parts.filter { $0.mesh == "surface" && $0.color == airport.asphalt && $0.depth >= 16 }
        func paved(_ p:Point) -> Bool {
            roads.contains { road in
                let v = p-road.position
                let u = road.axis
                return abs(simd_dot(v,u)) <= road.width/2 &&
                       abs(simd_dot(v,Point(-u.y,u.x))) <= road.depth/2
            }
        }
        for (a,b) in zip(loop,loop.dropFirst()) {
            let n = Int(ceil(simd_distance(a,b)/3))
            XCTAssertGreaterThan(n,0)
            for i in 0..<n {
                let p = a+(b-a)*(Double(i)/Double(n))
                XCTAssertTrue(paved(p),"Coach path leaves the loop at \(p)")
            }
        }
        for s in [-1.0,1] {
            for station in 0...30 {
                let t = Double(station)/30
                let point = Point(s*(12+60*t*t),640+130*(1-t)*(1-t))
                XCTAssertTrue(paved(point),"Approach gap at \(point)")
            }
        }
        let walks = parts.filter { $0.kind == 2 && $0.width == 199 && $0.y == 12 }
        XCTAssertEqual(walks.count,6)
        for walk in walks {
            XCTAssertLessThan(abs(walk.position.x)-walk.extent.x,17)
            XCTAssertGreaterThan(abs(walk.position.x)+walk.extent.x,206)
        }
        let incoming = parts.filter { $0.mesh == "block" && $0.y+$0.height == 12 &&
            abs($0.position.y + $0.extent.y-720) < 0.01 }
        let deck = try XCTUnwrap(incoming.first)
        XCTAssertEqual(deck.position.x,0)
        XCTAssertGreaterThanOrEqual(deck.width,9)
        XCTAssertTrue(parts.contains { $0.kind == 2 && $0.y == 12 && $0.position == deck.position })
        XCTAssertEqual(parts.filter { $0.mesh == "railcar" }.count,3)
    }
}
