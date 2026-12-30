import XCTest
import simd
@testable import EstuaryKit

final class StationForecourtTests: XCTestCase {
    func testWingApronsStayInsideExistingPlatformAndCurb() {
        for width in [38.0,47,52,61,64,73] {
            for seed:UInt32 in [0,1,2,17,1847,.max] {
                let court = SiteModel.stationForecourt(hallWidth:width,seed:seed)
                XCTAssertEqual(court.parts,SiteModel.stationForecourt(hallWidth:width,seed:seed).parts)
                XCTAssertLessThanOrEqual(court.width,177)
                for p in court.parts {
                    let offset = simd_abs(p.position)
                    XCTAssertGreaterThanOrEqual(offset.x-p.extent.x,width/2-1e-7)
                    XCTAssertLessThanOrEqual(offset.x+p.extent.x,court.width/2+1e-7)
                    XCTAssertLessThanOrEqual(offset.y+p.extent.y,4.6+1e-7)
                    // Only the level paving slab may
                    // occupy the pedestrian strip beside the drop-off.
                    if p.position.y+p.extent.y>2.6 {
                        XCTAssertEqual(p.kind,52)
                    }
                }
            }
        }
    }

    func testBothRampLandingsMeetThePlatformAtTheHallEnd() {
        for width in [38.0,73] {
            let court = SiteModel.stationForecourt(hallWidth:width,seed:0)
            let ramps = court.parts.filter { $0.rise>0 && $0.height>0.9 }
            XCTAssertEqual(ramps.count,2)
            for ramp in ramps {
                let v = Point(-ramp.axis.y,ramp.axis.x)
                let high = ramp.position+v*ramp.depth/2
                let low = ramp.position-v*ramp.depth/2
                XCTAssertLessThanOrEqual(ramp.rise/ramp.depth,0.06)
                XCTAssertEqual(ramp.y+ramp.height-ramp.rise/2,0,accuracy:1e-7)
                XCTAssertEqual(ramp.y+ramp.height+ramp.rise/2,0.98,accuracy:1e-7)
                XCTAssertEqual(abs(high.x),width/2+3.6,accuracy:1e-7)
                XCTAssertLessThan(abs(high.x),abs(low.x))
                for p in court.parts where p.mesh=="planter" {
                    XCTAssertGreaterThan(abs(p.position.x)-p.extent.x,abs(low.x)+1.8)
                }
            }
        }
    }
}
