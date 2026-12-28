import XCTest
@testable import EstuaryKit

final class MarineTerminalTests: XCTestCase {
    func testDeterministicPlotsAndMeshes() throws {
        let asset = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (kit,_) = try Directory.cruiseAssets(url:asset,seed:1847)
        for terminal in MarineTerminal.allCases {
            let design = terminal.model(seed:1847)
            XCTAssertEqual(design.parts,terminal.model(seed:1847).parts)
            XCTAssertNotEqual(design.parts,terminal.model(seed:0).parts)
            for seed: UInt32 in [0,1847,.max] {
                let site = terminal.model(seed:seed)
                for part in site.parts {
                    XCTAssertNotNil(kit.meshes[part.mesh])
                    XCTAssertGreaterThan(min(part.width,part.height,part.depth),0)
                    XCTAssertLessThanOrEqual(abs(part.position.x)+part.extent.x,site.width/2+0.001)
                    XCTAssertLessThanOrEqual(abs(part.position.y)+part.extent.y,site.depth/2+0.001)
                }
                // Hull vertices already use metres. Check full berth
                // envelopes, not the instance's dimensionless scales.
                let ships = site.parts.filter { ["liner","coaster"].contains($0.mesh) }
                XCTAssertEqual(ships.count,terminal.plan.berths.count)
                var limit = -site.width/2
                for (part,berth) in zip(ships,terminal.plan.berths) {
                    let hull = berth.ship
                    XCTAssertEqual(part.yaw,-.pi/2)
                    XCTAssertEqual(part.depth,hull.scale.z)
                    XCTAssertEqual(part.width,hull.scale.x)
                    XCTAssertGreaterThan(part.position.x-hull.length/2,limit+8)
                    limit = part.position.x+hull.length/2
                    XCTAssertLessThan(limit,site.width/2)
                    XCTAssertGreaterThan(part.position.y-hull.beam/2,-site.depth/2)
                    XCTAssertLessThan(part.position.y+hull.beam/2,terminal.plan.quay-2)
                }
            }
        }
    }

    func testContainerScaleAndFreightHandling() {
        for (site,booms,tracks) in [(MarineTerminal.feeder,2,0),(.intermodal,3,2),(.deepwater,5,3)] {
            let parts = site.model(seed:1847).parts
            let cargo = parts.filter { $0.mesh=="container" }
            XCTAssertGreaterThan(cargo.count,100)
            for box in cargo {
                XCTAssertEqual(box.width,12.19)
                XCTAssertEqual(box.height,2.59)
                XCTAssertEqual(box.depth,2.44)
            }
            let spreaders = parts.filter { $0.mesh=="block" && $0.width==12.1 && $0.depth==2.55 }
            XCTAssertEqual(spreaders.count,booms)
            for hook in spreaders {
                let below = cargo.filter {
                    abs($0.position.x-hook.position.x)<12.15 && abs($0.position.y-hook.position.y)<2.49
                }
                XCTAssertFalse(below.isEmpty)
                XCTAssertTrue(below.allSatisfy { $0.y+$0.height<hook.y })
            }
            XCTAssertEqual(parts.filter { $0.kind==7 }.count,tracks)
            XCTAssertEqual(parts.contains { $0.mesh=="flatcar" },tracks>0)
        }
    }

    func testCruiseTransfers() {
        for (site,halls) in [(MarineTerminal.cruise,1),(.cruisePair,2)] {
            let parts = site.model(seed:1847).parts
            XCTAssertEqual(parts.filter { $0.mesh=="liner" }.count,halls)
            XCTAssertEqual(parts.filter { $0.mesh=="coach" }.count,halls*6)
            XCTAssertTrue(parts.contains { $0.mesh=="saloon" })
            XCTAssertFalse(parts.contains { $0.mesh=="container" })
            let bridges = parts.filter { $0.kind==40 && $0.position.y-$0.extent.y<site.plan.quay }
            XCTAssertEqual(bridges.count,halls*2)
            XCTAssertTrue(bridges.allSatisfy { $0.y>10 })
        }
    }
}
