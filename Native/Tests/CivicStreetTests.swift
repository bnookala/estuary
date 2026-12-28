import simd
import XCTest
@testable import EstuaryKit

final class CivicStreetTests:XCTestCase {
    func testTransitAloneCannotSupplyAHotelDistrict() {
        let edge = CivicStreet.Context(density:0.49,jobs:0.13,exposure:0.15,neighbours:2,activeSides:2)
        XCTAssertFalse(edge.supports(.hotel,collector:false))
        XCTAssertFalse(edge.supports(.hotel,collector:true))
        let inns = CivicStreet.Context(density:0.56,jobs:0.36,exposure:0.35,neighbours:3,activeSides:3)
        XCTAssertTrue(inns.supports(.hotel,collector:true))
        XCTAssertFalse(inns.commercial)
        let centre = CivicStreet.Context(density:0.91,jobs:0.83,exposure:0.05,neighbours:4,activeSides:4)
        XCTAssertTrue(centre.supports(.hotel,collector:false))
        XCTAssertTrue(centre.commercial)
        let island = CivicStreet.Context(density:0.91,jobs:0.83,exposure:0.94,neighbours:0,activeSides:0)
        XCTAssertFalse(island.supports(.hotel,collector:true))
        XCTAssertFalse(island.supports(.university,collector:true))
        XCTAssertFalse(island.supports(.hospital,collector:true))
    }

    func testFacesMustShareTheSameStretchOfRoad() {
        let face = CivicStreet.Face(a:.zero,b:Point(100,0),block:0)
        XCTAssertTrue(face.opposite(.init(a:Point(125,0),b:Point(75,0),block:4)))
        XCTAssertFalse(face.opposite(.init(a:Point(2,0),b:Point(60,0),block:1)))
        XCTAssertFalse(face.opposite(.init(a:Point(115,0),b:Point(96,0),block:2)))
        XCTAssertFalse(face.opposite(.init(a:Point(112,21),b:Point(24,21),block:3)))
    }

    func testShopStreetInfluenceStopsAtABreakInTheSurvey() throws {
        func edge(_ a:Double,_ b:Double) -> PublicSpace.Edge {
            .init(a:Point(a,0),b:Point(b,0),margin:5)
        }
        let rows = [edge(100,50),edge(50,-50),edge(112,170),edge(-50,-180)]
        let r = try XCTUnwrap(CivicFrontage.Reach(entrance:Point(0,5),use:.hospital,lowRise:false,streets:rows))
        XCTAssertGreaterThan(r.strength(from:Point(85,0),to:Point(50,0)),0.6)
        XCTAssertGreaterThan(r.strength(from:Point(-100,0),to:Point(-150,0)),0)
        XCTAssertEqual(r.strength(from:Point(116,0),to:Point(169,0)),0)
        XCTAssertEqual(r.strength(from:Point(10,22),to:Point(60,22)),0)
        XCTAssertNil(CivicFrontage.Reach(entrance:Point(105,5),use:.hospital,lowRise:false,streets:rows))
    }

    func testPedestrianArrivalAndVehicleGateCanFitIndependently() throws {
        let pad = PublicSpace(center:.zero,axis:Point(1,0),width:95,depth:80,datum:8,
                              gradeX:0,gradeZ:0,use:.garden,seed:21,town:nil,snowy:false,arid:false,exits:[])
        for side in [-1.0,1] {
            func place(_ kind:Facility, blocked:Bool = false) throws -> FacilitySite {
                let edge = PublicSpace.Edge(a:Point(-60,66*side),b:Point(60,66*side),margin:6)
                return try XCTUnwrap(FacilitySite.fit(pad,streets:[edge],jobs:0.48,density:0.84,
                    transit:0.4,industry:false,ground:{ _ in 7.8 },blocked:{ blocked && abs($0.x)>3.15 },
                    preference:{ use,_ in use==kind ? 1:0 }))
            }
            for kind in [Facility.hospital,.elementary,.middle,.high] {
                let site = try place(kind)
                let lane = try XCTUnwrap(site.sideAccess)
                XCTAssertEqual(lane.end,Point(lane.offset,60*side))
                XCTAssertGreaterThan(simd_distance(lane.end,site.entrance),4.05)
                if kind == .hospital { XCTAssertEqual(lane.offset,-side*4.3) }
                XCTAssertNil(try place(kind,blocked:true).sideAccess)
            }
        }
    }
}
