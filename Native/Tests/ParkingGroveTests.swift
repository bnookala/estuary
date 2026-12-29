import XCTest
import simd
@testable import EstuaryKit

final class ParkingGroveTests:XCTestCase {
    private func trees(_ facing:Double, depth:Double = 48, slope:Double = 0.25, halfWidth:Double = 60,
                       use:Facility = .parking, existing:[(point:Point,radius:Double)] = [],
                       clear:(Point,Double)->Bool = { _,_ in true }) -> [ParkingGrove.Tree] {
        let pad = PublicSpace(center:.zero,axis:Point(1,0),width:82,depth:36,datum:8.24,
                              gradeX:0,gradeZ:0,use:.garden,seed:11,town:nil,snowy:false,arid:false,exits:[])
        let site = FacilitySite(pad:pad,use:use,facing:facing,entrance:Point(0,facing*26))
        let z = 18+depth, x = halfWidth
        let corners = [Point(-x,-z+x*slope),Point(x,-z-x*slope),
                       Point(x,z+x*slope),Point(-x,z-x*slope)]
        let lot:CitySurvey.Polygon = corners.indices.map { .init(p:corners[$0],incoming:$0) }
        return ParkingGrove.trees(site,lot:lot,existing:existing,clear:clear)
    }

    func testFollowsSkewRearFrontageAndPreservesAccess() {
        for side in [-1.0,1] {
            let grove = trees(side)
            XCTAssertEqual(grove,trees(side))
            XCTAssertGreaterThanOrEqual(grove.count,3)
            for (i,tree) in grove.enumerated() {
                let y = -side*tree.point.y
                XCTAssertGreaterThanOrEqual(y-tree.radius,18+5)
                XCTAssertLessThanOrEqual(abs(tree.point.x)+tree.radius,41)
                XCTAssertLessThan(y+tree.radius,66+tree.point.x*0.25)
                for other in grove.prefix(i) {
                    XCTAssertGreaterThanOrEqual(simd_distance(tree.point,other.point),tree.radius+other.radius+1)
                }
            }
        }
    }

    func testBroadWedgeRetainsOriginalTreesAndAnOpeningBetweenGroves() {
        for side in [-1.0,1] {
            let primary = trees(side,depth:62,slope:0.16,halfWidth:105,
                                clear:{ p,_ in p.x >= -37 && p.x<=6 })
            let all = trees(side,depth:62,slope:0.16,halfWidth:105)
            XCTAssertGreaterThanOrEqual(primary.count,3)
            XCTAssertEqual(Array(all.prefix(primary.count)),primary)
            let added = all.dropFirst(primary.count)
            XCTAssertGreaterThanOrEqual(added.count,3)
            XCTAssertLessThanOrEqual(added.count,6)
            XCTAssertTrue(added.contains { abs($0.point.x)>41 })
            for tree in added {
                XCTAssertGreaterThanOrEqual(-side*tree.point.y-tree.radius,18+5)
                XCTAssertLessThan(-side*tree.point.y+tree.radius,80+tree.point.x*0.16)
                for first in primary {
                    XCTAssertGreaterThanOrEqual(simd_distance(first.point,tree.point),first.radius+10)
                }
            }
        }
    }

    func testOnlyOpenRearLawnsCanSupportAGroup() throws {
        XCTAssertTrue(trees(1,depth:13,slope:0).isEmpty)
        XCTAssertTrue(trees(1,use:.hotel).isEmpty)
        XCTAssertTrue(trees(1,clear:{ _,_ in false }).isEmpty)
        let first = try XCTUnwrap(trees(1).first)
        let rest = trees(1,existing:[(first.point,4)])
        XCTAssertFalse(rest.isEmpty)
        for tree in rest {
            XCTAssertGreaterThanOrEqual(simd_distance(tree.point,first.point),tree.radius+5)
        }
    }
}
