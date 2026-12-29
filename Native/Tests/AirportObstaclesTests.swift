import XCTest
import simd
@testable import EstuaryKit

final class AirportObstaclesTests: XCTestCase {
    func testGroundTrafficClearOfBuildings() throws {
        let asset = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (directory,bytes) = try Directory.cruiseAssets(url:asset,seed:1847)
        let narrow = try XCTUnwrap(AirportAircraft.fleet.filter { !$0.heavy }.map(\.radius).max())
        for family in AirportPlan.Family.allCases {
            let plan = AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:family)
            let site = Airfield(plan).assemble()
            var model = site.model
            model.hostApron()
            let obstacles = Buildings(model,directory,bytes)
            for lane in site.network.lanes {
                if let hit = obstacles.hit(lane.a,lane.b,radius:narrow) {
                    return XCTFail("\(family) lane \(lane.name) intersects \(hit)")
                }
            }
            for reverse in [false,true] {
                var flights = AirportTraffic(plan:plan,network:site.network,model:site.model,reverse:reverse).flights
                XCTAssertTrue(flights.contains { $0.plane.id=="b779" },"\(family)")
                if family.largeSite {
                    let plane = try XCTUnwrap(AirportAircraft.types["a388"])
                    let extra = AirportTraffic(plan:plan,network:site.network,model:site.model,
                                               reverse:reverse,manifest:[plane,plane])
                    XCTAssertEqual(extra.flights.count,2,"\(family)")
                    flights += extra.flights
                }
                for flight in flights {
                    let ground = flight.frames.drop { $0.phase == .final }.prefix { $0.phase != .climb }
                    for (a,b) in zip(ground,ground.dropFirst()) where a.point != b.point {
                        if let hit = obstacles.hit(a.point,b.point,radius:flight.plane.radius) {
                            return XCTFail("\(family) \(flight.plane.id) \(a.phase) at \(a.point) intersects \(hit)")
                        }
                    }
                }
            }
        }
    }
}

/// The asset-frame radius contains the indexed hull for every heading.
/// Sampling every four metres and adding two metres to the radius covers
/// the entire swept segment, including changes of heading and short links.
private struct Buildings {
    struct Footprint {
        let center,axis,half: Point
        let mesh: String
        func gap(_ p:Point) -> Double {
            let d = center-p
            if mesh=="drum" && half.x==half.y { return simd_length(d)-half.x }
            let local = Point(simd_dot(axis,d),axis.x*d.y-axis.y*d.x)
            return simd_length(simd_max(.zero,simd_abs(local)-half))
        }
    }

    private var bins = [SIMD2<Int>:[Footprint]]()
    private static func key(_ p:Point) -> SIMD2<Int> { SIMD2<Int>(floor(p/80)) }
    private mutating func add(_ p:SiteModel.Part, _ center:Point, _ half:Point) {
        let u = p.axis
        let extent = simd_abs(u)*half.x+simd_abs(Point(-u.y,u.x))*half.y
        let lo = Self.key(center-extent-52), hi = Self.key(center+extent+52)
        let wall = Footprint(center:center,axis:u,half:half,mesh:p.mesh)
        for x in lo.x...hi.x {
            for z in lo.y...hi.y { bins[SIMD2(x,z),default:[]].append(wall) }
        }
    }

    init(_ model:SiteModel, _ dir:Directory, _ bytes:Data) {
        let custom = Set(TerminalCore.all.flatMap { $0.halls.map(\.key) } + [
            "starWalls","starRoof","starTransfer","ovalConcourse","wheelConcourse","gardenConcourse",
            "crescentWing","palmCourt","concourseFlare","deltaFork","orchardFork","timberCanopy"
        ])
        for p in model.parts where p.y<20 && p.y+p.height>=2 && p.height>=2 && min(p.width,p.depth)>=3 {
            if p.mesh=="block" || p.mesh=="drum" || p.mesh=="barrel" || p.mesh=="sawtooth" {
                add(p,p.position,Point(p.width,p.depth)/2)
            } else if custom.contains(p.mesh) {
                // The hollow terminal cores, Y forks and curved concourses
                // need per-triangle bounds to preserve open airside space.
                guard let mesh = dir.meshes[p.mesh] else {
                    XCTFail("Missing \(p.mesh)")
                    continue
                }
                let u = p.axis, v = Point(-u.y,u.x)
                bytes.withUnsafeBytes { buffer in
                    let data = buffer.baseAddress!.advanced(by:mesh.offset).assumingMemoryBound(to:Float.self)
                    func vertex(_ i:Int) -> Point { Point(Double(data[i])*p.width,Double(data[i+2])*p.depth) }
                    for k in stride(from:0,to:mesh.count*7,by:21) {
                        let a = vertex(k), b = vertex(k+7), c = vertex(k+14)
                        let lo = simd_min(a,simd_min(b,c)), hi = simd_max(a,simd_max(b,c))
                        let center = (lo+hi)*0.5
                        add(p,p.position+u*center.x+v*center.y,(hi-lo)*0.5)
                    }
                }
            }
        }
    }

    func hit(_ a:Point, _ b:Point, radius:Double) -> Footprint? {
        let count = max(1,Int(ceil(simd_distance(a,b)/4)))
        for i in 0...count {
            let p = a+(b-a)*(Double(i)/Double(count))
            if let wall = bins[Self.key(p)]?.first(where:{ $0.gap(p)<radius+2 }) { return wall }
        }
        return nil
    }
}
