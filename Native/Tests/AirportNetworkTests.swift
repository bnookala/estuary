import XCTest
import simd
@testable import EstuaryKit

final class AirportNetworkTests: XCTestCase {
    // Keep all tests in the local airport frame. World yaw must only affect
    // sign numbers and the transform at emission time.
    func testEveryStandReachesBothEndsOfEveryStrip() throws {
        for family in AirportPlan.Family.allCases where family.largeSite {
            for (i,pattern) in AirportPlan.CrossingLayout.allCases.enumerated() {
                for offshore in [false,true] {
                    let project = offshore ? AirportReclamation(bridgeLength:4300):nil
                    let seed = UInt32(1847 + 2*i + (offshore ? 1:0))
                    let plan = AirportPlan(center:Point(350,900),elevation:9,yaw:-0.4,seed:seed,
                                           family:family,crossing:pattern,reclamation:project)
                    try check(plan)
                }
            }
        }
    }

    func testCompactRunwayOffsetsAndPierLengths() throws {
        // The two independent cycles for runway stagger and length repeat
        // after 20 seeds, including both seven- and nine-bay satellites.
        for family in AirportPlan.Family.allCases where !family.largeSite {
            for seed:UInt32 in 0..<20 {
                try check(AirportPlan(center:.zero,elevation:0,yaw:0,seed:seed,family:family))
            }
        }
    }

    // Intersect the extended gate lead-in with the actual directed network.
    // Measure to the first opposing lane, including curved concourses where
    // the return lane need not be parallel to the terminal wall.
    private func checkApron(_ stand:AirportNetwork.Stand,_ lanes:[AirportNetwork.Lane],_ label:String) throws {
        let depth = 20 + simd_distance(stand.nose,stand.entry)
        XCTAssertGreaterThanOrEqual(depth,170-0.01,label)
        var tracks = [(depth:Double,direction:Double)]()
        for lane in lanes where lane.oneWay {
            let a = lane.a-stand.entry, b = lane.b-stand.entry
            let near = simd_dot(a,stand.port), far = simd_dot(b,stand.port)
            let direction = simd_dot(simd_normalize(b-a),stand.port)
            guard abs(direction)>0.9, min(near,far)<=0.01, max(near,far) >= -0.01 else { continue }
            let point = a+(b-a)*(near/(near-far))
            tracks.append((simd_dot(point,stand.outward),direction))
        }
        let first = try XCTUnwrap(tracks.first { abs($0.depth)<0.01 },label)
        let opposing = tracks.filter { $0.depth>0.01 && $0.direction*first.direction<0 }
        let second = try XCTUnwrap(opposing.map(\.depth).min(),label)
        XCTAssertGreaterThanOrEqual(second,100-0.01,label)
    }

    private func check(_ plan:AirportPlan) throws {
        let site = Airfield(plan).assemble()
        let net = site.network
        let label = "\(plan.family) seed \(plan.seed), \(String(describing:plan.crossing))"
        try checkClearance(model:site.model,net:net,label:label)
        for stand in net.stands where stand.isHeavy && !stand.isSatellite {
            try checkApron(stand,net.lanes,label)
        }
        let schedule = AirportTraffic(plan:plan,network:net,model:site.model)
        XCTAssertGreaterThanOrEqual(schedule.flights.count,3,label)
        // Either runway flow must leave at least one main concourse
        // accessible to the 777-9 alongside other passenger traffic.
        let airport = try XCTUnwrap(EstuaryAirport(plan:plan,origin:.zero,site:net),label)
        for reverse in [false,true] {
            let bank = try XCTUnwrap(airport.scheduled(aircraft:["a20n","b779"],reverse:reverse),label)
            let flight = bank.flights[1]
            XCTAssertTrue(airport.stands.contains { $0.id == flight.gate && $0.mainTerminal },label)
        }
        if let shore = plan.shoreline {
            let bridges = shore.crossings
            for flight in schedule.flights {
                for f in flight.frames where f.phase != .final && f.phase != .climb {
                    let p = f.point
                    if bridges.contains(where:{ abs(p.x-$0.x)<$0.width/2 && p.y >= $0.start && p.y <= $0.end }) {
                        continue
                    }
                    if shore.signedDistance(p) > 0.01 {
                        return XCTFail("\(label) aircraft over water during \(f.phase) at \(p)")
                    }
                }
            }
        }
        XCTAssertEqual(net.stands.filter(\.isContact).count,plan.layout.contactStands,label)
        XCTAssertFalse(net.lanes.isEmpty)
        let names = Set(net.lanes.map(\.name))
        XCTAssertTrue(names.allSatisfy {
            !$0.isEmpty && $0.count <= 3 && !$0.contains(where:{ "IOX".contains($0) })
        })
        var exits = [Point:Set<Point>]()
        for lane in net.lanes {
            exits[lane.a,default:[]].insert(lane.b)
            if !lane.oneWay { exits[lane.b,default:[]].insert(lane.a) }
        }
        let directed = net.lanes.contains { $0.oneWay }
        var asymmetric = false
        for (r,strip) in plan.runways.enumerated() {
            for reverse in [false,true] {
                let goal = strip.point(reverse ? strip.end-80:strip.start+80)
                for i in net.stands.indices {
                    let outbound = try XCTUnwrap(net.route(stand:i,runway:r,reverse:reverse,arriving:false),label)
                    let inbound = try XCTUnwrap(net.route(stand:i,runway:r,reverse:!reverse,arriving:true),label)
                    XCTAssertLessThan(simd_distance(outbound.last!,goal),0.01,label)
                    XCTAssertEqual(outbound.first, net.stands[i].entry)
                    XCTAssertLessThan(simd_distance(inbound.first!,goal),0.01,label)
                    XCTAssertEqual(inbound.last,net.stands[i].entry)
                    if !outbound.elementsEqual(inbound.reversed()) { asymmetric = true }
                    for points in [outbound,inbound] {
                        XCTAssertLessThanOrEqual(points.count,net.lanes.count+1)
                        for (a,b) in zip(points,points.dropFirst()) {
                            guard exits[a]?.contains(b) == true else {
                                return XCTFail("Illegal traversal \(a) → \(b) on \(label)")
                            }
                        }
                        for j in 1..<(points.count-1) {
                            let u = simd_normalize(points[j]-points[j-1])
                            let v = simd_normalize(points[j+1]-points[j])
                            XCTAssertGreaterThanOrEqual(simd_dot(u,v),-0.5001,"Hairpin at \(points[j]) on \(label)")
                        }
                    }
                }
                let route = net.routeNames(stand:0,runway:r,reverse:reverse,arriving:false)
                let back = net.routeNames(stand:0,runway:r,reverse:!reverse,arriving:true)
                if !directed { XCTAssertTrue(route.elementsEqual(back.reversed())) }
                for steps in [route,back] {
                    XCTAssertFalse(steps.isEmpty)
                    XCTAssertTrue(steps.allSatisfy(names.contains))
                    XCTAssertTrue(zip(steps,steps.dropFirst()).allSatisfy(!=))
                }
            }
        }
        XCTAssertEqual(asymmetric,directed,label)
        if plan.family.largeSite { XCTAssertTrue(directed,label) }
    }

    // Every possible path uses these segments. Include the full envelope
    // of a passing jet and test each contact stand as if it were occupied.
    private func checkClearance(model:SiteModel,net:AirportNetwork,label:String) throws {
        let docks = model.parts.filter { $0.mesh == "drum" && $0.width == 4.6 }
        var parked = model.parts.filter { $0.mesh == "airliner" }.map { ($0.position,$0.width) }
        for stand in net.stands where stand.isContact {
            // The bridge height records stand size even without a jet.
            let bridge = try XCTUnwrap(docks.first { simd_distance($0.position,stand.nose) < 8 })
            let scale = bridge.height/6.6
            let axis = simd_normalize(stand.entry-stand.nose)
            parked.append((stand.nose+axis*(18.85*scale),scale))
        }
        var worst = Double.infinity, point = Point.zero, closest = Point.zero
        for lane in net.lanes {
            let v = lane.b-lane.a
            let inv = 1/simd_length_squared(v)
            let lo = simd_min(lane.a,lane.b)-90, hi = simd_max(lane.a,lane.b)+90
            for (p,scale) in parked {
                guard p.x>lo.x && p.y>lo.y && p.x<hi.x && p.y<hi.y else { continue }
                let t = max(0,min(1,simd_dot(p-lane.a,v)*inv))
                let q = lane.a+t*v
                let gap = simd_distance(p,q)-19.4*(1.12+scale)
                if gap<worst { worst = gap; point = p; closest = q }
            }
        }
        XCTAssertGreaterThanOrEqual(worst,3.99,"\(label) parked at \(point) vs lane at \(closest)")
    }
}
