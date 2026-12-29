import XCTest
@testable import EstuaryKit

final class StreetGreenwayTests:XCTestCase {
    private func loop(shoulder:Double = 33, length:Double = 155, width:Double = 7.5,
                      offset:Double = 4, clearance:Double = 18, missing:Int? = nil, mirror:Double = 1) -> [Int]? {
        typealias Arm = ApproachIndex.Arm
        var graph = [Point:[Arm]]()
        func street(_ id:Int,_ a:Point,_ b:Point,_ w:Double = 7.5) {
            if missing==id { return }
            graph[a,default:[]].append(Arm(point:b,index:id,width:w))
            graph[b,default:[]].append(Arm(point:a,index:id,width:w))
        }
        let a = Point.zero, b = Point(80,0)
        let near = Point(0,-offset*mirror), neck = Point(0,clearance*mirror)
        let far = Point(length,shoulder*mirror), side = Point(length,0)
        street(0,a,b,width)
        street(1,a,neck)
        street(2,neck,far,11.3)
        street(3,far,side)
        street(4,side,b)
        street(5,a,near)
        street(6,near,near-Point(80,0),10.2)
        street(7,b,b-Point(0,60*mirror))
        return ApproachIndex.greenway(from:a,to:b,via:0) { graph[$0] ?? [] }
    }

    func testShortWalkHasASurvivingRouteAroundTheSliver() {
        XCTAssertEqual(loop(),[1,2,3,4])
        XCTAssertEqual(loop(mirror:-1),[1,2,3,4])
        for edge in [1,2,3,4,5,7] { XCTAssertNil(loop(missing:edge)) }
        // An unrelated tee on the cross street is not a prerequisite.
        XCTAssertEqual(loop(missing:6),[1,2,3,4])
    }

    func testKeepCollectingStreetsAndUsableFrontage() {
        XCTAssertNil(loop(width:10))
        XCTAssertEqual(loop(offset:22),[1,2,3,4])
        XCTAssertNil(loop(shoulder:43))
        XCTAssertNil(loop(length:179))
    }

    func testWalkMustFitBesideAnUpgradedCollectorAtBothEnds() {
        for mirror in [-1.0,1.0] {
            XCTAssertNil(loop(shoulder:18,clearance:6,mirror:mirror))
            XCTAssertNil(loop(shoulder:2,clearance:16,mirror:mirror))
            XCTAssertEqual(loop(shoulder:22,clearance:14,mirror:mirror),[1,2,3,4])
        }
    }

    func testDirectReturnMustMeetTheSameCollector() {
        typealias Arm = ApproachIndex.Arm
        let a = Point.zero, b = Point(82,0)
        let neck = Point(0,22), end = Point(82,24)
        var graph = [Point:[Arm]]()
        func road(_ i:Int,_ p:Point,_ q:Point,_ width:Double = 7) {
            graph[p,default:[]].append(Arm(point:q,index:i,width:width))
            graph[q,default:[]].append(Arm(point:p,index:i,width:width))
        }
        road(0,a,b)
        road(1,a,neck)
        road(2,neck,end,11)
        road(3,b,Point(164,0))
        road(4,a,Point(0,-54))
        road(5,b,Point(82,-76))
        func route() -> [Int]? {
            ApproachIndex.greenway(from:a,to:b,via:0) { graph[$0] ?? [] }
        }
        XCTAssertNil(route())
        road(6,b,end)
        XCTAssertEqual(route(),[1,2,6])
    }
}
