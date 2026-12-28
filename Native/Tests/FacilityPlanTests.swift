import XCTest
import simd
@testable import EstuaryKit

final class FacilityPlanTests: XCTestCase {
    private func pad(_ size:Point,_ seed:UInt32,grade:Double = 0) -> PublicSpace {
        PublicSpace(center:Point(103,-71),axis:Point(0.8,0.6),width:size.x,depth:size.y,
                    datum:8.24,gradeX:grade,gradeZ:0,use:.garden,seed:seed,town:nil,
                    snowy:false,arid:false,exits:[])
    }

    private func uses(_ demand:Facility.Demand,_ size:Point,grade:Double = 0) -> Set<Facility> {
        Set((0..<512).compactMap { Facility.choose(pad(size,UInt32($0),grade:grade),demand) })
    }

    func testEveryProgramFitsAtItsThresholdAndRejectsSmallerPlots() {
        for use in Facility.allCases {
            let busy = use == .cemetery ? 0.1:0.42
            let area = Facility.Demand(density:0.6,jobs:busy,transit:0,collector:true,
                                       industrial:[.powerPlant,.dataCenter,.busDepot].contains(use))
            let size = use.minimum
            XCTAssertTrue(uses(area,size).contains(use),use.rawValue)
            XCTAssertFalse(uses(area,size-Point(0.1,0)).contains(use),use.rawValue)
            XCTAssertFalse(uses(area,size-Point(0,0.1)).contains(use),use.rawValue)
        }
    }

    func testAccessAndGradesChangeEligibleUses() {
        let size = Point(145,95)
        func district(_ transit:Double = 0,collector:Bool = false,industry:Bool = false) -> Facility.Demand {
            .init(density:0.4,jobs:0.08,transit:transit,collector:collector,industrial:industry)
        }
        let homes = uses(district(),size)
        XCTAssertTrue(homes.isSuperset(of:[.elementary,.middle,.high,.cemetery,.pool,.baseball]))
        XCTAssertTrue(homes.isDisjoint(with:[.garage,.stadium,.hospital,.powerPlant,
                                             .busDepot,.taxiDepot,.hotel,.dataCenter]))
        let station = uses(district(0.9),size)
        XCTAssertTrue(station.isSuperset(of:[.garage,.university,.stadium,.hospital,.hotel,.taxiDepot]))
        XCTAssertTrue(station.isDisjoint(with:[.cemetery,.dataCenter,.busDepot]))
        XCTAssertTrue(uses(district(collector:true),size).contains(.fire))
        let interchange = district(0.9,collector:true)
        XCTAssertTrue(uses(interchange,size).contains(.busDepot))
        XCTAssertTrue(uses(interchange,size,grade:0.03).isDisjoint(with:[.pool,.stadium,.baseball,.busDepot]))
        let works = district(industry:true)
        XCTAssertEqual(uses(works,size),[.parking,.powerPlant,.dataCenter,.busDepot])
        XCTAssertEqual(uses(works,size,grade:0.03),[.parking])
    }

    func testGateMeetsSurvivingCurbOnEitherSideOfRotatedPad() throws {
        let p = pad(Point(72,46),1847)
        func road(_ z:Double,_ margin:Double,_ start:Double = -40) -> PublicSpace.Edge {
            .init(a:p.point(start,z),b:p.point(40,z),margin:margin)
        }
        func fit(_ streets:[PublicSpace.Edge],blocked:(Point)->Bool = { _ in false }) -> FacilitySite? {
            FacilitySite.fit(p,streets:streets,jobs:0.26,density:0.6,transit:0,
                             industry:false,ground:{ _ in 8 },blocked:blocked)
        }
        XCTAssertNil(fit([]))
        // The street's infinite line crosses the gate but this remnant does not.
        XCTAssertNil(fit([road(40,6,8)]))
        let main = road(40,6), local = road(-34,4)
        let chosen = try XCTUnwrap(fit([local,main]))
        XCTAssertLessThan(simd_distance(chosen.entrance,p.point(0,34)),1e-6)
        let blocked = { (q:Point) in simd_dot(q-p.center,p.normal)>25 }
        XCTAssertNil(fit([main],blocked:blocked))
        let other = try XCTUnwrap(fit([main,local],blocked:blocked))
        XCTAssertLessThan(simd_distance(other.entrance,p.point(0,-30)),1e-6)
        for site in [chosen,other] {
            let front = Point(sin(site.yaw),-cos(site.yaw))
            XCTAssertEqual(simd_dot(front,simd_normalize(site.entrance-p.center)),1,accuracy:1e-6)
        }
    }
}
