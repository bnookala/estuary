import XCTest
import simd
@testable import EstuaryKit

final class ParkVergeTests:XCTestCase {
    private let park = PublicSpace(center:.zero,axis:Point(1,0),width:80,depth:46,datum:7.24,
                                  gradeX:0,gradeZ:0,use:.garden,seed:41,town:nil,
                                  snowy:false,arid:false,exits:[52,52,35,35])

    func testCurbExtentsIncludeWalksButNotRoads() throws {
        let corners = [Point(-60,-40),Point(60,-40),Point(60,40),Point(-60,40)]
        let edges = corners.indices.map { i in
            CitySurvey.Graph.Segment(a:corners[(i+3)%4],b:corners[i],road:i,component:0,footpath:i==3)
        }
        let block = CitySurvey.Block(outline:corners.indices.map { .init(p:corners[$0],incoming:$0) },
            seed:41,era:1,direction:park.axis,field:.rural,center:.zero,style:3,park:false,industry:false)
        let graph = CitySurvey.Graph(segments:edges,occupied:[],components:[])
        let widths = [7.3,12.6,7.3,2.7]
        let front = HomeFrontage(graph,roads:4,widths:widths,
                                 mouths:StreetMouths(graph,widths:widths,network:nil))
        let lot = ParkVerge.boundary(block,frontage:front)
        let xs = lot.map { $0.p.x }, ys = lot.map { $0.p.y }
        XCTAssertEqual(try XCTUnwrap(xs.max()),54.7,accuracy:0.01)
        XCTAssertEqual(try XCTUnwrap(xs.min()),-54.7,accuracy:0.01)
        XCTAssertEqual(try XCTUnwrap(ys.min()),-31.4,accuracy:0.01)
        XCTAssertEqual(try XCTUnwrap(ys.max()),38.65,accuracy:0.01)
        var area = 0.0
        let grade = Point(0.018,-0.024)
        func ground(_ p:Point) -> Double { 8+simd_dot(grade,p) }
        for band in ParkVerge.strips(park,lot:lot) {
            ParkVerge.drape(band,ground:ground,blocked:{ _ in false }) { a,b,c,d,h,k in
                for p in [Point.zero,b,c,d] {
                    XCTAssertEqual(h+simd_dot(p,k),ground(a+p)+0.08,accuracy:0.001)
                }
                area += (b.x*c.y-c.x*b.y+c.x*d.y-d.x*c.y)/2
            }
        }
        XCTAssertEqual(area,109.4*70.05-80*46,accuracy:0.01)
    }

    func testLandscapedLotReachesBothTaperedCorners() {
        // The two wedges beyond 36 m still belong to this block.
        let lot = [Point(-123,-32),Point(117,-32),Point(90,32),Point(-100,32)].map {
            CitySurvey.Vertex(p:$0,incoming:0)
        }
        var area = 0.0
        for band in ParkVerge.strips(park,lot:lot,reach:nil) {
            ParkVerge.drape(band,ground:{ _ in 8 },blocked:{ _ in false }) { _,b,c,d,_,_ in
                area += (b.x*c.y-c.x*b.y+c.x*d.y-d.x*c.y)/2
            }
        }
        XCTAssertEqual(area,(240+190)*32-park.width*park.depth,accuracy:0.001)
        let clipped = ParkVerge.strips(park,lot:lot)
        XCTAssertTrue(clipped.flatMap { $0 }.allSatisfy { abs($0.p.x)<=76.001 })
    }

    func testMergeCoplanarLawnWithoutBridgingAReservedStrip() {
        let strip = [Point(-72,-12),Point(72,-12),Point(72,12),Point(-72,12)].map {
            CitySurvey.Vertex(p:$0,incoming:0)
        }
        func level(_ p:Point) -> Double { 15+0.012*p.x-0.023*p.y }
        var panels = 0
        ParkVerge.drape(strip,ground:level,blocked:{ _ in false }) { _,_,_,_,_,_ in panels += 1 }
        XCTAssertEqual(panels,1)
        var remaining = 0.0
        ParkVerge.drape(strip,ground:level,blocked:{ abs($0.x)<8 }) { a,b,c,d,h,slope in
            let side = a.x<0 ? -1.0:1.0
            for q in [Point.zero,b,c,d] {
                XCTAssertGreaterThanOrEqual((a+q).x*side,8)
                XCTAssertEqual(h+simd_dot(q,slope),level(a+q)+0.08,accuracy:0.0001)
            }
            remaining += (b.x*c.y-c.x*b.y+c.x*d.y-d.x*c.y)/2
        }
        XCTAssertGreaterThan(remaining,24*120)
        XCTAssertLessThanOrEqual(remaining,24*128)
    }

    func testSkewLotRespectsReservationsAndSlope() {
        let lot = [Point(-51,-35),Point(56,-40),Point(53,38),Point(-54,40)].map {
            CitySurvey.Vertex(p:$0,incoming:0)
        }
        var count = 0
        for band in ParkVerge.strips(park,lot:lot) {
            ParkVerge.drape(band,ground:{ _ in 7 },blocked:{ $0.x>17 }) { a,b,c,d,_,_ in
                count += 1
                for p in [a,a+b,a+c,a+d] { XCTAssertLessThanOrEqual(p.x,17) }
            }
            ParkVerge.drape(band,ground:{ 20+$0.y*0.12 },blocked:{ _ in false }) { _,_,_,_,_,_ in
                XCTFail("Steep sites should retain their natural ground")
            }
        }
        XCTAssertGreaterThan(count,0)
    }
}
