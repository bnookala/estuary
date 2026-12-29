import XCTest
import simd
@testable import EstuaryKit

final class AirportTrafficTests: XCTestCase {
    func testCompleteTurns() throws {
        for family in AirportPlan.Family.allCases {
            let plan = AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:family)
            let site = Airfield(plan).assemble()
            let traffic = AirportTraffic(plan:plan,network:site.network,model:site.model)
            XCTAssertGreaterThanOrEqual(traffic.flights.count,3,"\(family) routes from \(site.network.stands.count)")
            for flight in traffic.flights {
                let frames = flight.frames
                XCTAssertEqual(frames.first?.phase,.final)
                XCTAssertEqual(frames.last?.phase,.climb)
                XCTAssertGreaterThan(frames.first!.height,400)
                XCTAssertGreaterThan(frames.last!.height,500)
                XCTAssertTrue(frames.contains { $0.phase == .holdShort })
                XCTAssertTrue(frames.contains { $0.phase == .pushback })
                let parked = try XCTUnwrap(frames.first { $0.phase == .parked })
                let nose = parked.point+Point(cos(parked.yaw),sin(parked.yaw))*(flight.plane.reference)
                XCTAssertLessThan(simd_distance(nose,site.network.stands[flight.stand].nose),0.01)
                let speed = zip(frames,frames.dropFirst()).map { simd_distance($0.point,$1.point)*2 }.max()!
                XCTAssertEqual(speed,AirportAircraft.rolls[flight.plane.id]!.speed,accuracy:0.001,"\(family) jump")
            }
        }
    }

    func testOppositeFlowsAndRunwayReservations() throws {
        var queued = false
        for family in AirportPlan.Family.allCases {
            let field = AirportPlan(center:.zero,elevation:0,yaw:1,seed:1847,family:family)
            let site = Airfield(field).assemble()
            let runways = field.runways
            for west in [false,true] {
                let bank = AirportTraffic(plan:field,network:site.network,model:site.model,reverse:west)
                let label = "\(family) west \(west)"
                let turns = bank.flights
                XCTAssertGreaterThanOrEqual(turns.count,3,label)
                XCTAssertEqual(Set(turns.map(\.stand)).count,turns.count,label)
                var previousLanding = -1000, previousDeparture = -1000
                for (index,f) in turns.enumerated() {
                    let lift = try XCTUnwrap(f.frames.firstIndex { $0.phase == .climb })
                    let land = try XCTUnwrap(f.frames.firstIndex { $0.phase == .landing })
                    let hold = try XCTUnwrap(f.frames.first { $0.phase == .holdShort })
                    let roll = try XCTUnwrap(f.frames.firstIndex { $0.phase == .lineUp })
                    let outbound = runways[f.outbound]
                    XCTAssertEqual(hold.point.y-outbound.z,123,accuracy:0.01,label)
                    XCTAssertEqual(cos(f.frames[land].yaw),west ? -1:1,accuracy:0.001,label)
                    XCTAssertEqual(cos(f.frames[lift].yaw),west ? -1:1,accuracy:0.001,label)
                    XCTAssertGreaterThanOrEqual(f.start+land-previousLanding,232,label)
                    XCTAssertGreaterThanOrEqual(f.start+roll-previousDeparture,192,label)
                    previousLanding = f.start+land
                    previousDeparture = f.start+roll
                    if f.frames.filter({ $0.phase == .queue }).count > 8 { queued = true }
                    // Check every pair, including a moving jet crossing the
                    // departure strip during another jet's landing rollout.
                    for (other,g) in turns.enumerated() where other != index {
                        let first = max(f.start,g.start), end = min(f.start+f.frames.count,g.start+g.frames.count)
                        guard first < end else { continue }
                        var smallest = Double.infinity
                        for tick in first..<end {
                            let i = tick-f.start
                            let p = f.frames[i], q = g.frames[tick-g.start]
                            if abs(p.height-q.height)<80 {
                                let required = max(p.height,q.height)>5 ? 240.0:96
                                smallest = min(smallest,simd_distance(p.point,q.point)-required)
                            }
                            if q.height<6 {
                                let arriving = i>=land-148 && i<=land
                                let departing = i>=roll && i<lift+88
                                if arriving || departing || p.phase == .landing {
                                    let r = departing ? outbound:runways[f.inbound]
                                    if abs(q.point.x-r.x)<r.length/2+56 && abs(q.point.y-r.z)<122 {
                                        return XCTFail("\(label) runway incursion at tick \(tick)")
                                    }
                                }
                            }
                        }
                        XCTAssertGreaterThanOrEqual(smallest,0,label)
                    }
                }
            }
        }
        XCTAssertTrue(queued)
    }

    func testAircraftAreHiddenBetweenClimbAndNextApproach() throws {
        let t = Directory.Track(mesh:"airliner",tint:0,offset:0,count:300,w:1,h:1,d:1,period:900,flightStart:-127)
        XCTAssertEqual(t.playback(0)?.time,254)
        XCTAssertNil(t.playback(23))
        XCTAssertNil(t.playback(772))
        XCTAssertEqual(t.playback(773)?.time,0)
        XCTAssertEqual(t.playback(-127)?.time,0)
    }
}
