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

    private func check(_ plan:AirportPlan) throws {
        let site = Airfield(plan).assemble()
        let net = site.network
        let label = "\(plan.family) seed \(plan.seed), \(String(describing:plan.crossing))"
        try checkClearance(model:site.model,net:net,label:label)
        let schedule = AirportTraffic(plan:plan,network:net,model:site.model)
        XCTAssertGreaterThanOrEqual(schedule.flights.count,3,label)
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
        for (r,strip) in plan.runways.enumerated() {
            for reverse in [false,true] {
                let goal = strip.point(reverse ? strip.end-80:strip.start+80)
                for i in net.stands.indices {
                    let outbound = try XCTUnwrap(net.route(stand:i,runway:r,reverse:reverse,arriving:false),label)
                    let inbound = try XCTUnwrap(net.route(stand:i,runway:r,reverse:!reverse,arriving:true),label)
                    XCTAssertLessThan(simd_distance(outbound.last!,goal),0.01,label)
                    XCTAssertEqual(outbound.first, net.stands[i].entry)
                    XCTAssertTrue(outbound.elementsEqual(inbound.reversed()),label)
                    XCTAssertLessThanOrEqual(outbound.count,net.lanes.count+1)
                    for j in 1..<(outbound.count-1) {
                        let u = simd_normalize(outbound[j]-outbound[j-1])
                        let v = simd_normalize(outbound[j+1]-outbound[j])
                        XCTAssertGreaterThanOrEqual(simd_dot(u,v),-0.5001,"Hairpin at \(outbound[j]) on \(label)")
                    }
                }
                let route = net.routeNames(stand:0,runway:r,reverse:reverse,arriving:false)
                let back = net.routeNames(stand:0,runway:r,reverse:!reverse,arriving:true)
                XCTAssertFalse(route.isEmpty)
                XCTAssertTrue(route.allSatisfy(names.contains))
                XCTAssertTrue(route.elementsEqual(back.reversed()))
                XCTAssertTrue(zip(route,route.dropFirst()).allSatisfy(!=))
            }
        }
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
