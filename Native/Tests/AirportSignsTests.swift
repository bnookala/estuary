import XCTest
import simd
@testable import EstuaryKit

final class AirportSignsTests: XCTestCase {
    func testParallelMagneticRunwayNumbersAndReciprocals() {
        let plan = AirportPlan(center:.zero,elevation:0,yaw:Double.pi+0.31,seed:1847,
                               family:.satellites,magneticVariation:0.31)
        let runways = plan.runways
        XCTAssertEqual(runways.map { plan.designator($0,reverse:false) },["27L","27C","27R"])
        XCTAssertEqual(runways.map { plan.designator($0,reverse:true) },["09R","09C","09L"])
        let strip = runways[0]
        for degree in -720...720 {
            let angle = Double(degree)*Double.pi/180
            let a = strip.number(yaw:angle,reverse:false)
            let b = strip.number(yaw:angle,reverse:true)
            XCTAssertEqual(abs(a-b),18)
            let nearest = ((degree+720+95)/10)%36
            XCTAssertEqual(a,nearest == 0 ? 36:nearest)
        }
        XCTAssertEqual(strip.number(yaw:0,reverse:false,magneticVariation:10*Double.pi/180),8)
        XCTAssertEqual(strip.number(yaw:0,reverse:false,magneticVariation:-10*Double.pi/180),10)
    }

    /// Twenty compact variants cover both runway cycles. Each large
    /// terminal is surveyed with all four runway plans inland and offshore.
    private var survey:[AirportPlan] {
        var plans = [AirportPlan]()
        for family in AirportPlan.Family.allCases {
            let layouts:[AirportPlan.CrossingLayout] = family.largeSite ? AirportPlan.CrossingLayout.allCases:[.parallel]
            for (index,crossing) in layouts.enumerated() {
                for variant in 0..<(family.largeSite ? 2:20) {
                    let island = family.largeSite && variant == 1
                    let seed = UInt32(family.largeSite ? 1847+2*index+variant:variant)
                    plans.append(AirportPlan(center:Point(-300,900),elevation:island ? 9:0,yaw:0.15,seed:seed,
                                             family:family,crossing:crossing,
                                             reclamation:island ? AirportReclamation(bridgeLength:4200):nil,
                                             magneticVariation:-0.09))
                }
            }
        }
        return plans
    }

    func testEveryTaxiwayAndRunwayEndHasASign() throws {
        let plans = survey
        XCTAssertEqual(plans.count,168)
        for plan in plans {
            let family = plan.family, crossing = plan.crossing ?? .parallel
            let label = "\(family) \(crossing) seed \(plan.seed)"
            let site = Airfield(plan).assemble(), network = site.network
            let signs = AirportSign.layout(plan:plan,network:network,model:site.model)
            checkAllApproaches(network,signs,label)
            let holds = RunwayHold.positions(plan:plan,network:network)
            try checkOperations(plan,network,holds,label)
            AirportLightTests.checkRunwayLights(plan,site.model)
            AirportLightTests.checkTaxiwayLights(plan,site.model,network)
            let lines = site.model.parts.filter {
                $0.mesh=="surface" && $0.color==0xffc548 && $0.depth==0.305
            }
            XCTAssertEqual(lines.filter { $0.width > 20 }.count,2*holds.count)
            XCTAssertEqual(lines.filter { $0.width < 2 }.count,22*holds.count)
            let boards = signs.filter { sign in sign.panels.contains { if case .hold = $0 { return true }; return false } }
            XCTAssertEqual(boards.count,holds.count,"\(family) \(crossing)")
            for (i,bar) in holds.enumerated() {
                XCTAssertTrue(boards.contains {
                    $0.panels == [.location(bar.taxiway),.hold(bar.runway)] &&
                    simd_dot($0.forward,bar.forward)>0.999 &&
                    abs(simd_dot($0.center-bar.center,bar.forward))<0.01 &&
                    simd_distance($0.center,bar.center)<40
                },"\(family) \(crossing) \(bar.taxiway) \(bar.runway)")
                XCTAssertFalse(holds.prefix(i).contains { simd_distance($0.center,bar.center)<24 })
            }
            let labels = signs.flatMap(\.panels)
            let names = Set(network.lanes.map(\.name))
            let missing = names.filter { !labels.contains(.location($0)) }
            XCTAssertTrue(missing.isEmpty,"\(family) \(crossing) missing \(missing.sorted())")
            XCTAssertTrue(labels.contains { if case .direction = $0 { return true }; return false })
            XCTAssertTrue(site.model.parts.contains { $0.mesh == "signStroke" && $0.kind == 68 })
            for strip in plan.runways {
                for reverse in [false,true] {
                    let id = plan.designator(strip,reverse:reverse)
                    let dir = strip.axis*(reverse ? -1.0:1.0)
                    let stop = strip.point(reverse ? strip.end-80:strip.start+80,offset:75)
                    XCTAssertTrue(holds.contains {
                        simd_distance($0.center,stop)<2 && simd_dot($0.forward,strip.normal)<(-0.99)
                    },"No stop line at \(family) \(crossing) \(id) \(stop)")
                    XCTAssertTrue(signs.contains {
                        $0.panels == [.location(id)] && simd_dot($0.forward,dir)>0.999
                    },"\(family) \(crossing) \(id)")
                }
                let a = plan.designator(strip,reverse:false), b = plan.designator(strip,reverse:true)
                let numbers = try [a,b].map { try XCTUnwrap(Int($0.prefix(2))) }
                XCTAssertEqual(abs(numbers[0]-numbers[1]),18,label)
                XCTAssertTrue(labels.contains(.hold(a+"-"+b)) || labels.contains(.hold(b+"-"+a)),
                              "\(family) \(crossing) \(a)–\(b)")
            }
            let strips = plan.runways
            for sign in signs {
                XCTAssertTrue(plan.contains(plan.world(sign.center),margin: -sign.width/2))
                XCTAssertFalse(strips.contains { $0.inMovementArea(sign.center,margin:sign.width/2) })
                for panel in sign.panels {
                    if case .direction(let id) = panel {
                        XCTAssertTrue(names.contains(id.trimmingCharacters(in:CharacterSet(charactersIn:"<>"))))
                    }
                }
            }
        }
    }

    /// Project each stopped aircraft's heading onto its own runway entry bar.
    private func checkOperations(_ plan:AirportPlan,_ net:AirportNetwork,
                                 _ bars:[RunwayHold],_ label:String) throws {
        let airport = try XCTUnwrap(EstuaryAirport(plan:plan,origin:.zero,site:net),label)
        for service in airport.flights {
            let flight = service.motion
            let h = try XCTUnwrap(flight.frames.first { $0.phase == .holdShort },label)
            let strip = plan.runways[flight.outbound]
            let reverse = service.departure == plan.designator(strip,reverse:true)
            let target = strip.point(reverse ? strip.end-80:strip.start+80,offset:75)
            let bar = try XCTUnwrap(bars.first { simd_distance($0.center,target)<1 },label)
            let u = Point(cos(h.yaw),sin(h.yaw)), d = bar.center-h.point
            let distance = simd_dot(d,bar.forward)/simd_dot(u,bar.forward)
            XCTAssertGreaterThan(simd_dot(u,bar.forward),0.95,label)
            XCTAssertLessThan(abs(simd_dot(d,Point(-u.y,u.x))),12.5,label)
            XCTAssertEqual(simd_dot(d,u),distance,accuracy:2,label)
            XCTAssertGreaterThan(distance,flight.plane.reference,label)
            for arriving in [true,false] {
                let steps = arriving ? service.inbound:service.outbound
                let expected = net.routeNames(stand:flight.stand,runway:arriving ? flight.inbound:flight.outbound,
                                              reverse:reverse,arriving:arriving)
                let start = try XCTUnwrap(service.events[arriving ? "taxiIn":"taxiOut"])
                let end = try XCTUnwrap(service.events[arriving ? "parked":"takeoff"])
                let changes = (start..<end).filter { $0 == start || service.guidance[$0] != service.guidance[$0-1] }
                XCTAssertEqual(changes.map { service.guidance[$0] },expected,label)
                XCTAssertEqual(steps.map(\.to),Array(expected.dropFirst()),label)
                for (index,step) in zip(changes.dropFirst(),steps) {
                    let pose = try XCTUnwrap(service.sample(at:service.start+Double(index)/2))
                    XCTAssertEqual(pose.taxiway,step.to,label)
                    XCTAssertLessThan(simd_distance(step.point,pose.point),65,label)
                }
            }
        }
    }

    /// Test approaches independently of the selected flight bank. A sign at
    /// the far end of the same named taxiway cannot satisfy the check.
    private func checkAllApproaches(_ network:AirportNetwork,_ signs:[AirportSign],_ label:String) {
        var incident = [Point:[AirportNetwork.Lane]](), boards = [String:[AirportSign]]()
        for lane in network.lanes {
            incident[lane.a,default:[]].append(lane)
            incident[lane.b,default:[]].append(lane)
        }
        for sign in signs {
            for panel in sign.panels {
                if case .location(let name) = panel { boards[name,default:[]].append(sign) }
            }
        }
        for lane in network.lanes {
            for end in [lane.a,lane.b] where lane.permitsExit(at:end) {
                let u = simd_normalize(end==lane.b ? lane.b-lane.a:lane.a-lane.b)
                let right = Point(-u.y,u.x)
                for next in incident[end] ?? [] where next.name != lane.name && next.permitsEntry(at:end) {
                    let v = simd_normalize((next.a==end ? next.b:next.a)-end)
                    let side = simd_dot(v,right)
                    guard abs(side)>0.42 && simd_dot(u,v) >= -0.5001 else { continue }
                    let arrow = side<0 ? "<"+next.name:next.name+">"
                    let found = boards[lane.name]?.contains { sign in
                        let delta = end-sign.center
                        let ahead = simd_dot(delta,u)
                        return simd_dot(sign.forward,u)>0.99 && ahead>0 && ahead<=120.01 &&
                            abs(simd_dot(delta,right))<=40 && sign.panels.contains(.direction(arrow))
                    } ?? false
                    XCTAssertTrue(found,"\(label) no arrow from \(lane.name) to \(arrow) at \(end) heading \(u)")
                }
            }
        }
    }

    func testWidebodyStopsFacingThePaintedBarOnBothHeadings() throws {
        let plane = try XCTUnwrap(AirportAircraft.types["b779"])
        for crossing in AirportPlan.CrossingLayout.allCases {
            let plan = AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,
                                   family:.courtyard,crossing:crossing)
            let site = Airfield(plan).assemble()
            let bars = RunwayHold.positions(plan:plan,network:site.network)
            for reverse in [false,true] {
                let traffic = AirportTraffic(plan:plan,network:site.network,model:site.model,
                                              reverse:reverse,manifest:[plane])
                let flight = try XCTUnwrap(traffic.flights.first)
                let hold = try XCTUnwrap(flight.frames.first { $0.phase == .holdShort })
                let strip = plan.runways[flight.outbound]
                let target = strip.point(reverse ? strip.end-80:strip.start+80,offset:75)
                let bar = try XCTUnwrap(bars.first { simd_distance($0.center,target)<1 })
                let u = Point(cos(hold.yaw),sin(hold.yaw)), d = bar.center-hold.point
                let label = "\(crossing) \(bar.runway) \(bar.taxiway)"
                XCTAssertGreaterThan(simd_dot(u,bar.forward),0.99,label)
                XCTAssertLessThan(abs(simd_dot(d,Point(-u.y,u.x))),6,label)
                XCTAssertGreaterThan(simd_dot(d,bar.forward),plane.reference,label)
            }
        }
    }

    func testControllerReceivesNamedInstructionsInTravelOrder() throws {
        var left = 0, right = 0, straight = 0
        for family in AirportPlan.Family.allCases {
            let plan = AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:family)
            let net = Airfield(plan).assemble().network
            for stand in [0,net.stands.count/2,net.stands.count-1] {
                for i in plan.runways.indices {
                    for arriving in [false,true] {
                        let route = try XCTUnwrap(net.route(stand:stand,runway:i,reverse:false,arriving:arriving))
                        let names = net.routeNames(stand:stand,runway:i,reverse:false,arriving:arriving)
                        let steps = net.instructions(along:route)
                        XCTAssertEqual(steps.map(\.from),Array(names.dropLast()))
                        XCTAssertEqual(steps.map(\.to),Array(names.dropFirst()))
                        var previous = 0.0
                        for step in steps {
                            let index = try XCTUnwrap(route.firstIndex(of:step.point))
                            guard index>0,index+1<route.count else { return XCTFail("Instruction outside the route") }
                            let u = simd_normalize(step.point-route[index-1])
                            let v = simd_normalize(route[index+1]-step.point)
                            XCTAssertGreaterThan(simd_dot(u,step.forward),0.99)
                            XCTAssertGreaterThan(step.distance,previous)
                            previous = step.distance
                            let side = simd_dot(v,Point(-u.y,u.x))
                            switch step.direction {
                            case .left: left += 1; XCTAssertLessThan(side,-0.42)
                            case .right: right += 1; XCTAssertGreaterThan(side,0.42)
                            case .straight: straight += 1; XCTAssertLessThanOrEqual(abs(side),0.42)
                            }
                        }
                    }
                }
            }
        }
        XCTAssertGreaterThan(min(left,right,straight),0)
    }
}
