import XCTest
import simd
@testable import EstuaryKit

final class FireApronTests: XCTestCase {
    private func station(_ width:Double, side:Double = 1, end:Double = 50,
                         skew:Double = 0, obstruction:Bool = false, ridge:Bool = false,
                         lane:Bool = false) throws -> FacilitySite {
        let p = PublicSpace(center:.zero,axis:Point(0.8,0.6),width:width,depth:52,datum:8.2,
                            gradeX:0,gradeZ:0,use:.garden,seed:21,town:nil,snowy:false,arid:false,exits:[])
        let street = PublicSpace.Edge(a:p.point(-50,side*42-skew),b:p.point(end,side*42+skew),margin:6)
        var roads = PavementSetbacks()
        roads.street(street.a,street.b,halfWidth:8.3)
        if lane { roads.street(p.point(11,26),p.point(11,38),halfWidth:2) }
        return try XCTUnwrap(FacilitySite.fit(p,streets:[street],jobs:0.6,density:0.72,
            transit:0.42,industry:false,ground:{ ridge && simd_dot($0,p.axis)>9 ? 9:8 },
            blocked:{ obstruction && simd_dot($0,p.axis)>8 },paving:roads,
            preference:{ use,_ in use == .fire ? 1:0 }))
    }

    func testApronScalesWithBayCountOnBothFrontages() throws {
        for side in [-1.0,1] {
            let small = try station(36,side:side)
            let large = try station(72,side:side)
            XCTAssertEqual(small.facing,side)
            let a = try XCTUnwrap(small.fireApronWidth)
            let b = try XCTUnwrap(large.fireApronWidth)
            XCTAssertGreaterThan(a,6.1)
            XCTAssertGreaterThan(b,a)
            XCTAssertLessThanOrEqual(b,try XCTUnwrap(large.buildingPlan().parts.first).width)
            XCTAssertEqual(b,try station(120,side:side).fireApronWidth)
        }
    }

    func testConstrainedMouthKeepsExistingEntrance() throws {
        for site in try [station(72,end:9),station(72,skew:4),station(72,obstruction:true),
                         station(72,ridge:true),station(72,lane:true)] {
            XCTAssertNil(site.fireApronWidth)
            XCTAssertEqual(site.use,.fire)
            XCTAssertEqual(site.pad.width,72)
            XCTAssertEqual(site.facing,1)
        }
    }
}
