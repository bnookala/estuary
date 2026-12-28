import XCTest
import simd
@testable import EstuaryKit

final class StreetWallSetbackTests:XCTestCase {
    private func terrace(_ previous:StreetWallSetback.Neighbour? = nil,
                         width:Double = 22,depth:Double = 26,height:Double = 23.25,
                         floors:Double = 4) -> StreetWallSetback? {
        StreetWallSetback.fit(center:.zero,axis:Point(0.6,0.8),width:width,
                             depth:depth,height:height,streetFloors:floors,previous:previous)
    }

    func testLowerNeighbourInformsStreetWallAndSetback() throws {
        for sign in [-1.0,1] {
            let previous = StreetWallSetback.Neighbour(center:Point(0.6,0.8)*(sign*22),width:16,height:10.1)
            let step = try XCTUnwrap(terrace(previous))
            XCTAssertEqual(step.wall,10.25,accuracy:0.01)
            XCTAssertLessThan(step.side*sign,0)
            XCTAssertEqual(abs(step.side)+step.width/2,11,accuracy:0.001)
            XCTAssertGreaterThan(step.rear,0)
            XCTAssertEqual(step.rear+step.depth/2,13,accuracy:0.001)
        }
    }

    func testSurveyOrderCannotChooseWhichNeighbourGetsLight() throws {
        let axis = Point(0.6,0.8)
        let left = StreetWallSetback.Neighbour(center:axis*(-15),width:14,height:10.25)
        let right = StreetWallSetback.Neighbour(center:axis*16,width:14,height:13.5)
        func fit(_ a:StreetWallSetback.Neighbour?,_ b:StreetWallSetback.Neighbour?) throws -> StreetWallSetback {
            try XCTUnwrap(StreetWallSetback.fit(center:.zero,axis:axis,width:13,depth:20,height:20,
                streetFloors:6,previous:a,next:b))
        }
        let both = try fit(left,right), reverse = try fit(right,left)
        XCTAssertEqual(both.width,10,accuracy:0.001)
        XCTAssertEqual(both.side,0)
        XCTAssertEqual(both.wall,13.5)
        XCTAssertEqual(reverse.width,both.width)
        XCTAssertEqual(reverse.wall,both.wall)
        let onlyNext = try fit(nil,right), onlyPrevious = try fit(right,nil)
        XCTAssertLessThan(onlyNext.side,0)
        XCTAssertEqual(onlyNext.side,onlyPrevious.side)
        XCTAssertEqual(onlyNext.width,onlyPrevious.width)
        XCTAssertEqual(onlyNext.wall,onlyPrevious.wall)
    }

    func testClippedNeighbourStillLeavesTwoFloorsAboveCornice() throws {
        let low = StreetWallSetback.Neighbour(center:Point(-15,0),width:14,height:10.25)
        let clipped = StreetWallSetback.Neighbour(center:Point(15,0),width:14,height:15.5)
        let plan = try XCTUnwrap(StreetWallSetback.fit(center:.zero,axis:Point(1,0),
            width:15,depth:20,height:22,streetFloors:4,previous:low,next:clipped))
        XCTAssertEqual(plan.wall,13.5)
        XCTAssertEqual(plan.side,0)
        XCTAssertGreaterThanOrEqual(22-plan.wall,6.5)
    }

    func testDifferentRooflinesReserveTheLedgeForTheLowerNeighbour() throws {
        let axis = Point(0.6,0.8)
        for sign in [-1.0,1] {
            let low = StreetWallSetback.Neighbour(center:axis*(20*sign),width:16,height:13.5)
            let high = StreetWallSetback.Neighbour(center:axis*(-20*sign),width:17,height:23.25)
            let reference = try XCTUnwrap(terrace(low,height:36.25))
            for (a,b) in [(low,high),(high,low)] {
                let plan = try XCTUnwrap(StreetWallSetback.fit(center:.zero,axis:axis,
                    width:22,depth:26,height:36.25,streetFloors:4,previous:a,next:b))
                XCTAssertEqual(plan.wall,13.5)
                XCTAssertEqual(plan.side,reference.side)
                XCTAssertEqual(plan.width,reference.width)
                XCTAssertEqual(plan.rear,reference.rear)
                XCTAssertEqual(plan.width/2-sign*plan.side,11,accuracy:0.001)
            }
        }
    }

    func testSimilarNeighboursShareTheLedgeWithoutPinchingRoofBays() throws {
        for width in stride(from:13.0,through:36.0,by:0.5) {
            let offset = width/2+9
            let a = StreetWallSetback.Neighbour(center:Point(-offset,0),width:16,height:13.5)
            let b = StreetWallSetback.Neighbour(center:Point(offset,0),width:16,height:16.75)
            let plan = try XCTUnwrap(StreetWallSetback.fit(center:.zero,axis:Point(1,0),
                width:width,depth:19,height:26.5,streetFloors:3,previous:a,next:b))
            XCTAssertEqual(plan.wall,16.75)
            XCTAssertEqual(plan.side,0)
            XCTAssertLessThan(plan.width,width)
            XCTAssertGreaterThanOrEqual(plan.width+0.001,max(10,0.7*width))
            let bay = plan.width/3
            for i in 0..<3 {
                let roof = ShopFront.roofBay(width:bay,depth:plan.depth,height:26.5,
                    ceiling:30,seed:7,index:i,industrial:false)
                XCTAssertLessThanOrEqual(roof.width,bay)
                XCTAssertLessThanOrEqual(abs(roof.shift)+roof.depth/2,plan.depth/2)
            }
        }
    }

    func testUpperStoreysCannotRepeatTheShopEntrance() {
        let style = FacadeStyle.make(use:.shop,neighborhood:.downtown,seed:27,
                                     overrides:.init(entrance:.shopfront))
        let base = Int(-style.encoded().x), upper = Int(-style.encoded(upper:true).x)
        let doors = (7<<8) | (1<<14)
        XCTAssertEqual(base & doors,(3<<8) | (1<<14))
        XCTAssertEqual(upper,base & ~doors)
    }

    func testIsolatedAndConstrainedPlotsKeepTheirRoofEnvelope() throws {
        XCTAssertNil(terrace(width:12))
        XCTAssertNil(terrace(depth:12))
        XCTAssertNil(terrace(height:13.5))
        XCTAssertNil(terrace(height:43,floors:11))
        XCTAssertNil(terrace(height:60))
        let neighbour = StreetWallSetback.Neighbour(center:Point(60,80),width:16,height:10.1)
        let distant = try XCTUnwrap(terrace(neighbour,height:33))
        XCTAssertEqual(distant.side,0)
        XCTAssertEqual(distant.wall,16.75)
        for parents in 1...3 {
            let bay = distant.width/Double(parents)
            for seed:UInt32 in 1...64 {
                let roof = ShopFront.roofBay(width:bay,depth:distant.depth,height:33,ceiling:36,
                                             seed:seed,index:parents-1,industrial:false)
                XCTAssertLessThanOrEqual(roof.width,bay)
                XCTAssertLessThanOrEqual(abs(roof.shift)+roof.depth/2,distant.depth/2)
                XCTAssertLessThanOrEqual(roof.height,3)
            }
        }
    }
}
