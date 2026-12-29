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

    func testEveryTaxiwayAndRunwayEndHasASign() {
        for family in AirportPlan.Family.allCases {
            let layouts:[AirportPlan.CrossingLayout] = family.largeSite ? AirportPlan.CrossingLayout.allCases:[.parallel]
            for (index,crossing) in layouts.enumerated() {
                let island = family.largeSite && index%2==0
                let plan = AirportPlan(center:Point(-300,900),elevation:island ? 9:0,yaw:0.15,seed:1847+UInt32(index),
                                       family:family,crossing:crossing,
                                       reclamation:island ? AirportReclamation(bridgeLength:4200):nil,
                                       magneticVariation:-0.09)
                let site = Airfield(plan).assemble(), network = site.network
                let signs = AirportSign.layout(plan:plan,network:network,model:site.model)
                let holds = RunwayHold.positions(plan:plan,network:network)
                let lines = site.model.parts.filter {
                    $0.mesh=="surface" && $0.color==0xffc548 && $0.depth==0.305
                }
                XCTAssertEqual(lines.filter { $0.width > 20 }.count,2*holds.count)
                XCTAssertEqual(lines.filter { $0.width < 2 }.count,22*holds.count)
                let boards = signs.filter { sign in sign.panels.contains { if case .hold = $0 { return true }; return false } }
                XCTAssertEqual(boards.count,holds.count,"\(family) \(crossing)")
                for (i,bar) in holds.enumerated() {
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
    }
}
