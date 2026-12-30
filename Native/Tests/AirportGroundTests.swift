import Metal
import XCTest
import simd
@testable import EstuaryKit

final class AirportGroundTests: XCTestCase {
    func testTurfFollowsTheRotatedPerimeterWithoutASecondGroundPlane() throws {
        XCTAssertEqual(AirportTurf().bounds, .zero)
        for family in [AirportPlan.Family.regional, .satellites, .radialCore] {
            let plan = AirportPlan(center:Point(-9100,11500),elevation:60,yaw:3.82,seed:1847,family:family)
            let turf = AirportTurf(plan)
            XCTAssertGreaterThan(turf.bounds.z, 0)
            XCTAssertGreaterThan(turf.bounds.w, turf.bounds.z)
            // Project the same tile coordinates that World.metal gets, including
            // beyond corners where the falloff should be radial.
            func margin(_ local: Point) -> Float {
                let p = SIMD2<Float>(plan.world(local))
                let q = SIMD2(p.x*turf.frame.z+p.y*turf.frame.w, p.y*turf.frame.z-p.x*turf.frame.w)
                let dx = max(0,abs(q.x-turf.frame.x)-turf.bounds.x)
                let dz = max(0,abs(q.y-turf.frame.y)-turf.bounds.y)
                return hypot(dx,dz)
            }
            XCTAssertEqual(margin(plan.halfSize), 0, accuracy: 0.005)
            XCTAssertEqual(margin(-plan.halfSize-Point(90,120)), 150, accuracy: 0.005)
            XCTAssertEqual(margin(Point(plan.halfSize.x+AirportTurf.blend.upperBound, 0)), turf.bounds.w, accuracy: 0.005)
            let site = Airfield(plan).assemble(onTerrain:true)
            XCTAssertFalse(site.model.airportLayers.contains { $0.kind == AirportGround.grass.rawValue })
            XCTAssertTrue(site.model.airportLayers.contains { $0.kind == AirportGround.stand.rawValue })
            XCTAssertTrue(plan.model().airportLayers.contains { $0.kind == AirportGround.grass.rawValue })
        }
    }

    private func checkRunways(_ plan: AirportPlan, _ model: SiteModel) throws {
        let strips = model.parts.filter { $0.airportMaterial == AirportGround.runway.rawValue }
        let label = "\(plan.family) \(String(describing: plan.crossing))"
        // Neither a service road nor a cut crosswind fragment has two thresholds.
        XCTAssertEqual(strips.count, plan.activeRunways.count, label)
        for runway in plan.activeRunways {
            let strip = try XCTUnwrap(strips.first { abs($0.position.y - runway.z) < 0.001 }, label)
            XCTAssertEqual(strip.width, runway.length, accuracy: 0.001, label)
            XCTAssertEqual(strip.depth, runway.width, accuracy: 0.001, label)
            let half = strip.axis * (strip.width / 2)
            XCTAssertLessThan(simd_distance(strip.position - half, runway.point(runway.start)), 0.001, label)
            XCTAssertLessThan(simd_distance(strip.position + half, runway.point(runway.end)), 0.001, label)
        }
    }

    func testRunwayThresholdsAndContactStandWearAcrossFamilies() throws {
        for family in AirportPlan.Family.allCases {
            let plan = AirportPlan(center: Point(830, -315), elevation: 19, yaw: 1.15, seed: 1849, family: family)
            let site = Airfield(plan).assemble()
            var model = site.model
            let pavement = try XCTUnwrap(model.airportPavement)
            try checkRunways(plan, model)
            let finishes = Set((model.parts + model.airportLayers).map(\.airportMaterial))
            for material in [AirportGround.grass, .concrete, .taxi, .paint, .shoulder, .asphalt, .verge] {
                XCTAssertTrue(finishes.contains(material.rawValue), "\(family) missing \(material)")
            }

            let contacts = site.network.stands.filter(\.isContact)
            let patches = model.airportLayers.filter { $0.airportMaterial == AirportGround.stand.rawValue }
            XCTAssertFalse(contacts.isEmpty)
            XCTAssertEqual(patches.count, contacts.count, "\(family)")
            for stand in contacts {
                // A patch starts five metres ahead of the stop and runs aft along the lead-in.
                let front = stand.nose - stand.outward * 5
                let patch = try XCTUnwrap(patches.first { p in
                    simd_distance(p.position - p.axis * (p.width / 2), front) < 0.001
                }, "\(family) at \(stand.nose)")
                XCTAssertLessThan(simd_distance(patch.axis, stand.outward), 0.0001)
                XCTAssertEqual(patch.width, stand.isHeavy ? 82 : 48)
                XCTAssertEqual(patch.depth, stand.isHeavy ? 48 : 29)
                let deck = try XCTUnwrap(site.network.pavement?.height(stand.nose + stand.outward * 5))
                XCTAssertEqual(patch.y, deck + 0.001, accuracy: 0.0001)
            }
            let leads = model.parts.filter { $0.color == 0xffc548 && $0.paintWidth == 0.32 }
            XCTAssertEqual(leads.count, contacts.count)
            for lead in leads {
                var run = 0.0
                lead.paintRuns(on: pavement) { mid, length, height in
                    XCTAssertEqual(mid - length/2, run - lead.width/2, accuracy: 0.0001)
                    if run == 0 {
                        let wheel = lead.position + lead.axis * (5 - lead.width/2)
                        let deck = pavement.height(wheel) ?? -1
                        XCTAssertEqual(height, deck + 0.003, accuracy: 0.0001, "\(family)")
                    }
                    run += length
                }
                XCTAssertEqual(run, lead.width, accuracy: 0.0001)
            }
            for hold in model.parts where hold.color == 0xffc548 && hold.depth == 0.305 {
                hold.paintRuns(on: pavement) { _, _, height in
                    XCTAssertGreaterThan(height, 0.42, "Hold marking behind its dark surround")
                }
            }
            for top in model.parts where top.color == 0x696e6d && top.mesh == "surface" {
                XCTAssertGreaterThanOrEqual(pavement.height(top.position) ?? -1, top.y)
            }
            model.hostApron()
            XCTAssertEqual(model.airportLayers.filter { $0.airportMaterial == AirportGround.stand.rawValue }, patches)
        }
    }

    func testReclaimedGrassLeavesChannelsOpen() throws {
        for layout in AirportPlan.CrossingLayout.allCases {
            let plan = AirportPlan(center: .zero, elevation: 9, yaw: 0.52, seed: 1847,
                                   family: .fanCore, crossing: layout, reclamation: AirportReclamation(bridgeLength: 4200))
            let model = plan.model()
            XCTAssertEqual(AirportTurf(plan).bounds, .zero)
            try checkRunways(plan, model)
            XCTAssertFalse(model.airportLayers.contains { $0.airportMaterial == AirportGround.grass.rawValue })
            let shore = try XCTUnwrap(plan.shoreline)
            let caps = model.parts.filter { $0.mesh == "shoreLeft" || $0.mesh == "shoreRight" }
            XCTAssertFalse(caps.isEmpty)
            XCTAssertTrue(caps.allSatisfy { $0.airportMaterial == AirportGround.grass.rawValue })
            // A mainland-sized rectangular grass layer would cover the sea between islands.
            let bay: Point
            switch layout {
            case .parallel: bay = Point(-400, -1615)
            case .grid: bay = Point(-570, -2200)
            case .diagonal: bay = Point(1880, -1490)
            case .offset: bay = Point(-1840, -2080)
            }
            XCTAssertGreaterThan(shore.signedDistance(bay), 100)
            for p in model.parts where p.airportMaterial == AirportGround.grass.rawValue {
                let v = Point(-p.axis.y, p.axis.x)
                let x = simd_dot(bay - p.position, p.axis) / p.width
                let z = simd_dot(bay - p.position, v) / p.depth
                guard abs(x) <= 0.5, abs(z) <= 0.5 else { continue }
                if p.mesh == "shoreLeft" && x + z > 0 { continue }
                if p.mesh == "shoreRight" && z > x { continue }
                XCTFail("\(layout) grass over open water at \(bay)")
            }
        }
    }

    func testGrainRetainsChannelAveragesThroughLastMip() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        let texture = try AirportGrain.make(device: device)
        XCTAssertEqual(texture.pixelFormat, .rgba8Unorm)
        XCTAssertTrue(texture.usage.contains(.shaderRead))
        XCTAssertEqual(texture.width, 512)
        XCTAssertEqual(texture.height, 512)
        XCTAssertEqual(texture.mipmapLevelCount, 10)
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes {
            texture.getBytes($0.baseAddress!, bytesPerRow: 4, from: MTLRegionMake2D(0, 0, 1, 1),
                             mipmapLevel: texture.mipmapLevelCount - 1)
        }
        for value in pixel.prefix(3) { XCTAssertTrue((120...136).contains(Int(value))) }
        XCTAssertTrue((5...11).contains(Int(pixel[3])), "Cracks should cover about 3% of the pavement")
    }
}
