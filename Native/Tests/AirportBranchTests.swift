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
        XCTAssertGreaterThan(centre.position.y-centre.extent.y,285)
        XCTAssertEqual(site.loop.first,site.loop.last)
        for point in site.loop {
            XCTAssertLessThan(abs(point.x),300)
            XCTAssertGreaterThan(point.y,235)
            XCTAssertFalse(abs(point.x)<centre.extent.x+10 && abs(point.y-centre.position.y)<centre.extent.y+5)
        }
        for side in [-1.0,1] {
            XCTAssertTrue(site.loop.contains { $0.x*side>245 && $0.y<450 })
            XCTAssertTrue(points.contains { $0.x*side>570 && $0.y>200 })
            XCTAssertTrue(points.contains { $0.x*side>500 && $0.y < -280 })
        }
        // The distant atlas must also leave open space beside the station.
        plan.family.traceTerminalRoofs { a,b,width in
            XCTAssertLessThan(width,300)
            if min(a.y,b.y)>315 { XCTAssertLessThan(width,170) }
        }
    }

    func testBranchShellGeometry() throws {
        let asset = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (d,bytes) = try Directory.cruiseAssets(url:asset,seed:1847)
        for name in ["vaultGrid","tidalRoof","latticeShell","wingShell","palmCourt","starRoof","starWalls","starTransfer"] {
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
