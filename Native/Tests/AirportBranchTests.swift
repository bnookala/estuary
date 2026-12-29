import XCTest
import simd
@testable import EstuaryKit

final class AirportBranchTests: XCTestCase {
    private let examples: [(AirportPlan.Family,Int)] = [(.delta,88),(.orchard,78),(.starfish,79)]

    func testBranchApronsReachEveryStand() {
        for (family,count) in examples {
            let plan = AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:family)
            let field = Airfield(plan)
            field.branchTerminals()
            let parts = field.model.parts
            let heads = parts.filter { $0.mesh == "drum" && $0.width == 4.6 }
            let stripes = parts.filter { $0.mesh == "surface" && $0.color == field.yellow }
            let leads = stripes.filter { $0.depth == 1.3 || $0.depth == 1.32 }
            let lanes = stripes.filter { $0.depth == 1.57 }
            XCTAssertEqual(heads.count,count)
            XCTAssertEqual(leads.count,count)
            XCTAssertEqual(plan.layout.primaryStands,count)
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

    func testLongPiersKeepGatePitchAndFullWidth() throws {
        for family in [AirportPlan.Family.delta,.orchard] {
            let delta = family == .delta
            let plan = AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:family)
            let field = Airfield(plan)
            field.branchTerminals()
            let parts = field.model.parts
            let width = delta ? 58.0:64
            let length = delta ? 884.0:912
            let pitch = delta ? 66.0:65
            let wall = try XCTUnwrap(parts.first {
                $0.kind == 2 && $0.mesh == "block" && $0.position.x == 0 &&
                    $0.depth == width && abs($0.axis.y) > 0.999
            })
            XCTAssertEqual(wall.width,length,accuracy:0.01)
            XCTAssertEqual(wall.position.y-wall.extent.y,delta ? -8:-44,accuracy:0.01)
            let far = wall.position.y+wall.extent.y
            XCTAssertTrue(parts.contains { $0.kind == 40 && abs($0.position.y-far)<$0.extent.y })
            var traced = false
            family.traceTerminalRoofs { a,b,w in
                if a.x == 0 && b.x == 0 && w == width {
                    traced = true
                    XCTAssertEqual(a.y,far,accuracy:0.01)
                    XCTAssertEqual(b.y,delta ? -8:-128)
                }
            }
            XCTAssertTrue(traced)
            let paint = parts.filter { $0.mesh == "surface" && $0.color == field.yellow }
            for sign in [-1.0,1] {
                let gates = paint.filter {
                    $0.depth == 1.3 && $0.axis.x*sign > 0.999 && $0.position.x*sign < 120
                }.sorted { $0.position.y < $1.position.y }
                XCTAssertEqual(gates.count,delta ? 10:12)
                for (i,gate) in gates.enumerated() {
                    XCTAssertEqual(gate.position.y,(delta ? 149:34)+Double(i)*pitch,accuracy:0.01)
                    let nose = gate.position-gate.axis*((gate.width-0.1)/2)
                    XCTAssertEqual(nose.x*sign,width/2+16,accuracy:0.01)
                }
                // A separate lane lets traffic pass behind a pushback.
                let bypass = delta ? 250.0:258
                XCTAssertTrue(paint.contains {
                    $0.depth == 1.57 && abs($0.axis.y)>0.999 && $0.width>400 &&
                        abs($0.position.x-sign*bypass)<0.01
                })
            }
        }
    }

    func testRemoteRampFeedsAndTaxiwayPavement() {
        for family in [AirportPlan.Family.delta,.orchard] {
            let plan = AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:family)
            let field = Airfield(plan)
            let parts = field.assemble().model.parts
            let markings = parts.filter { $0.mesh == "surface" && $0.color == field.yellow }
            let through = markings.filter { $0.depth == 1.57 }
            let leads = markings.filter { $0.depth == 1.4 && abs($0.axis.y) > 0.999 && abs($0.position.x)<800 }
            XCTAssertEqual(leads.count,12)
            for lead in leads {
                let entry = lead.position - lead.axis*((lead.width-0.1)/2)
                XCTAssertTrue(through.contains {
                    abs($0.position.y-entry.y)<0.01 && abs($0.position.x-entry.x)<$0.extent.x
                })
            }
            // Inspect the actual tapered patches, including both edges of
            // the 27 m through taxiway at bends and under the diagonal arms.
            let grass = parts.filter { $0.mesh == "surface" && $0.kind == 4 && $0.y == 0.30 }
            XCTAssertFalse(grass.isEmpty)
            for lane in through {
                let u = lane.axis, v = Point(-u.y,u.x)
                for patch in grass {
                    let offset = patch.position-lane.position
                    let w = patch.width/2, d = patch.depth/2
                    let vertices = [Point(-w,-d),Point(w,-d),Point(w+Double(patch.wall.y),d),
                                    Point(-w+Double(patch.wall.x),d)].map { $0+offset }
                    let half = lane.width/2
                    let corners = [u*half+v*14,u*half-v*14,-u*half+v*14,-u*half-v*14]
                    let axes = [u,v] + vertices.indices.map { i in
                        let edge = vertices[(i+1)%4]-vertices[i]
                        return Point(-edge.y,edge.x)
                    }
                    let separate = axes.contains { axis in
                        let a = corners.map { simd_dot($0,axis) }
                        let b = vertices.map { simd_dot($0,axis) }
                        return a.max()! < b.min()! || b.max()! < a.min()!
                    }
                    XCTAssertTrue(separate,"Taxi lane at \(lane.position) crosses infield at \(patch.position)")
                }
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
                     "deltaFork","orchardFork","latticeSpine","wingSpine","prayerDome","crescentWing"] {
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
