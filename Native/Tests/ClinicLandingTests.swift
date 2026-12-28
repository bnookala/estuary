import XCTest
import simd
@testable import EstuaryKit

final class ClinicLandingTests: XCTestCase {
    let pad = PublicSpace(center:.zero,axis:Point(1,0),width:100,depth:68,datum:8.2,
                          gradeX:0,gradeZ:0.01,use:.garden,seed:12,town:nil,snowy:false,arid:false,exits:[])
    func fit(_ sign:Double, trees:[Point] = [], paving:PavementSetbacks = .init(),
             blocked:Bool = false, height:Double = 8) -> CivicVerge.Landing? {
        let gate = CivicSideGate(side:sign,fromFront:34,inset:3,lift:0.1,width:2.6)
        let walk = CivicVerge.Walk(start:Point(sign*50,0),axis:Point(sign,0),run:44,level:8.3,rise:0.44,gate:gate)
        return CivicVerge.landing(walk,pad:pad,grove:trees.map { ($0,3) },paving:paving,
                                 ground:{ height+sign*($0.x-sign*50)*0.01+$0.y*0.01 },clear:{ _,_ in !blocked })
    }
    func testSharedPathEdgeAcrossBothSlopes() throws {
        for sign in [-1.0,1] {
            for side in [-1.0,1] {
                let rest = try XCTUnwrap(fit(sign,trees:side>0 ? []:[Point(sign*62,7)]))
                XCTAssertEqual(rest.center,Point(sign*62,side*3))
                let u = Point(cos(rest.yaw),sin(rest.yaw))
                for x in [-3.5,3.5] {
                    let corner = rest.center+u*x-Point(-u.y,u.x)*1.7
                    XCTAssertEqual(side*corner.y,1.3,accuracy:0.00001)
                    let expected = 8.3+(sign*corner.x-50)*0.01+corner.y*0.01
                    XCTAssertEqual(rest.level+rest.grade.x*x-rest.grade.y*1.7,expected,accuracy:0.00001)
                }
            }
        }
    }
    func testRejectsRoadsCliffsReservationsAndTrees() {
        var paving = PavementSetbacks()
        paving.street(Point(50,0),Point(100,0),halfWidth:6)
        XCTAssertNil(fit(1,paving:paving))
        XCTAssertNil(fit(1,blocked:true))
        XCTAssertNil(fit(1,height:7))
        XCTAssertNil(fit(1,trees:[Point(62,7),Point(62,-7),Point(77,7),Point(77,-7)]))
    }
}
