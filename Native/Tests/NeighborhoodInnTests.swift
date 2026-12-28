import simd
import XCTest
@testable import EstuaryKit

final class NeighborhoodInnTests: XCTestCase {
    func testInnFitsTheParcelAndKeepsTheStreetEntranceOpen() throws {
        for seed:UInt32 in [0,31,32,64,1847,.max] {
            for size in [Point(44,32), Point(54.9,44), Point(55,44), Point(76,32),
                         Point(84.9,61), Point(143,120), Point(198,124)] {
                let w = size.x, d = size.y
                let site = SiteModel.neighborhoodInn(width:w,depth:d,seed:seed)
                XCTAssertEqual(site.parts,SiteModel.neighborhoodInn(width:w,depth:d,seed:seed).parts)
                for p in site.parts {
                    let far = simd_abs(p.position)+p.extent
                    XCTAssertLessThanOrEqual(far.x,w/2+1e-6)
                    XCTAssertLessThanOrEqual(far.y,d/2+1e-6)
                    XCTAssertGreaterThan(min(p.width,p.height,p.depth),0)
                    XCTAssertLessThan(p.y+p.height,15)
                    XCTAssertNotEqual(p.kind,62)
                }
                let throat = try XCTUnwrap(site.parts.first { $0.kind==6 && $0.width==6.1 })
                let lot = try XCTUnwrap(site.parts.first { $0.kind==6 && $0.width>=25 })
                XCTAssertEqual(throat.position.x,0)
                XCTAssertEqual(lot.position.x,0)
                XCTAssertEqual(throat.position.y-throat.depth/2,-d/2,accuracy:0.001)
                XCTAssertEqual(throat.position.y+throat.depth/2,lot.position.y-lot.depth/2,accuracy:0.001)
                let bays = site.parts.filter { $0.kind==53 }
                XCTAssertFalse(bays.isEmpty)
                XCTAssertTrue(bays.allSatisfy { abs($0.position.x)-$0.extent.x>=2.9999 })
                XCTAssertTrue(site.parts.contains { $0.mesh=="crown" })
                XCTAssertTrue(site.parts.contains { $0.mesh=="hip" || $0.mesh=="gable" })
            }
        }
    }

    func testWiderInnsAddCottagesWithLowerEaves() throws {
        let small = SiteModel.neighborhoodInn(width:51,depth:54,seed:32)
        let wide = SiteModel.neighborhoodInn(width:108,depth:54,seed:32)
        XCTAssertEqual(small.parts.filter { $0.kind==19 }.count,1)
        let buildings = wide.parts.filter { $0.kind==19 }
        XCTAssertEqual(buildings.count,3)
        let house = try XCTUnwrap(buildings.first { $0.position.x==0 })
        for wing in buildings where wing.position.x != 0 {
            XCTAssertLessThan(wing.height,house.height)
            XCTAssertGreaterThan(abs(wing.position.x)-wing.extent.x,house.extent.x)
        }
    }
}
