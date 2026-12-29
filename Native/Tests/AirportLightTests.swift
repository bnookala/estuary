import XCTest
import simd
@testable import EstuaryKit

final class AirportLightTests: XCTestCase {
    func testBothApproachesHaveReciprocalLights() {
        for family in [AirportPlan.Family.regional,.satellites,.rotunda,.courtyard,.necklace,.delta] {
            let plan = AirportPlan(center:Point(210,-310),elevation:21,yaw:0.78,seed:1847,family:family)
            let parts = plan.model().parts.filter { $0.kind == 67 }
            for strip in plan.runways {
                for sign in [-1.0,1] {
                    let end = strip.point(sign>0 ? strip.start:strip.end)
                    let axis = strip.axis*sign
                    let threshold = parts.filter {
                        $0.color == 0x24ff91 && $0.height == 2 &&
                            abs(simd_dot($0.position-end,axis)) < 0.01 &&
                            simd_distance($0.position,end) < strip.width
                    }
                    // A pilot on final sees green. On the strip itself the
                    // reciprocal face of the very same fixture shows red.
                    XCTAssertGreaterThanOrEqual(threshold.count,Int(strip.width/3))
                    XCTAssertTrue(threshold.allSatisfy { simd_dot($0.axis,axis)>0.999 })
                    let centre = parts.filter {
                        let d = $0.position-end
                        return $0.color == 0xfff4d5 && abs(simd_dot(d,strip.normal)) < 0.001 &&
                            (1...300).contains(simd_dot(d,axis))
                    }
                    XCTAssertFalse(centre.isEmpty)
                    XCTAssertTrue(centre.allSatisfy { $0.height == 2 && simd_dot($0.axis,axis)>0.999 })
                    XCTAssertTrue(parts.contains {
                        abs(simd_dot($0.position-end,strip.normal)) < 3 &&
                            (-180 ... -25).contains(simd_dot($0.position-end,axis))
                    })
                    XCTAssertTrue(parts.contains {
                        let d = $0.position-end
                        return $0.height == 3 && simd_distance($0.position,end)<610 &&
                            abs(abs(simd_dot(d,strip.normal))-strip.width/2-1.8)<0.01
                    })
                }
            }
        }
    }

    func testTaxiwayCentreAndEdgeLightingFollowTheNetwork() {
        for family in [AirportPlan.Family.regional,.starfish,.orchard] {
            let works = family.largeSite ? AirportReclamation(bridgeLength:4200):nil
            let plan = AirportPlan(center:.zero,elevation:9,yaw:0,seed:1847,family:family,reclamation:works)
            let site = Airfield(plan).assemble()
            let lights = site.model.parts.filter { $0.kind == 67 }
            let rows = lights.filter { $0.color == 0x24ff91 && $0.height == 1 || $0.color == 0xffb622 }
            let blue = lights.filter { $0.color == 0x238aff }
            XCTAssertGreaterThan(blue.count,100)
            XCTAssertTrue(rows.contains { $0.color == 0xffb622 })
            let strips = plan.runways
            for lane in site.network.lanes where simd_distance(lane.a,lane.b)>100 {
                let mid = (lane.a+lane.b)/2
                if strips.contains(where:{ strip in
                    let v = mid-Point(strip.x,strip.z)
                    return abs(simd_dot(v,strip.normal)) < strip.width/2+15 &&
                        abs(simd_dot(v,strip.axis)) < strip.length/2+15
                }) { continue }
                XCTAssertTrue(rows.contains { simd_distance($0.position,mid)<15 },
                              "Unlit taxiway \(lane.name) at \(mid) in \(family)")
            }
            if let shore = plan.shoreline {
                let bridges = shore.crossings
                for light in lights {
                    let p = light.position
                    let onBridge = bridges.contains { abs(p.x-$0.x)<$0.width/2 && p.y >= $0.start && p.y <= $0.end }
                    XCTAssertTrue(onBridge || shore.signedDistance(p) <= 0,"Lamp beyond quay at \(p)")
                }
            }
        }
    }
}
