import XCTest
import simd
@testable import EstuaryKit

final class AirportBranchTests: XCTestCase {
    private let examples: [(AirportPlan.Family,Int)] = [(.delta,72),(.orchard,62),(.starfish,79)]

    func testBranchApronsReachEveryStand() {
        for (family,count) in examples {
            let plan = AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:family)
            let field = Airfield(plan)
            field.branchTerminals()
            let parts = field.model.parts
            let heads = parts.filter { $0.mesh == "drum" && $0.width == 4.6 }
            let stripes = parts.filter { $0.mesh == "surface" && $0.color == field.yellow }
            let leads = stripes.filter { $0.depth == 1.3 }
            let lanes = stripes.filter { $0.depth == 1.57 }
            XCTAssertEqual(heads.count,count)
            XCTAssertEqual(leads.count,count)
            XCTAssertEqual(plan.layout.contactStands,count)
            var stops = [Point]()
            for lead in leads {
                let reach = lead.axis*((lead.width-0.1)/2)
                let stop = lead.position-reach
                let entry = lead.position+reach
                XCTAssertTrue(heads.contains { simd_distance($0.position,stop) < 8 })
                // Also verify the unoccupied stands at their nose markings.
                for other in stops { XCTAssertGreaterThan(simd_distance(stop,other),family == .starfish ? 52:58) }
                stops.append(stop)
                let outer = abs(entry.y+650)<0.01 || abs(abs(entry.x)-970)<0.01
                XCTAssertTrue(outer || lanes.contains { lane in
                    let t = simd_dot(entry-lane.position,lane.axis)
                    let clamped = max(-lane.width/2,min(lane.width/2,t))
                    return simd_distance(entry,lane.position+lane.axis*clamped)<0.02
                },"Missing taxilane at \(entry) for \(family)")
            }
        }
    }

    func testStarfishForecourtStaysInsideTheTwoOuterPiers() throws {
        let plan = AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:.starfish)
        let site = Airfield(plan).assemble()
        let roof = try XCTUnwrap(site.model.parts.first { $0.mesh == "starRoof" })
        let centre = try XCTUnwrap(site.model.parts.first { $0.mesh == "starTransfer" })
        let asset = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (d,bytes) = try Directory.cruiseAssets(url:asset,seed:1847)
        let mesh = try XCTUnwrap(d.meshes["starRoof"])
        // Measure the roof itself. A generic hall across the full frontage
        // used to fill the space where the road and station belong.
        let points = bytes.withUnsafeBytes { buffer in
            let data = buffer.baseAddress!.advanced(by:mesh.offset).assumingMemoryBound(to:Float.self)
            return stride(from:0,to:mesh.count*7,by:7).map { i in
                roof.position+Point(Double(data[i])*roof.width,Double(data[i+2])*roof.depth)
            }
        }
        let front = points.filter { abs($0.x)<230 }
        XCTAssertLessThan(try XCTUnwrap(front.map(\.y).max()),255)
        XCTAssertGreaterThan(try XCTUnwrap(front.map(\.y).max()),235)
        XCTAssertFalse(points.contains { $0.y>325 })
        XCTAssertLessThan(centre.width,centre.depth)
        // The glazed spine reaches from under the central shell to the
        // city side of the concrete apron. No drop-off traffic cuts across it.
        XCTAssertLessThan(centre.position.y-centre.extent.y,215)
        XCTAssertGreaterThan(centre.position.y+centre.extent.y,465)
        XCTAssertGreaterThan(centre.depth,255)
        XCTAssertEqual(site.loop.first,site.loop.last)
        for point in site.loop {
            XCTAssertLessThan(abs(point.x),350)
            XCTAssertGreaterThan(point.y,495)
            XCTAssertFalse(abs(point.x)<centre.extent.x+10 && abs(point.y-centre.position.y)<centre.extent.y+5)
        }
        for side in [-1.0,1] {
            XCTAssertTrue(site.loop.contains { $0.x*side>315 && $0.y<545 })
            XCTAssertTrue(points.contains { $0.x*side>570 && $0.y>200 })
            XCTAssertTrue(points.contains { $0.x*side>500 && $0.y < -280 })
        }
        // The distant atlas must also leave open space beside the station.
        plan.family.traceTerminalRoofs { a,b,width in
            XCTAssertLessThan(width,300)
            if min(a.y,b.y)>315 { XCTAssertLessThan(width,170) }
        }
    }

    func testStarfishRoadAndKerbsClearTheEntireApron() throws {
        for offshore in [false,true] {
            let plan = AirportPlan(center:Point(380,120),elevation:3,yaw:1.2,seed:1847,
                                   family:.starfish,reclamation:offshore ? AirportReclamation(bridgeLength:4800):nil)
            let field = Airfield(plan)
            let parts = field.assemble().model.parts
            let slab = try XCTUnwrap(parts.first {
                $0.mesh=="surface" && $0.color==field.slab && $0.width==1940
            })
            let edge = slab.position.y+slab.extent.y
            // Include every corner of the drawn road and both pavements.
            // This also guards empty stands where no aircraft was spawned.
            let roads = parts.filter { $0.mesh=="surface" && $0.color==field.asphalt && $0.depth==20 && $0.y==0.34 }
            let kerbs = parts.filter { $0.mesh=="surface" && $0.color==0xbfb9ac && $0.depth==26 }
            let path = field.starDrive(inset:0)
            XCTAssertEqual(roads.count,path.count-1)
            XCTAssertEqual(kerbs.count,roads.count)
            let roadEdge = try XCTUnwrap(roads.map { $0.position.y-$0.extent.y }.min())
            XCTAssertGreaterThan(roadEdge-edge,40)
            for kerb in kerbs { XCTAssertGreaterThan(kerb.position.y-kerb.extent.y,edge+36) }
            let lanes = parts.filter { $0.mesh=="surface" && $0.color==0x868984 && $0.depth==30 }
            XCTAssertFalse(lanes.isEmpty)
            for lane in lanes {
                XCTAssertGreaterThan(roadEdge-lane.position.y-lane.extent.y,75)
            }
            var fence = [(Point,Point)]()
            let end = field.starBoundary { fence.append(($0,$1)) }
            for sign in [-1.0,1] {
                let run = fence.filter { $0.0.x*sign>0 }
                for (a,b) in zip(run,run.dropFirst()) { XCTAssertEqual(a.1,b.0) }
                XCTAssertLessThan(try XCTUnwrap(run.first?.0.y),225)
                XCTAssertEqual(run.last?.1,Point(sign*end,452))
            }
        }
    }

    func testBranchShellGeometry() throws {
        let asset = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (d,bytes) = try Directory.cruiseAssets(url:asset,seed:1847)
        for name in ["vaultGrid","tidalRoof","latticeShell","wingShell","palmCourt","starRoof","starWalls","starTransfer",
                     "deltaFork","orchardFork","prayerDome","crescentWing"] {
            let mesh = try XCTUnwrap(d.meshes[name])
            XCTAssertEqual(mesh.count%3,0)
            XCTAssertGreaterThan(mesh.count,0)
            bytes.withUnsafeBytes { buffer in
                let data = buffer.baseAddress!.advanced(by:mesh.offset).assumingMemoryBound(to:Float.self)
                var high: Float = 0
                for i in stride(from:0,to:mesh.count*7,by:7) {
                    let n = SIMD3(data[i+3],data[i+4],data[i+5])
                    guard abs(simd_length(n)-1)<0.0001, abs(data[i])<=0.5, abs(data[i+2])<=0.5,
                          (0...1).contains(data[i+1]) else { return XCTFail("Invalid shell \(name)") }
                    high = max(high,data[i+1])
                }
                XCTAssertGreaterThan(high,name == "starWalls" ? 0.45:0.80)
            }
        }
    }
}
