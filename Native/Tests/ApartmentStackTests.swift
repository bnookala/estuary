import XCTest
import simd
@testable import EstuaryKit

final class ApartmentStackTests:XCTestCase {
    private let epsilon = 0.00001

    func testSmallUpperPlatesKeepTheOriginalSingleSetback() {
        for (w,d,h) in [(17.99,24.0,39.5),(35,13.99,39.5),(35,21,23.24)] {
            let step = StreetWallSetback(wall:10.25,width:w,depth:d,side:1.8,rear:2.1)
            for seed:UInt32 in 0..<32 {
                XCTAssertNil(ApartmentStack.fit(step,height:h,seed:seed))
            }
        }
    }

    func testFirstCornerFacesLowNeighbourAcrossAnAngledStreetFront() throws {
        let axis = Point(0.6,0.8)
        for sign in [-1.0,1.0] {
            let low = StreetWallSetback.Neighbour(center:axis*(sign*28),width:18,height:13.5)
            let high = StreetWallSetback.Neighbour(center:axis*(-sign*28),width:18,height:36.25)
            for (a,b) in [(low,high),(high,low)] {
                let step = try XCTUnwrap(StreetWallSetback.fit(center:.zero,axis:axis,width:36,depth:24,
                    height:42.75,streetFloors:4,previous:a,next:b))
                XCTAssertEqual(step.wall,13.5)
                let stack = try XCTUnwrap(ApartmentStack.fit(step,height:42.75,seed:11))
                let cuts = stack.wings.filter { $0.bottom>step.wall }.sorted { $0.bottom<$1.bottom }
                XCTAssertEqual(cuts.count,2)
                let first = try XCTUnwrap(cuts.first), last = try XCTUnwrap(cuts.last)
                XCTAssertLessThan(first.bottom,last.bottom)
                XCTAssertGreaterThan(first.x*sign,0)
                XCTAssertLessThan(last.x*sign,0)
                XCTAssertGreaterThan(first.z,0)
                let deck = try XCTUnwrap(stack.terrace)
                XCTAssertEqual(deck.level,first.bottom)
                XCTAssertEqual(deck.x,first.x)
                XCTAssertFalse(deck.facesRear)
            }
        }
    }

    private func checkPlate(_ stack:ApartmentStack,_ step:StreetWallSetback,height:Double) {
        let parts = [stack.crown]+stack.wings
        XCTAssertGreaterThanOrEqual(stack.crown.width,12-epsilon)
        XCTAssertEqual(stack.crown.top,height)
        XCTAssertEqual(stack.crown.bottom,step.wall)
        let bases = parts.filter { $0.bottom==step.wall }
        XCTAssertEqual(bases.reduce(0) { $0+$1.width*$1.depth },step.width*step.depth,accuracy:epsilon)
        for (index,v) in parts.enumerated() {
            XCTAssertGreaterThan(v.width,0)
            XCTAssertGreaterThan(v.depth,0)
            XCTAssertLessThanOrEqual(abs(v.x)+v.width/2,step.width/2+epsilon)
            XCTAssertLessThanOrEqual(abs(v.z)+v.depth/2,step.depth/2+epsilon)
            XCTAssertGreaterThanOrEqual(v.bottom,step.wall)
            XCTAssertGreaterThanOrEqual(v.top-v.bottom,3.25-epsilon)
            XCTAssertLessThanOrEqual(v.top,height)
            for level in [v.bottom,v.top] where level != height {
                let floors = (level-step.wall)/3.25
                XCTAssertEqual(floors,floors.rounded(),accuracy:epsilon)
            }
            if v.bottom>step.wall {
                XCTAssertTrue(parts.contains { base in
                    abs(base.top-v.bottom)<epsilon &&
                    abs(base.x-v.x)+v.width/2<=base.width/2+epsilon &&
                    abs(base.z-v.z)+v.depth/2<=base.depth/2+epsilon
                })
            }
            for other in parts.prefix(index) {
                let separateX = abs(other.x-v.x)+epsilon >= (other.width+v.width)/2
                let separateZ = abs(other.z-v.z)+epsilon >= (other.depth+v.depth)/2
                let separateY = other.top<=v.bottom || v.top<=other.bottom
                XCTAssertTrue(separateX || separateZ || separateY)
            }
        }
        guard let deck = stack.terrace else { return }
        XCTAssertGreaterThanOrEqual(deck.width,5)
        XCTAssertGreaterThanOrEqual(deck.depth,4.5)
        XCTAssertLessThan(deck.level+1.6,height)
        XCTAssertTrue(parts.contains { base in
            base.top==deck.level && abs(base.x-deck.x)+deck.width/2<=base.width/2+epsilon &&
            abs(base.z-deck.z)+deck.depth/2<=base.depth/2+epsilon
        })
        for v in parts where v.top>deck.level {
            let clearX = abs(v.x-deck.x)+epsilon >= (v.width+deck.width)/2
            let clearZ = abs(v.z-deck.z)+epsilon >= (v.depth+deck.depth)/2
            XCTAssertTrue(clearX || clearZ)
        }
    }

    func testPairedWingsCanGiveTheGardenToEitherFrontage() throws {
        let step = StreetWallSetback(wall:13.5,width:38,depth:22,side:1.8,rear:2.1)
        var front = false, rear = false
        for seed:UInt32 in 256..<304 {
            let stack = try XCTUnwrap(ApartmentStack.fit(step,height:42.75,seed:seed))
            checkPlate(stack,step,height:42.75)
            let deck = try XCTUnwrap(stack.terrace)
            XCTAssertEqual(deck.facesRear,deck.z>0)
            let wing = try XCTUnwrap(stack.wings.first { $0.bottom==deck.level && $0.x==deck.x })
            XCTAssertEqual(abs(wing.z-deck.z),(wing.depth+deck.depth)/2,accuracy:epsilon)
            XCTAssertEqual(wing.z<0,deck.facesRear)
            front = front || !deck.facesRear
            rear = rear || deck.facesRear
        }
        XCTAssertTrue(front && rear)
    }

    func testPlatesHaveSupportClearTerracesAndRepeatableVariety() throws {
        var patterns = Set<[Double]>()
        var front = false, rear = false, single = false, paired = false
        for (w,d,h) in [(18.0,14.0,23.25),(22,17,32.4),(24,22,29.75),(31,30,40.6),(52,23,42.75)] {
            let step = StreetWallSetback(wall:10.25,width:w,depth:d,side:0,rear:2.1)
            for seed:UInt32 in 0..<48 {
                guard let stack = ApartmentStack.fit(step,height:h,seed:seed) else { continue }
                checkPlate(stack,step,height:h)
                let repeatStack = try XCTUnwrap(ApartmentStack.fit(step,height:h,seed:seed))
                func shape(_ plan:ApartmentStack) -> [Double] {
                    ([plan.crown]+plan.wings).flatMap { [$0.x,$0.z,$0.width,$0.depth,$0.bottom,$0.top] }
                }
                XCTAssertEqual(shape(stack),shape(repeatStack))
                if w==31 { patterns.insert(shape(stack)) }
                single = single || stack.wings.count==2
                paired = paired || stack.wings.count==4
                front = front || stack.wings.contains { $0.z>0 }
                rear = rear || stack.wings.contains { $0.z<0 }
            }
        }
        XCTAssertTrue(single && paired && front && rear)
        XCTAssertGreaterThan(patterns.count,8)
    }
}
