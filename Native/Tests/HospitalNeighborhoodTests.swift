import simd
import XCTest
@testable import EstuaryKit

final class HospitalNeighborhoodTests: XCTestCase {
    func testSmallWardsKeepEmergencyAccessAndParking() throws {
        for size in [Point(66,48),Point(73.3,62.1),Point(142,85),Point(198,124)] {
            for seed:UInt32 in [0,1,5,1847] {
                let site = SiteModel.hospital(width:size.x,depth:size.y,seed:seed,lowRise:true)
                let urban = SiteModel.hospital(width:size.x,depth:size.y,seed:seed)
                let ward = try XCTUnwrap(site.parts.first)
                let tower = try XCTUnwrap(urban.parts.first)
                XCTAssertLessThan(ward.height,tower.height)
                XCTAssertEqual(ward.position,tower.position)
                XCTAssertTrue(site.parts.allSatisfy { $0.y+$0.height<17 })
                XCTAssertTrue(site.parts.contains { $0.mesh=="drum" && $0.y==ward.height })
                XCTAssertTrue(site.parts.contains { $0.kind==53 })
                let ambulances = site.parts.filter { $0.mesh=="van" && $0.height>2.6 }
                XCTAssertEqual(ambulances.count,2)
                let trees = site.parts.filter { $0.mesh=="crown" }
                XCTAssertFalse(trees.isEmpty)
                for tree in trees {
                    XCTAssertGreaterThan(abs(tree.position.x-ward.position.x)-tree.width/2,8)
                }
                for part in site.parts {
                    let far = simd_abs(part.position)+part.extent
                    XCTAssertLessThanOrEqual(far.x,size.x/2+0.0001)
                    XCTAssertLessThanOrEqual(far.y,size.y/2+0.0001)
                }
                XCTAssertTrue(site.parts.contains {
                    $0.kind==52 && abs($0.position.y-$0.depth/2+size.y/2)<0.0001
                })
            }
        }
    }
}
