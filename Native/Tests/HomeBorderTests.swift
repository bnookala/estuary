import simd
import XCTest
@testable import EstuaryKit

final class HomeBorderTests:XCTestCase {
    private let front = Point(28,-19), axis = Point(0.6,0.8), inward = Point(-0.8,0.6)
    private let grant = StreetCourt.Interval(lo:-7,hi:8)

    private func border(_ home:SiteModel, gap:Double = 7,
                        parcel:[BlockFrontage.Wall] = [], paving:PavementSetbacks = .init(),
                        ground:(Point)->Double = { _ in 10 },
                        blocked:(Point)->Bool = { _ in false }) -> HomeBorder? {
        HomeBorder.fit(home:home,front:front,axis:axis,gap:gap,grant:grant,parcel:parcel,
                       paving:paving,ground:ground,blocked:blocked)
    }

    func testRotatedBedsRespectBothGarageSizesAndWalk() {
        var alongWalk = 0, underWindows = 0, open = 0, garageBeds = 0
        for seed in UInt32(1)...192 {
            let home = SiteModel.house(width:16,depth:14,seed:seed,height:7,roof:0,wall:0)
            guard let bed = border(home) else { open += 1; continue }
            XCTAssertEqual(border(home),bed)
            if bed.width>bed.depth { underWindows += 1 } else { alongWalk += 1 }
            let x = simd_dot(bed.center-front,axis)
            let d = simd_dot(front-bed.center,inward)
            XCTAssertGreaterThanOrEqual(x-bed.width/2,grant.lo)
            XCTAssertLessThanOrEqual(x+bed.width/2,grant.hi)
            XCTAssertGreaterThan(abs(x-home.entryX)-bed.width/2,1.3)
            XCTAssertGreaterThan(d-bed.depth/2,0.49)
            XCTAssertLessThan(d+bed.depth/2,4.01)
            if let garage = home.garageX {
                garageBeds += 1
                XCTAssertGreaterThan(abs(x-garage)-bed.width/2,abs(home.entryX))
            }
        }
        XCTAssertGreaterThan(open,0)
        XCTAssertGreaterThan(alongWalk,0)
        XCTAssertGreaterThan(underWindows,0)
        XCTAssertGreaterThan(garageBeds,0)
    }

    func testWaterGradeReservationPavingAndStreetCornerRejectTheBed() throws {
        let homes = (UInt32(1)...32).map {
            SiteModel.house(width:16,depth:14,seed:$0,height:7,roof:0,wall:0)
        }
        let house = try XCTUnwrap(homes.first { border($0) != nil })
        XCTAssertNil(border(house,gap:4.8))
        XCTAssertNil(border(house,ground:{ _ in 0.4 }))
        XCTAssertNil(border(house,ground:{ 10+simd_dot($0-self.front,self.axis)*0.06 }))
        XCTAssertNil(border(house,blocked:{ simd_dot(self.front-$0,self.inward)>1.2 }))
        let edge = BlockFrontage.Wall(a:front-inward*2,axis:axis,inward:inward,
                                      length:20,margin:1,age:0)
        XCTAssertNil(border(house,parcel:[edge]))
        var paving = PavementSetbacks()
        paving.street(front-axis*12-inward*2,front+axis*12-inward*2,halfWidth:1)
        XCTAssertNil(border(house,paving:paving))
        let grade = axis*0.02+inward*0.03
        let bed = try XCTUnwrap(border(house,ground:{ 10+simd_dot($0-self.front,grade) }))
        XCTAssertEqual(bed.bank/bed.width,0.02,accuracy:1e-8)
        XCTAssertEqual(bed.rise/bed.depth,0.03,accuracy:1e-8)
    }
}
