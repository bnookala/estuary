import XCTest
import simd
@testable import EstuaryKit

final class PavementSetbacksTests: XCTestCase {
    typealias Pad = PavementSetbacks.Pad

    func testLawnMeetsTheCurbButFoundationsAndTreesKeepTheirMargin() {
        for angle in [0.0,0.83,2.86,4.95] {
            let axis = Point(cos(angle),sin(angle)), n = Point(-axis.y,axis.x)
            let p = Point(-246.1,127.93)
            var layout = PavementSetbacks()
            layout.street(p-axis*30,p+axis*30,halfWidth:7.8)
            for side in [n,-n] {
                XCTAssertTrue(layout.contains(p+side*8.7))
                XCTAssertFalse(layout.paved(p+side*7.8))
                XCTAssertTrue(layout.paved(p+side*7.7))
            }
            XCTAssertTrue(layout.paved(p+axis*30.5))
            XCTAssertFalse(layout.paved(p+axis*30.8))
        }
    }

    func testLawnDoesNotEnterATurningHead() {
        var layout = PavementSetbacks()
        layout.court(TurningCourt(center:.zero,axis:Point(0,1),radius:15,streetWidth:7,
                                 industrial:false,grade:.zero))
        let n = Point(0.8,-0.6)
        XCTAssertTrue(layout.paved(n*14.9))
        XCTAssertFalse(layout.paved(n*15))
        XCTAssertTrue(layout.contains(n*15.9))
    }

    func testRealignmentCanUseTheGardenButNeverTheLotBehindIt() throws {
        var layout = PavementSetbacks()
        layout.street(Point(-40,0),Point(40,0),halfWidth:5)
        let house = Pad(center:Point(0,3),width:14,depth:12)
        let u = Point(1,0)
        XCTAssertNil(layout.fit(house,along:u))
        XCTAssertNil(layout.fit(house,along:u,lotDepth:13))
        let pad = try XCTUnwrap(layout.fit(house,along:u,lotDepth:19))
        XCTAssertGreaterThanOrEqual(pad.center.y-pad.depth/2,6)
        XCTAssertLessThanOrEqual(pad.center.y+pad.depth/2,16.0001)
        XCTAssertEqual(pad.width,house.width)
        let clear = Pad(center:Point(0,22),width:14,depth:12)
        XCTAssertEqual(layout.fit(clear,along:u,lotDepth:30)?.center,clear.center)
    }

    func testSkewStreetTrimsOnlyTheEncroachingFace() throws {
        // Rotate the same grant through every quadrant and reverse the
        // road's survey direction. Neither changes the required setback.
        for i in 0..<16 {
            let angle = Double(i)*Double.pi/8
            let u = Point(cos(angle),sin(angle)), n = Point(-u.y,u.x)
            let origin = Point(127.8,-320.2)
            var layout = PavementSetbacks()
            let axis = simd_normalize(u+n*0.05)
            let line = i%2==0 ? axis*92:axis*(-92)
            layout.street(origin-line,origin+line,halfWidth:5)
            let p = Pad(center:origin+n*12,width:18,depth:23)
            let updated = try XCTUnwrap(layout.fit(p,along:u))
            XCTAssertEqual(updated.width,18,accuracy:1e-6)
            XCTAssertLessThan(updated.depth,p.depth-5)
            XCTAssertGreaterThan(updated.depth,16)
            let rear = updated.center+n*(updated.depth/2)
            XCTAssertLessThan(simd_distance(rear,p.center+n*11.5),1e-6)
            for x in [-9.0,9.0] {
                let face = updated.center+u*x-n*(updated.depth/2)
                XCTAssertGreaterThan(simd_dot(face-origin,Point(-axis.y,axis.x)),6)
            }
        }
    }

    func testIntersectionCanTrimTwoFacesAndRejectAnUnusableLot() throws {
        var layout = PavementSetbacks()
        layout.street(Point(-100,0),Point(100,0),halfWidth:5)
        layout.street(Point(0,100),Point(0,-100),halfWidth:5)
        let p = Pad(center:Point(12,13),width:20,depth:20)
        let updated = try XCTUnwrap(layout.fit(p,along:Point(1,0)))
        XCTAssertGreaterThan(updated.center.x-updated.width/2,6)
        XCTAssertGreaterThan(updated.center.y-updated.depth/2,6)
        XCTAssertNil(layout.fit(.init(center:.zero,width:9,depth:9),along:Point(1,0)))
    }

    func testTurningCourtKeepsClearDiagonalLots() throws {
        var layout = PavementSetbacks()
        layout.court(TurningCourt(center:.zero,axis:Point(0,1),radius:15,streetWidth:7,
                                 industrial:false,grade:.zero))
        let p = Pad(center:Point(19,19),width:14,depth:14)
        let updated = try XCTUnwrap(layout.fit(p,along:Point(1,0)))
        XCTAssertEqual(updated.center,p.center)
        XCTAssertEqual(updated.width,p.width)
        XCTAssertEqual(updated.depth,p.depth)
        let front = try XCTUnwrap(layout.fit(.init(center:Point(1,20),width:14,depth:18),along:Point(1,0)))
        XCTAssertGreaterThan(front.center.y-front.depth/2,16)
        XCTAssertNil(layout.fit(.init(center:Point(1,2),width:14,depth:18),along:Point(1,0)))
    }

    func testFreightCourtLeavesUsableLandBehindTheHammerhead() throws {
        let u = Point(0.8,0.6), v = Point(-u.y,u.x)
        let head = try XCTUnwrap(TurningCourt.fit(center:.zero,axis:v,width:7,industrial:true,
                                                   ground:{ _ in 0 },blocked:{ _ in false }))
        var layout = PavementSetbacks()
        layout.court(head)
        let pad = Pad(center:v*16,width:30,depth:14)
        let shed = try XCTUnwrap(layout.fit(pad,along:u))
        XCTAssertGreaterThan(simd_dot(v,shed.center)-shed.depth/2,head.depth/2+1)
        XCTAssertEqual(shed.width,pad.width)
        XCTAssertGreaterThan(shed.depth,13)
        let corner = Pad(center:u*27+v*14,width:12,depth:14)
        let shop = try XCTUnwrap(layout.fit(corner,along:u))
        XCTAssertGreaterThan(simd_dot(u,shop.center)-shop.width/2,head.radius+1)
    }
}
