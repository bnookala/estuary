import XCTest
import simd
@testable import EstuaryKit

final class AirportHeavyTests: XCTestCase {
    // Use the largest measured dimension of every aircraft in each class.
    // The mesh audit then checks the full hull, including bends and traffic.
    func testTwoHeavyDocksAndIndependentThroughLanes() throws {
        for family in AirportPlan.Family.allCases {
            let project = family.largeSite ? AirportReclamation(bridgeLength:4300) : nil
            let plan = AirportPlan(center:Point(91,143),elevation:9,yaw:0.84,seed:1847,
                                   family:family,reclamation:project)
            let site = Airfield(plan).assemble()
            let label = String(describing:family)
            let contacts = site.network.stands.filter(\.isContact)
            let wide = contacts.filter(\.isSatellite)
            XCTAssertEqual(contacts.filter { $0.isHeavy && !$0.isSatellite }.count,2,label)
            XCTAssertEqual(wide.count,2,label)
            XCTAssertEqual(contacts.count,plan.layout.primaryStands+2,label)
            XCTAssertFalse(site.network.stands.contains { $0.isHeavy && !$0.isContact },label)
            let planes = site.model.parts.filter { $0.mesh == "airliner" }
            for p in planes {
                let nose = p.position+p.axis*(18.85*p.width)
                XCTAssertTrue(site.network.stands.contains {
                    !$0.isHeavy && simd_distance($0.nose,nose)<0.02 && simd_dot($0.outward,p.axis) < -0.999
                },"\(label) unsurveyed static nose at \(nose)")
            }
            let parts = site.model.parts
            let docks = parts.filter { $0.mesh == "drum" && $0.width == 4.6 }
            let boxes = parts.filter { $0.mesh == "surface" && $0.depth == 0.68 && $0.color == 0xb95035 }
            let lanes = site.network.lanes
            for (heavy,satellite) in [(true,true),(true,false),(false,false)] {
                let width = heavy ? (satellite && family.largeSite ? 90.0:81.2):44.66
                let fleet = AirportAircraft.fleet.filter { $0.fits(heavy:heavy,width:width) }
                let length = try XCTUnwrap(fleet.map(\.length).max())
                let halfSpan = try XCTUnwrap(fleet.map(\.span).max())/2
                let jet = try XCTUnwrap(fleet.first { $0.id == (heavy ? "b779":"a20n") })
                for stand in contacts where stand.isHeavy == heavy && stand.isSatellite == satellite {
                    let nose = stand.nose, axis = stand.outward
                    let dock = nose+axis*jet.door.x+stand.port*jet.door.z
                    XCTAssertTrue(docks.contains { simd_distance($0.position,dock)<0.01 && $0.apronActor },label)
                    for side in [-1.0,1] {
                        let offset = side*width/2
                        XCTAssertGreaterThan(abs(offset),halfSpan+4,label)
                        let origin = nose+stand.port*offset
                        XCTAssertTrue(boxes.contains {
                            $0.width>length && simd_distance($0.position-$0.axis*(($0.width-0.1)/2),origin)<0.02
                        },"\(label) missing stand box at \(origin)")
                    }
                    let tail = nose+axis*length
                    XCTAssertGreaterThanOrEqual(try XCTUnwrap(lanes.map { distance(tail,$0) }.min()),
                                                halfSpan+4,"\(label) through traffic at \(nose)")
                    // The dedicated apron also guarantees a straight 140 m tug lane.
                    guard satellite else { continue }
                    XCTAssertGreaterThan(simd_distance(nose,stand.entry),3*length,label)
                    for other in contacts where other.nose != nose {
                        XCTAssertGreaterThan(simd_distance(nose,other.nose),halfSpan*2+8,label)
                    }
                    // The straight lane must continue beyond the outer gates
                    // to accommodate a tug turning the 777 in either direction.
                    for offset in stride(from:-70.0,through:70,by:5) {
                        let p = stand.entry + stand.port*offset
                        XCTAssertTrue(plan.contains(plan.world(p),margin:-40),label)
                        XCTAssertTrue(lanes.contains { distance(p,$0)<0.02 },label)
                        XCTAssertTrue(parts.contains {
                            $0.mesh == "surface" && $0.depth >= 36 && $0.color == 0x626564 &&
                            abs(simd_dot($0.axis,stand.port)) > 0.999 &&
                            abs(simd_dot($0.position-p,$0.axis)) < $0.width/2 &&
                            abs(simd_dot($0.position-p,axis)) < 0.02
                        },"\(label) heavy taxiway pavement at \(p)")
                    }
                }
            }
        }
    }

    private func distance(_ p:Point,_ lane:AirportNetwork.Lane) -> Double {
        let v = lane.b-lane.a
        let t = max(0,min(1,simd_dot(p-lane.a,v)/simd_length_squared(v)))
        return simd_distance(p,lane.a+v*t)
    }

    func testHostApronRetainsTheSurveyAndFixedBridgeBases() {
        for family in [AirportPlan.Family.regional,.starfish] {
            let plan = AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:family)
            let site = Airfield(plan).assemble()
            var model = site.model
            model.hostApron()
            XCTAssertFalse(model.parts.contains {
                $0.mesh == "airliner" || $0.mesh == "van" || $0.apronActor ||
                ($0.mesh == "drum" && $0.width == 4.6)
            })
            for (i,part) in model.parts.enumerated() {
                if let deck = part.platform {
                    XCTAssertLessThanOrEqual(deck,i)
                    XCTAssertEqual(model.parts[deck].platform,deck)
                }
            }
            let net = AirportNetwork(plan:plan,model:model)
            XCTAssertEqual(net.stands.map(\.nose),site.network.stands.map(\.nose))
            XCTAssertEqual(net.lanes.map(\.a),site.network.lanes.map(\.a))
            XCTAssertEqual(net.lanes.map(\.b),site.network.lanes.map(\.b))
            let bases = model.parts.filter { $0.mesh == "block" && $0.width == 5.4 && $0.depth == 5.4 }
            for stand in net.stands where stand.isContact {
                let origin = stand.nose-stand.outward*(stand.isHeavy ? 20:16)+stand.port*10
                XCTAssertTrue(bases.contains { simd_distance($0.position,origin)<0.01 })
            }
        }
    }
}
