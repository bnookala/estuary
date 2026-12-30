import XCTest
import simd
@testable import EstuaryKit

final class AirportTrafficTests: XCTestCase {
    func testPierPushbackClearsTerminalBeforeTheLaneTurns() throws {
        let field = try XCTUnwrap(EstuaryAirport.example(seed:1847,family:"piers"))
        let bank = try XCTUnwrap(field.scheduled(aircraft:["a21n"],reverse:false,gateRequests:[0:"G16"]))
        let flight = bank.flights[0].motion
        let release = try XCTUnwrap(flight.frames.first { $0.phase == .taxiOut })
        let tail = release.point-release.forward*(flight.plane.length-flight.plane.reference)
        XCTAssertLessThanOrEqual(release.point.y,309)
        XCTAssertGreaterThanOrEqual(368.5-tail.y,4)
    }

    func testReleaseFollowsTheOneWayLaneAndRespectsClosures() throws {
        let crescent = try XCTUnwrap(EstuaryAirport.example(seed:18,family:"crescent"))
        let bank = try XCTUnwrap(crescent.scheduled(aircraft:["a21n"],reverse:false,gateRequests:[0:"G9"]))
        let flight = bank.flights[0]
        let release = try XCTUnwrap(flight.motion.frames.first { $0.phase == .taxiOut })
        // G9 is at the transition to an eastbound lane. The reversible
        // western exit would require starting out against apron traffic.
        XCTAssertGreaterThan(release.forward.x,0.7)
        let court = try XCTUnwrap(EstuaryAirport.example(seed:1847,family:"courtyard"))
        // J lies behind the stand entry on Q and is needed for the tug.
        XCTAssertNotNil(court.scheduled(aircraft:["a20n"],reverse:false,gateRequests:[0:"G12"]))
        XCTAssertNil(court.scheduled(aircraft:["a20n"],reverse:false,closedTaxiways:["J"],gateRequests:[0:"G12"]))
    }

    func testArrivalCanPassAPushbackInTheSamePierCourt() throws {
        let plan=AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:.piers)
        let site=Airfield(plan).assemble(), net=site.network
        let planes=try ["a20n","b789","a21n"].map { try XCTUnwrap(AirportAircraft.types[$0]) }
        // Opposite sides of the centre court. The tug releases northbound
        // while the arriving aircraft passes it on the southbound lane.
        func gate(_ x:Double,_ z:Double) throws -> Int {
            try XCTUnwrap(net.stands.firstIndex { $0.isContact && simd_distance($0.entry,Point(x,z))<1 })
        }
        // At the slower tow speed the next arrival has already passed.
        // Leave one intervening slot and extend service so the third
        // arrival passes alongside the first tug in both wind directions.
        let requests=try [0:gate(50,136),2:gate(-50,plan.layout.piers[1].sideGate(3))]
        for reverse in [false,true] {
            let bank=AirportTraffic(plan:plan,network:net,model:site.model,reverse:reverse,
                                    manifest:planes,delays:[0:130],assignments:requests)
            let a=try XCTUnwrap(bank.flights.first { $0.stand == requests[0] })
            let b=try XCTUnwrap(bank.flights.first { $0.stand == requests[2] })
            var closest=Double.infinity
            for (index,p) in a.frames.enumerated() where p.phase == .pushback && p.forward.y < -0.99 {
                let tick=a.start+index-b.start
                guard b.frames.indices.contains(tick) else { continue }
                let q=b.frames[tick]
                if q.phase == .taxiIn && q.forward.y>0.99 {
                    closest=min(closest,simd_distance(p.point,q.point))
                }
            }
            XCTAssertEqual(closest,100,accuracy:0.1)
        }
    }

    func testPushbackReservesItsExitAgainstOncomingTaxiOnly() {
        func jet(_ x:Double,_ y:Double,_ yaw:Double,_ phase:AirportTraffic.Phase) -> AirportTraffic.Frame {
            .init(point:Point(x,y),height:0.5,yaw:yaw,phase:phase)
        }
        let exit=[jet(0,0,0,.pushback),jet(0,0,0,.taxiOut),jet(2,0,0,.taxiOut)]
        let inbound=jet(220,0,.pi,.taxiIn)
        var board=AirportTraffic.Reservations(strips:[])
        board.reserve(board.protected(exit),at:0)
        // The same approaching jet must be held during detach and at the
        // first forward samples, even beyond the ordinary 96 m buffer.
        for tick in 0...2 { XCTAssertFalse(board.free([inbound],from:tick)) }
        XCTAssertFalse(board.free([jet(220,0,.pi,.taxiOut)],from:0))
        XCTAssertFalse(board.free([jet(220,0,.pi,.pushback)],from:0))
        XCTAssertTrue(board.free([jet(-150,0,0,.taxiOut)],from:0)) // following
        XCTAssertTrue(board.free([jet(-150,0,.pi,.taxiIn)],from:0)) // receding
        XCTAssertTrue(board.free([jet(150,105,.pi,.taxiIn)],from:0)) // parallel lane
        XCTAssertTrue(board.free([jet(150,0,.pi/2,.taxiIn)],from:0)) // crossing
        XCTAssertTrue(board.free([jet(350,0,.pi,.taxiIn)],from:0)) // distant
        XCTAssertTrue(board.free([jet(150,0,.pi,.parked)],from:0))
        XCTAssertFalse(board.free([jet(-95,0,0,.taxiOut)],from:0))

        // Booking the arrival first delays the whole push, including the tug.
        var arrivalFirst=AirportTraffic.Reservations(strips:[])
        arrivalFirst.reserve(arrivalFirst.protected([inbound]),at:0)
        XCTAssertGreaterThan(arrivalFirst.firstSlot(arrivalFirst.protected(exit),from:0),0)
    }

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
