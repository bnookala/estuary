import Foundation
import simd
import XCTest
@testable import EstuaryKit

final class FacilityWorldTests: XCTestCase {
    func testProceduralFacilitiesHaveClearPadsAndStreetAccess() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (assets,_) = try Directory.cruiseAssets(url:url,seed:148_447_388)
        let bake = try CruiseBake(1085,row:-2890,directory:assets)
        let d = bake.directory
        let network = try XCTUnwrap(d.streetNetwork)
        let sites = d.facilities.filter { $0.pad.town == nil }
        XCTAssertTrue(bake.column.procedural && bake.validation.isValid)
        XCTAssertFalse(sites.isEmpty)
        var occupied = d.publicSpaces
        for site in sites {
            let pad = site.pad, name = site.use.rawValue
            let minimum = site.use.minimum
            XCTAssertGreaterThanOrEqual(pad.width,minimum.x,name)
            XCTAssertGreaterThanOrEqual(pad.depth,minimum.y,name)
            XCTAssertTrue([pad.gradeX,pad.gradeZ,pad.datum,site.yaw].allSatisfy(\.isFinite),name)
            for x in [-pad.width/2,0,pad.width/2] {
                for z in [-pad.depth/2,0,pad.depth/2] {
                    let p = pad.point(x,z)
                    XCTAssertFalse(bake.column.airport?.contains(p)==true,name)
                    XCTAssertFalse(d.regionalRail?.near(p)==true,name)
                    XCTAssertFalse(d.metroRail?.near(p)==true,name)
                }
            }
            for other in occupied where simd_distance_squared(pad.center,other.center)<250*250 {
                let axes = [pad.axis,pad.normal,other.axis,other.normal]
                XCTAssertTrue(axes.contains { axis in
                    func extent(_ lot:PublicSpace) -> Double {
                        (lot.width*abs(simd_dot(lot.axis,axis))+lot.depth*abs(simd_dot(lot.normal,axis)))/2
                    }
                    return abs(simd_dot(pad.center-other.center,axis))>=extent(pad)+extent(other)-0.001
                }, "\(name) at \(pad.center) overlaps a reserved site at \(other.center)")
            }
            occupied.append(pad)
        }

        // Scan the finished network once. Each gate must still be within
        // a carriageway half-width of a segment after junction splitting.
        var pending = Set(sites.map(\.entrance))
        func cell(_ p:Point) -> RegionIndex { .init(Int(floor(p.x/128)),Int(floor(p.y/128))) }
        let gates = Dictionary(grouping:pending,by:cell)
        for edge in network.edges where edge.kind == .metro && !pending.isEmpty {
            let a = edge.a, b = edge.b, delta = b-a
            let lo = cell(simd_min(a,b)-9), hi = cell(simd_max(a,b)+9)
            for i in lo.x...hi.x {
                for j in lo.y...hi.y {
                    for p in gates[RegionIndex(i,j)] ?? [] {
                        let t = min(1,max(0,simd_dot(p-a,delta)/simd_length_squared(delta)))
                        if simd_distance(p,a+delta*t)<9 { pending.remove(p) }
                    }
                }
            }
        }
        XCTAssertTrue(pending.isEmpty,"Unserved facility entrances \(pending.prefix(3))")
    }
}
