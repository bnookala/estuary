import XCTest
import simd
@testable import EstuaryKit

final class AirportOperationsTests: XCTestCase {
    func testHeavyGateKeepsItsDirectionWhenTheNearEntranceCloses() throws {
        let plan=AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:.rotunda)
        let net=Airfield(plan).assemble().network
        let field=try XCTUnwrap(EstuaryAirport(plan:plan,origin:.zero,site:net))
        let gate=try XCTUnwrap(field.stands.first(where:{ $0.heavy && !$0.mainTerminal }))
        // Close the new junction opposite the first hangar. The original
        // entrance at the far end of maintenance must still reach the gate.
        let near=try XCTUnwrap(net.lanes.first {
            abs($0.a.x-1610)<1 && abs($0.b.x-1610)<1 &&
            min($0.a.y,$0.b.y) < -567 && max($0.a.y,$0.b.y) > -567
        })
        let row=field.lanes.filter { $0.oneWay && abs($0.a.y-485)<1 && abs($0.b.y-485)<1 }
        XCTAssertTrue(row.contains { $0.a == gate.entry })
        XCTAssertTrue(row.contains { $0.b == gate.entry })
        for closed in [false,true] {
            let bank=try XCTUnwrap(field.scheduled(aircraft:["b779"],reverse:false,
                closedTaxiways:closed ? [near.name]:[],gateRequests:[0:gate.id]))
            let flight=try XCTUnwrap(bank.flights.first)
            XCTAssertEqual(flight.gate,gate.id)
            let frames=flight.motion.frames
            let inbound=frames.filter { $0.phase == .taxiIn && $0.point.y > -625 }
            let east=try XCTUnwrap(inbound.map { $0.point.x }.max())
            XCTAssertEqual(east,closed ? 2070:1610,accuracy:2)
            let release=try XCTUnwrap(frames.first { $0.phase == .taxiOut })
            XCTAssertLessThan(release.forward.x,-0.99)
            XCTAssertTrue(inbound.contains { $0.forward.x < -0.99 && abs($0.point.y+485)<1 })
            XCTAssertFalse(closed && bank.lanes.contains { $0.name == near.name })
            XCTAssertTrue(bank.lanes.contains { $0.a == gate.entry && $0.oneWay && $0.b.x < $0.a.x })
        }
    }

    func testServiceParkingCannotReplaceAPassengerGate() throws {
        for family in AirportPlan.Family.allCases {
            let airport = try XCTUnwrap(EstuaryAirport.example(seed:1847,family:String(describing:family)))
            let closed = Set(airport.stands.filter(\.contact).map(\.id))
            let remote = try XCTUnwrap(airport.stands.first { !$0.contact })
            for type in ["a20n","b779","a388"] {
                let plane = try XCTUnwrap(AirportAircraft.types[type])
                XCTAssertFalse(remote.accepts(plane))
                XCTAssertNil(airport.scheduled(aircraft:[type],gateRequests:[0:remote.id]))
                XCTAssertNil(airport.scheduled(aircraft:[type],closedGates:closed))
            }
        }
    }

    func testDispatchIsAtomicAndHonoursExclusions() throws {
        let a=try XCTUnwrap(EstuaryAirport.example(seed:1847,family:"satellites"))
        let heavy=a.stands.filter { $0.heavy && !$0.mainTerminal }.map(\.id)
        let primary=a.stands.filter { $0.heavy && $0.mainTerminal }.map(\.id)
        let small=try XCTUnwrap(a.stands.first { $0.contact && !$0.heavy })
        XCTAssertEqual(heavy.count,2)
        XCTAssertTrue(a.lanes.contains { $0.width==36 })
        XCTAssertNil(a.scheduled(aircraft:["b779"],gateRequests:[0:small.id]))
        XCTAssertNil(a.scheduled(aircraft:["a20n"],gateRequests:[0:heavy[0]]))
        XCTAssertEqual(primary.count,2)
        XCTAssertNil(a.scheduled(aircraft:Array(repeating:"b779",count:primary.count+heavy.count+1)))
        XCTAssertNil(a.scheduled(aircraft:["missing"]))
        XCTAssertNil(a.scheduled(aircraft:["b779"],serviceDelays:[0:.nan]))
        XCTAssertNil(a.scheduled(aircraft:["b779"],closedTaxiways:Set(a.lanes.map(\.name))))
        XCTAssertNil(a.scheduled(aircraft:["b779"],closedRunways:Set(a.runways.flatMap(\.names))))
        let b=try XCTUnwrap(a.scheduled(aircraft:["b779","b748"],gateRequests:[0:heavy[1],1:heavy[0]]))
        XCTAssertEqual(b.flights.map(\.gate),heavy.reversed())
        let c=try XCTUnwrap(a.scheduled(aircraft:["b779"],closedGates:Set(primary+[heavy[0]])))
        XCTAssertEqual(c.flights.first?.gate,heavy[1])
        let previous=try XCTUnwrap(a.flights.first)
        XCTAssertTrue(primary.contains(previous.gate))
        let other=try XCTUnwrap(a.scheduled(aircraft:["b779"],closedGates:[previous.gate]))
        XCTAssertTrue(primary.contains(other.flights[0].gate))
        XCTAssertNotEqual(other.flights[0].gate,previous.gate)
        let reserved=try XCTUnwrap(a.scheduled(aircraft:["b779","b77w"],gateRequests:[1:previous.gate]))
        XCTAssertEqual(reserved.flights[1].gate,previous.gate)
        XCTAssertEqual(reserved.flights[0].gate,other.flights[0].gate)
        let blocked=try XCTUnwrap(a.runways.first { $0.names.contains(previous.arrival) })
        let d=try XCTUnwrap(a.scheduled(aircraft:["b779"],closedRunways:[previous.arrival]))
        XCTAssertFalse(blocked.names.contains(d.flights[0].arrival))
        XCTAssertFalse(blocked.names.contains(d.flights[0].departure))
        // A closure can force a new path from the same gate. The original
        // immutable bank remains usable by a player that is already running.
        let names=Set(previous.inbound.map(\.from)+previous.outbound.map(\.to))
        let alternate=names.sorted().compactMap { name -> EstuaryAirport? in
            guard let bank=a.scheduled(aircraft:["b779"],closedTaxiways:[name],gateRequests:[0:previous.gate]) else { return nil }
            XCTAssertFalse(bank.lanes.contains { $0.name==name })
            XCTAssertFalse((bank.flights[0].inbound+bank.flights[0].outbound).contains { $0.from==name || $0.to==name })
            return bank
        }
        XCTAssertFalse(alternate.isEmpty)
        XCTAssertEqual(a.flights.count,4)
    }

    func testSuperjumboNeedsWideBayAndCompleteRoute() throws {
        let compact=try XCTUnwrap(EstuaryAirport.example(seed:1847,family:"regional"))
        // The original compact 81.2 m satellite remains usable. A
        // main gate with the same width may have a different hold approach.
        let gate=try XCTUnwrap(compact.stands.first { $0.heavy && !$0.mainTerminal })
        let terminal=try XCTUnwrap(compact.scheduled(aircraft:["b779"]))
        let assigned=terminal.flights[0].gate
        XCTAssertTrue(compact.stands.contains { $0.mainTerminal && $0.id==assigned })
        XCTAssertNotNil(compact.scheduled(aircraft:["b779"],gateRequests:[0:assigned]))
        XCTAssertNil(compact.scheduled(aircraft:["a388"],gateRequests:[0:assigned]))
        XCTAssertEqual(gate.width,81.2)
        XCTAssertNotNil(compact.scheduled(aircraft:["b779"],gateRequests:[0:gate.id]))
        XCTAssertNil(compact.scheduled(aircraft:["a388"]))
        XCTAssertNil(compact.scheduled(aircraft:["a388"],gateRequests:[0:gate.id]))
        let field=try XCTUnwrap(EstuaryAirport.example(seed:1847,family:"midfieldCore"))
        let big=field.stands.filter { $0.heavy && !$0.mainTerminal }
        for bay in field.stands where bay.mainTerminal && bay.heavy {
            XCTAssertNil(field.scheduled(aircraft:["a388"],gateRequests:[0:bay.id]))
        }
        XCTAssertEqual(big.map(\.width),[90,90])
        XCTAssertNil(field.scheduled(aircraft:["a388"],closedGates:Set(big.map(\.id))))
        XCTAssertNil(field.scheduled(aircraft:["a388"],closedTaxiways:Set(field.lanes.map(\.name))))
        for reverse in [false,true] {
            let bank=try XCTUnwrap(field.scheduled(aircraft:["a388","b779"],reverse:reverse))
            let f=bank.flights[0]
            XCTAssertEqual(f.aircraft,"a388")
            XCTAssertEqual(f.motion.plane.wheels.count,11)
            XCTAssertEqual(f.motion.plane.touchdown,66) // Window Seat approach minus 5 m/s
            let tow=try XCTUnwrap(f.sample(at:f.time("pushback")!+1))
            XCTAssertTrue(tow.crew.contains { $0.model=="heavy" })
            XCTAssertEqual(tow.mainSteering,0)
            let jet=bank.flights[1]
            XCTAssertGreaterThanOrEqual(jet.time("extendTips")!,jet.time("holdShort")!)
            XCTAssertEqual(jet.time("lineUp")!-jet.time("extendTips")!,20)
            XCTAssertGreaterThan(jet.time("runwayVacated")!,jet.time("taxiIn")!)
        }
    }

    func testObstacleInUnfoldingEnvelopePreventsLineUp() throws {
        let plan=AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:.regional)
        let network=Airfield(plan).assemble().network
        let aircraft=try XCTUnwrap(AirportAircraft.types["b779"])
        let bank=try XCTUnwrap(EstuaryAirport(plan:plan,origin:.zero,site:network,types:[aircraft]))
        let hold=try XCTUnwrap(bank.flights[0].motion.frames.first { $0.phase == .holdShort })
        // An obstruction below the folded tip, in the deployed tip's path.
        let tip=hold.point-hold.forward*13+Point(hold.forward.y,-hold.forward.x)*35
        let obstructed=Airfield(plan)
        obstructed.box(tip,0,1,9,1,0)
        let site=obstructed.assemble()
        XCTAssertTrue(site.network.obstacles.contains { $0.position == tip })
        XCTAssertNil(EstuaryAirport(plan:plan,origin:.zero,site:site.network,types:[aircraft]))
    }

    func testShortRunwayDoesNotCompressTheRoll() throws {
        for profile in AirportAircraft.fleet {
            let roll=try XCTUnwrap(AirportAircraft.rolls[profile.id])
            XCTAssertFalse(profile.canDepart(length:roll.length-1))
            XCTAssertTrue(profile.canDepart(length:2300))
        }
    }

    func testHoldsGoAroundAndResequence() throws {
        let a=try XCTUnwrap(EstuaryAirport.example(seed:1848,family:"midfieldCore"))
        let ids=["b779","a21n","b748"]
        let b=try XCTUnwrap(a.scheduled(aircraft:ids,serviceDelays:[0:82],holdDelays:[0:49],missedApproaches:[0]))
        let f=b.flights[0]
        let go=try XCTUnwrap(f.time("goAround")), rejoin=try XCTUnwrap(f.time("rejoin"))
        let land=try XCTUnwrap(f.time("landing"))
        XCTAssertGreaterThan(rejoin-go,300)
        XCTAssertEqual(land-rejoin,156)
        XCTAssertTrue(f.sample(at:go)!.clearance.contains("Go around"))
        XCTAssertGreaterThan(f.sample(at:go+30)!.height,f.sample(at:go)!.height)
        XCTAssertGreaterThanOrEqual(f.time("pushback")!-f.time("parked")!,172)
        XCTAssertGreaterThanOrEqual(f.time("lineUp")!-f.time("holdShort")!,61)
        for t in stride(from:go-0.5,through:rejoin,by:0.5) {
            XCTAssertEqual(f.sample(at:t)!.speed,70,accuracy:0.2)
        }
        let next=try XCTUnwrap(b.scheduled(aircraft:["b748","a21n"]))
        XCTAssertEqual(next.flights.map(\.aircraft),["b748","a21n"])
        XCTAssertNil(next.flights[0].time("goAround"))
    }

    func testWorldTransformAndSeekableRamp() throws {
        let p=AirportPlan(center:Point(-361,903),elevation:37,yaw:1.43,seed:4435,family:.starfish,
                          crossing:.parallel,reclamation:.init(bridgeLength:4000),magneticVariation:0.12)
        let origin=Point(12000,-84000)
        let base=try XCTUnwrap(EstuaryAirport(plan:p,origin:origin))
        let bank=try XCTUnwrap(base.scheduled(aircraft:["a20n","b779","b748"]))
        for f in bank.flights {
            let plane=f.motion.plane
            let stop=try XCTUnwrap(f.time("parked"))
            let dock=try XCTUnwrap(f.sample(at:stop+45))
            let tr=origin+p.world(f.stand.nose)
            let hdg=dock.heading*Double.pi/180
            let u=Point(sin(hdg),cos(hdg))
            XCTAssertLessThan(simd_distance(dock.point+plane.reference*u,Point(tr.x,-tr.y)),0.0001)
            let heights=try plane.wheels.map { wheel -> Double in
                let point=dock.point+u*(plane.reference-wheel.x)+Point(-u.y,u.x)*wheel.y
                return try XCTUnwrap(bank.pavementHeight(at:point))
            }
            XCTAssertEqual(dock.height,heights.max()!+0.02,accuracy:0.0001)
            XCTAssertFalse(bank.signs.isEmpty)
            XCTAssertFalse(bank.obstacles.isEmpty)
            XCTAssertEqual(dock.bridgeDoor.y,dock.height+plane.door.y,accuracy:0.0001)
            XCTAssertEqual(dock.bridge,1)
            let taxi=f.time("taxiOut")!
            XCTAssertTrue(f.sample(at:taxi-0.5)!.crew.isEmpty)
            XCTAssertLessThan(simd_distance(f.sample(at:taxi-18)!.point,f.sample(at:taxi)!.point),1e-8)
            XCTAssertEqual(f.sample(at:stop+45)!.point,dock.point)
            XCTAssertNil(f.sample(at:f.start-0.01))
            XCTAssertNil(f.sample(at:f.end+0.01))
            XCTAssertNil(f.sample(at:.nan))
        }
    }
}
