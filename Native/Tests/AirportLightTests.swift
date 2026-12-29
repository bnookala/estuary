import XCTest
import simd
@testable import EstuaryKit

final class AirportLightTests: XCTestCase {
    func testBothApproachesHaveReciprocalLights() {
        for family in [AirportPlan.Family.regional,.satellites,.rotunda,.courtyard,.necklace,.delta] {
            let plan = AirportPlan(center:Point(210,-310),elevation:21,yaw:0.78,seed:1847,family:family)
            Self.checkRunwayLights(plan,plan.model())
        }
    }

    static func checkRunwayLights(_ plan:AirportPlan,_ model:SiteModel) {
        let parts = model.parts.filter { $0.kind == 67 }
        for strip in plan.runways {
            for sign in [-1.0,1] {
                let end = strip.point(sign>0 ? strip.start:strip.end)
                let axis = strip.axis*sign
                let label = "\(plan.family) \(plan.seed) \(plan.designator(strip,reverse:sign<0))"
                let threshold = parts.filter {
                    $0.color == 0x24ff91 && $0.height == 2 &&
                        abs(simd_dot($0.position-end,axis)) < 0.01 &&
                        simd_distance($0.position,end) < strip.width
                }
                // A pilot on final sees green. On the strip itself the
                // reciprocal face of the very same fixture shows red.
                XCTAssertGreaterThanOrEqual(threshold.count,Int(strip.width/3),label)
                XCTAssertTrue(threshold.allSatisfy { simd_dot($0.axis,axis)>0.999 },label)
                let centre = parts.filter {
                    let d = $0.position-end
                    return $0.color == 0xfff4d5 && abs(simd_dot(d,strip.normal)) < 0.001 &&
                        (1...300).contains(simd_dot(d,axis))
                }
                XCTAssertFalse(centre.isEmpty,label)
                XCTAssertTrue(centre.allSatisfy {
                    $0.height == 2 && $0.width<=0.12 && simd_dot($0.axis,axis)>0.999
                },label)
                XCTAssertTrue(parts.contains {
                    abs(simd_dot($0.position-end,strip.normal)) < 3 &&
                        (-180 ... -25).contains(simd_dot($0.position-end,axis))
                },label)
                XCTAssertTrue(parts.contains {
                    let d = $0.position-end
                    return $0.height == 3 && simd_distance($0.position,end)<610 &&
                        abs(abs(simd_dot(d,strip.normal))-strip.width/2-1.8)<0.01
                },label)
            }
        }
    }

    func testTaxiwayCentreAndEdgeLightingFollowTheNetwork() {
        for family in [AirportPlan.Family.regional,.starfish,.orchard] {
            let works = family.largeSite ? AirportReclamation(bridgeLength:4200):nil
            let plan = AirportPlan(center:.zero,elevation:9,yaw:0,seed:1847,family:family,reclamation:works)
            let site = Airfield(plan).assemble()
            Self.checkTaxiwayLights(plan,site.model,site.network)
        }
    }

    static func checkTaxiwayLights(_ plan:AirportPlan,_ model:SiteModel,_ network:AirportNetwork) {
        let lights = model.parts.filter { $0.kind == 67 }
        let rows = lights.filter { $0.color == 0x24ff91 && $0.height == 1 || $0.color == 0xffb622 }
        let blue = lights.filter { $0.color == 0x238aff }
        XCTAssertGreaterThan(blue.count,100)
        XCTAssertTrue(blue.allSatisfy { $0.width<=0.18 })
        XCTAssertTrue(rows.allSatisfy { $0.width<=0.12 })
        XCTAssertTrue(rows.contains { $0.color == 0xffb622 })
        let strips = plan.runways
        let wide = model.parts.filter { $0.mesh=="surface" && $0.color==0x626564 && $0.depth>25 }
        XCTAssertFalse(wide.isEmpty)
        var lit = false
        for link in wide {
            let axis = link.axis, normal = Point(-axis.y,axis.x)
            for light in blue {
                let v = light.position-link.position
                if abs(simd_dot(v,axis))>link.width/2 { continue }
                let side = abs(simd_dot(v,normal))-link.depth/2
                XCTAssertGreaterThan(side,0,"Blue edge lamp on a heavy lane at \(light.position)")
                if abs(side-2)<0.01 { lit = true }
            }
        }
        XCTAssertTrue(lit,"Missing shoulder lamps on heavy links for \(plan.family) \(plan.seed)")
        for stand in network.stands where stand.isContact {
            let count = max(1,Int(ceil(simd_distance(stand.nose,stand.entry)/15)))
            for i in 1..<count {
                let p = stand.nose+(stand.entry-stand.nose)*(Double(i)/Double(count))
                XCTAssertTrue(rows.contains { simd_distance($0.position,p)<7 },"Unlit lead-in at \(p)")
            }
        }
        for lane in network.lanes where simd_distance(lane.a,lane.b)>100 {
            let mid = (lane.a+lane.b)/2
            if strips.contains(where:{ strip in
                let v = mid-Point(strip.x,strip.z)
                return abs(simd_dot(v,strip.normal)) < strip.width/2+15 &&
                    abs(simd_dot(v,strip.axis)) < strip.length/2+15
            }) { continue }
            XCTAssertTrue(rows.contains { simd_distance($0.position,mid)<15 },
                          "Unlit taxiway \(lane.name) at \(mid) in \(plan.family) \(plan.seed)")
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
