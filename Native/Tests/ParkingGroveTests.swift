import XCTest
import simd
@testable import EstuaryKit

final class ParkingGroveTests:XCTestCase {
    private func trees(_ facing:Double, depth:Double = 48, slope:Double = 0.25,
                       use:Facility = .parking, existing:[(point:Point,radius:Double)] = [],
                       clear:(Point,Double)->Bool = { _,_ in true }) -> [ParkingGrove.Tree] {
        let pad = PublicSpace(center:.zero,axis:Point(1,0),width:82,depth:36,datum:8.24,
                              gradeX:0,gradeZ:0,use:.garden,seed:11,town:nil,snowy:false,arid:false,exits:[])
        let site = FacilitySite(pad:pad,use:use,facing:facing,entrance:Point(0,facing*26))
        let z = 18+depth
        let corners = [Point(-60,-z+60*slope),Point(60,-z-60*slope),
                       Point(60,z+60*slope),Point(-60,z-60*slope)]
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
