import XCTest
@testable import EstuaryKit

final class ParkingGardenTests:XCTestCase {
    func testStandaloneLotsKeepBaysAislesAndApproach() {
        for seed:UInt32 in 0..<120 {
            let w = 31+Double(seed%39)*2.75
            let d = 22+Double(seed%51)*2
            let before = SiteModel.parking(width:w,depth:d,seed:seed)
            let lot = Facility.parking.model(width:w,depth:d,seed:seed)
            let bands = lot.parts.filter { $0.kind==53 && $0.position.x>0 }
            let old = before.parts.filter { $0.kind==53 && $0.position.x>0 }
            XCTAssertEqual(old.map(\.width),bands.map(\.width))
            XCTAssertEqual(lot.parts.filter { $0.mesh=="saloon" || $0.mesh=="van" }.count,
                           before.parts.filter { $0.mesh=="saloon" || $0.mesh=="van" }.count)
            let beds = lot.parts.filter { $0.mesh=="surface" && $0.kind==4 }
            XCTAssertFalse(beds.isEmpty)
            for bed in beds {
                let inside = abs(bed.position.x)-bed.width/2
                XCTAssertGreaterThanOrEqual(inside,4.19)
                XCTAssertLessThanOrEqual(inside+bed.width,w/2-1.59)
                for b in bands where inside<b.position.x+b.width/2-0.001 {
                    XCTAssertLessThanOrEqual(bed.position.y+bed.depth/2,b.position.y-2.49)
                }
            }
            for i in stride(from:0,to:bands.count,by:2) {
                let a = bands[i].position.y+2.5, b = bands[i+1].position.y-2.5
                XCTAssertGreaterThanOrEqual(b-a,5.9999)
                XCTAssertFalse(beds.contains { $0.position.y+$0.depth/2>a && $0.position.y-$0.depth/2<b })
            }
        }
    }
}
