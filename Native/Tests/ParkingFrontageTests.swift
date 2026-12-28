import simd
import XCTest
@testable import EstuaryKit

final class ParkingFrontageTests: XCTestCase {
    private func site(_ center:Point = .zero) -> FacilitySite {
        let pad = PublicSpace(center:center,axis:Point(1,0),width:60,depth:32,datum:8.24,
            gradeX:0,gradeZ:0,use:.garden,seed:23,town:nil,snowy:false,arid:false,exits:[])
        return FacilitySite(pad:pad,use:.parking,facing:1,entrance:Point(center.x,31.5))
    }

    private func move(_ original:FacilitySite, tapered:Bool = false, paving:PavementSetbacks = .init(),
                      ground:(Point)->Double = { _ in 8 }, blocked:(Point)->Bool = { _ in false }) -> FacilitySite? {
        let road = PublicSpace.Edge(a:Point(-80,36),b:Point(80,36),margin:4.5)
        var corners = [Point(-80,-36),Point(80,-36),Point(80,36)]
        corners += tapered ? [Point(-22,36),Point(-80,-22)]:[Point(-80,36)]
        let edges = corners.indices.map { i in
            PublicSpace.Edge(a:corners[i],b:corners[(i+1)%corners.count],margin:8)
        }
        return ParkingFrontage.fit(original,streets:[road],perimeter:edges,paving:paving,
            ground:ground,blocked:blocked,demand:.init(density:0.65,jobs:0.6,transit:0.2,collector:false,industrial:false))
    }

    func testShorterDriveKeepsEveryBayAndRegradesTheWholeLot() throws {
        let old = site()
        let next = try XCTUnwrap(move(old,ground:{ 8+0.01*$0.x }))
        XCTAssertEqual(next.entrance,old.entrance)
        XCTAssertEqual(next.pad.center,Point(0,10))
        XCTAssertEqual(next.pad.gradeX,0.01,accuracy:0.00001)
        XCTAssertEqual(next.buildingPlan().parts,old.buildingPlan().parts)
        XCTAssertNil(move(next))
        XCTAssertNil(move(site(Point(0,7.5)))) // Exactly eight metres.
    }

    func testSplayedStreetRequiresSlidingAlongCurb() throws {
        let old = site()
        let next = try XCTUnwrap(move(old,tapered:true))
        // The angled parcel edge is x - y + 58 = 0. The leading left
        // corner must retain its full eight-metre perpendicular clearance.
        let corner = next.pad.point(-30,16)
        XCTAssertEqual((corner.x-corner.y+58)/sqrt(2.0),8,accuracy:0.001)
        XCTAssertGreaterThan(next.pad.center.x,9)
        XCTAssertEqual(next.entrance.x,next.pad.center.x,accuracy:0.001)
        XCTAssertEqual(next.entrance.y-corner.y,5.5,accuracy:0.001)
        XCTAssertEqual(next.buildingPlan().parts,old.buildingPlan().parts)
    }

    func testMovedFootprintAndDriveMustBothBeSafe() {
        XCTAssertNil(move(site(),blocked:{ $0.y>16 && $0.x>10 }))
        XCTAssertNil(move(site(),ground:{ 8+0.06*$0.x }))
        XCTAssertNil(move(site(),ground:{ $0.y>16 ? 0:8 }))
        XCTAssertNil(move(site(),ground:{ $0.y>31 ? 10:8 }))
        var paving = PavementSetbacks()
        paving.street(Point(10,20),Point(36,20),halfWidth:1)
        XCTAssertNil(move(site(),paving:paving))
    }

    func testSpacingIncludesEarlierMovesAcrossCellBoundaries() {
        let a = site(Point(-5,0)), b = site(Point(416,0))
        var plan = CivicDistricts([.init(block:0,site:a,score:1),.init(block:1,site:b,score:2)])
        plan.moveParking(in:0,to:site(Point(7,0)))
        XCTAssertEqual(plan.blocks[0]?.pad.center,a.pad.center)
        plan.moveParking(in:0,to:site(Point(6,0)))
        XCTAssertEqual(plan.blocks[0]?.pad.center,Point(6,0))
        plan.moveParking(in:1,to:site(Point(415,0)))
        XCTAssertEqual(plan.blocks[1]?.pad.center,b.pad.center)
    }
}
