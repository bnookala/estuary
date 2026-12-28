import XCTest
import simd
@testable import EstuaryKit

final class BlockFrontageTests: XCTestCase {
    private func walls(_ points:[Point],margin:Double) -> [BlockFrontage.Wall] {
        points.indices.map { i in
            let a = points[i], delta = points[(i+1)%points.count]-a
            let axis = simd_normalize(delta)
            return .init(a:a,axis:axis,inward:Point(-axis.y,axis.x),
                         length:simd_length(delta),margin:margin,age:1)
        }
    }

    func testRuralLandAndFringeRequireMoreThanAStationOrJobs() {
        XCTAssertFalse(BlockFrontage.urban(density:0.29,jobs:1,walk:1,fringe:0))
        XCTAssertFalse(BlockFrontage.urban(density:0.81,jobs:1,walk:1,fringe:0.62))
        XCTAssertFalse(BlockFrontage.urban(density:0.63,jobs:0.05,walk:0,fringe:0))
        XCTAssertTrue(BlockFrontage.urban(density:0.65,jobs:0.46,walk:0,fringe:0))
        XCTAssertTrue(BlockFrontage.urban(density:0.66,jobs:0,walk:0.82,fringe:0))
        XCTAssertTrue(BlockFrontage.urban(density:0.82,jobs:0,walk:0,fringe:0))
    }

    func testSkewStreetMayUseOnlyTheDeepEndOfTheBlock() throws {
        for (left,right) in [(45.0,125.0),(125.0,45.0)] {
            let edges = walls([Point(0,0),Point(135,0),Point(135,right),Point(0,left)],margin:6)
            let extra = try XCTUnwrap(BlockFrontage.secondStreet(edges,primary:0))
            XCTAssertEqual(extra.side,2)
            XCTAssertEqual(extra.limit.inward,edges[0].inward)
            XCTAssertEqual(extra.limit.a,edges[0].a)
            XCTAssertEqual(extra.limit.margin,BlockFrontage.singleDepth+2)
            let wall = edges[extra.side]
            let mid = wall.a+wall.axis*wall.length*0.5+wall.inward*8
            let fit = try XCTUnwrap(BlockFrontage.corner(edges+[extra.limit],start:mid,axis:wall.axis,
                normal:wall.inward,width:38,setback:1,limit:45))
            for x in [-fit.1/2,fit.1/2] {
                for z in [1.0,fit.2+1] {
                    let p = fit.0+wall.axis*x+wall.inward*z
                    XCTAssertGreaterThanOrEqual(p.y,BlockFrontage.singleDepth+2)
                }
            }
        }
    }

    func testSmallCornerDoesNotInheritAFullBlockHeightBonus() {
        let narrow = BlockFrontage.roofLimit(width:10,depth:19,storeys:5,jobs:0.29)
        XCTAssertEqual(narrow,13.5)
        let broad = BlockFrontage.roofLimit(width:20,depth:20,storeys:5,jobs:0.29)
        XCTAssertGreaterThan(broad,narrow)
        let downtown = BlockFrontage.roofLimit(width:20,depth:20,storeys:5,jobs:0.9)
        XCTAssertGreaterThan(downtown,broad)
    }

    func testInsufficientFrontageLeavesExistingGardensAlone() {
        let shallow = walls([Point(0,0),Point(150,0),Point(150,64),Point(0,52)],margin:6)
        let short = walls([Point(0,0),Point(23,0),Point(23,101),Point(0,94)],margin:6)
        let triangle = walls([Point(0,0),Point(120,0),Point(120,95)],margin:6)
        for edges in [shallow,short,triangle] {
            XCTAssertNil(BlockFrontage.secondStreet(edges,primary:0))
        }
    }

    func testVacantTriangleUsesCollectorEvenWhenArterialIsLonger() {
        let p = [Point(0,0),Point(42,0),Point(-38,140)]
        let collector = walls(p,margin:7.65), arterial = walls(p,margin:9.5)
        XCTAssertGreaterThan(arterial[1].length,collector[2].length)
        XCTAssertEqual(BlockFrontage.vacantSide([collector[0],arterial[1],collector[2]],primary:0),2)
        XCTAssertNil(BlockFrontage.vacantSide(arterial,primary:0))
        let broad = walls([Point(0,0),Point(135,0),Point(135,125),Point(0,45)],margin:8.3)
        XCTAssertNil(BlockFrontage.secondStreet(broad,primary:0))
    }

    func testAdditionalDoorCannotUsePathOrArterialAsDriveway() {
        for w in [2.7,7.2,11.3,12.6,15] {
            let graph = CitySurvey.Graph(segments:[
                .init(a:Point(0,0),b:Point(100,0),road:0,component:0,footpath:w==2.7)
            ],occupied:[],components:[])
            let mouths = StreetMouths(graph,widths:[w],network:.init(regional:[]))
            let face = HomeFrontage(graph,roads:1,widths:[w],mouths:mouths)
            let gap = face.gap(0,from:Point(50,13),inward:Point(0,1),width:3,infill:true)
            XCTAssertEqual(gap != nil,w==7.2 || w==11.3)
        }
    }

    func testCornerRetainsStreetLineAndClipsBothEndsWithinOriginalGrant() throws {
        // Turn and translate the block to catch accidental world-axis clipping.
        let start = Point(1409,-14870)
        for theta in [0.0,0.66,1.73,4.21] {
            let u = Point(cos(theta),sin(theta)), v = Point(-u.y,u.x)
            func at(_ x:Double,_ z:Double) -> Point { start+u*x+v*z }
            for slope in [-1.0,1.0] {
                for cross in [7.0,17,22] {
                    let edges = walls([at(-12,-7),at(12,-7),at(12,cross+12*slope),
                                       at(-12,cross-12*slope)],margin:1)
                    let fit = BlockFrontage.corner(edges,start:start,axis:u,normal:v,
                                                    width:20,setback:1.5,limit:21)
                    if cross==7 { XCTAssertNil(fit); continue }
                    let (center,width,depth) = try XCTUnwrap(fit)
                    XCTAssertEqual(depth,cross==17 ? 11:18)
                    XCTAssertGreaterThanOrEqual(width,7.5)
                    XCTAssertEqual(simd_dot(center-start,v),0,accuracy:1e-8)
                    XCTAssertLessThanOrEqual(abs(simd_dot(center-start,u))+width/2,10+1e-8)
                    for x in [-width/2,width/2] {
                        for z in [1.5,depth+1.5] {
                            let p = center+u*x+v*z
                            for edge in edges {
                                XCTAssertGreaterThanOrEqual(simd_dot(p-edge.a,edge.inward),edge.margin-1e-8)
                            }
                        }
                    }
                }
            }
        }
    }
}
