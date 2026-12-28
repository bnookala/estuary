import XCTest
import simd
@testable import EstuaryKit

final class CivicApproachTests: XCTestCase {
    private func rectangle() -> [PublicSpace.Edge] {
        let corners = [Point(-70,-80),Point(70,-80),Point(70,80),Point(-70,80)]
        return corners.indices.map {
            PublicSpace.Edge(a:corners[$0],b:corners[($0+1)%4],margin:6)
        }
    }

    private func school(_ side:Double) throws -> FacilitySite {
        let pad = PublicSpace(center:.zero,axis:Point(1,0),width:96,depth:70,datum:8,
                              gradeX:0,gradeZ:0,use:.garden,seed:21,town:nil,snowy:false,arid:false,exits:[])
        let edges = rectangle()
        return try XCTUnwrap(FacilitySite.fit(pad,streets:[edges[side<0 ? 0:2]],perimeter:edges,
            jobs:0.48,density:0.84,transit:0.4,industry:false,ground:{ _ in 7.8 },blocked:{ _ in false },
            preference:{ use,_ in use == .elementary ? 1:0 }))
    }

    func testGateRowsClearTheDropOffAndSidewalkOnBothFrontages() throws {
        for side in [-1.0,1] {
            let site = try school(side)
            let lane = try XCTUnwrap(site.sideAccess)
            XCTAssertEqual(site.avenueTrees.count,6)
            XCTAssertEqual(site.avenueTrees,try school(side).avenueTrees)
            for p in site.avenueTrees {
                XCTAssertGreaterThan(abs(p.x-lane.offset),6.1)
                XCTAssertGreaterThan(abs(p.x),4.4)
                XCTAssertGreaterThan(side*p.y,38)
                XCTAssertLessThan(side*p.y,70)
            }
        }
    }

    func testRightsOfWayAndReservedLandCanRemoveEitherRow() throws {
        var site = try school(1)
        let edges = rectangle()
        let other = PublicSpace.Edge(a:Point(7,30),b:Point(7,79),margin:5)
        site.surveyApproach(streets:edges+[other],perimeter:edges,ground:{ _ in 7.8 },blocked:{ _ in false })
        XCTAssertEqual(site.avenueTrees.count,3)
        XCTAssertTrue(site.avenueTrees.allSatisfy { $0.x<0 })
        site.surveyApproach(streets:edges+[other],perimeter:edges,ground:{ _ in 7.8 },blocked:{ $0.x<0 })
        XCTAssertTrue(site.avenueTrees.isEmpty)
        site.surveyApproach(streets:edges,perimeter:[],ground:{ _ in 7.8 },blocked:{ _ in false })
        XCTAssertTrue(site.avenueTrees.isEmpty)
    }
}
