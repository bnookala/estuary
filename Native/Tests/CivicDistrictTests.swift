import simd
import XCTest
@testable import EstuaryKit

final class CivicDistrictTests: XCTestCase {
    private func bid(_ id:Int,_ use:Facility,_ p:Point,_ score:Double) -> CivicDistricts.Bid {
        let pad = PublicSpace(center:p,axis:Point(1,0),width:124,depth:90,datum:9,
                              gradeX:0,gradeZ:0,use:.garden,seed:UInt32(id),
                              town:nil,snowy:false,arid:false,exits:[])
        return .init(block:id,site:.init(pad:pad,use:use,facing:1,entrance:p+Point(0,55)),score:score)
    }

    func testCampusLibraryAndNeighbouringHousing() {
        let bids = [bid(1,.university,.zero,1),bid(2,.library,Point(190,0),0.7),
                    bid(3,.university,Point(2400,-300),0.5),bid(4,.university,Point(6200,0),0.4),
                    bid(5,.hospital,Point(620,-32),0.8),bid(6,.hospital,Point(2000,-76),0.4),
                    bid(7,.elementary,Point(-1320,950),0.55)]
        let plan = CivicDistricts(bids)
        XCTAssertEqual(Set(plan.blocks.keys),[1,2,4,5,7])
        XCTAssertEqual(Set(CivicDistricts(bids.reversed()).blocks.keys),Set(plan.blocks.keys))
        XCTAssertGreaterThan(plan.influence(Point(65,40)).services,0.9)
        XCTAssertGreaterThan(plan.influence(Point(-1300,900)).homes,0.9)
        XCTAssertEqual(plan.influence(Point(2900,0)).services,0)
    }

    func testExistingTownCountsWhenPlacingRegionalServices() {
        let town = bid(0,.hospital,Point(48,-400),0).site
        let plan = CivicDistricts([bid(1,.hospital,Point(0,1400),1),
                                   bid(2,.hospital,Point(-4000,-2400),0.1)],existing:[town])
        XCTAssertEqual(Set(plan.blocks.keys),[2])
    }

    func testAccessAndNeighbourhoodChangeDestinations() {
        func weight(_ use:Facility,_ collector:Bool,_ busy:Double,_ park:Bool = false) -> Double {
            CivicDistricts.weight(use,.init(density:0.58,jobs:busy,transit:busy,
                                            collector:collector,industrial:false),corridor:0,nearPark:park)
        }
        XCTAssertEqual(weight(.hospital,false,0.8),0)
        XCTAssertGreaterThan(weight(.hospital,true,0.65),0)
        XCTAssertEqual(weight(.university,true,0.06),0)
        XCTAssertGreaterThan(weight(.university,true,0.48),0)
        XCTAssertGreaterThan(weight(.hotel,true,0.95),weight(.hotel,true,0.35))
        XCTAssertGreaterThan(weight(.elementary,false,0.12,true),weight(.elementary,false,0.12))
    }

    func testAmbulanceDriveUsesRenderedDeckHeights() {
        let pad = bid(2,.hospital,.zero,1).site.pad
        let edge = PublicSpace.Edge(a:Point(-70,56),b:Point(70,56),margin:6)
        func place(_ y:Double) -> FacilitySite? {
            FacilitySite.fit(pad,streets:[edge],jobs:0.6,density:0.65,transit:0.4,industry:false,
                             ground:{ _ in y },blocked:{ _ in false },preference:{ use,_ in use == .hospital ? 1:0 })
        }
        // A five-metre drive can climb 30 cm but cannot climb 40 cm.
        XCTAssertNotNil(place(8.49))
        XCTAssertNil(place(8.39))
    }

    func testVehicleGateNeedsItsOwnStreetFrontage() throws {
        let pad = PublicSpace(center:.zero,axis:Point(1,0),width:160,depth:90,datum:9,
                              gradeX:0,gradeZ:0,use:.garden,seed:23,
                              town:nil,snowy:false,arid:false,exits:[])
        for side in [-1.0,1] {
            func place(_ extent:Double,_ rise:Double = 0) throws -> FacilitySite {
                let street = PublicSpace.Edge(a:Point(-extent,56*side),b:Point(extent,56*side),margin:6)
                return try XCTUnwrap(FacilitySite.fit(pad,streets:[street],jobs:0.8,density:0.7,
                    transit:0.4,industry:false,ground:{ abs($0.x)>40 ? 8.8-rise:8.8 },blocked:{ _ in false },
                    preference:{ use,_ in use == .university ? 1:0 }))
            }
            let x = try XCTUnwrap(SiteModel.campusDrive(width:160,seed:planKey(.zero,23 ^ 0x73c94f1a)))
            XCTAssertEqual(try place(90).parkingEntrance,Point(-side*x,50*side))
            XCTAssertNil(try place(40).parkingEntrance)
            XCTAssertNil(try place(90,0.5).parkingEntrance)
        }
    }
}
