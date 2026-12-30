import Foundation
import XCTest
@testable import EstuaryKit

final class RoadsideTreesTests: XCTestCase {
    private func part(_ x: Float,_ z: Float,_ diameter: Float = 8) -> [Float] {
        [x,0,z,0,diameter,12,diameter,9,0,0,0,0,0,0,0,0]
    }

    func testSmallEntranceShrubsSurviveOnlyWithTheirWholeFootprint() {
        var bytes = Data()
        let road:[Float] = [0,0,0,0,8,1,80,29,0,0,0,0,0,0,0,0]
        func shrub(_ x:Float)->[Float] {
            var plant = part(x,0,1.1)
            plant[5] = 1.2
            return plant
        }
        let plants = shrub(0)+shrub(4.4)+shrub(5)+part(8,0,1.1)
        let bed = Directory.Batch(x:0,z:0,mesh:"crown",level:2,offset:bytes.store(plants),
                                  count:4,global:false)
        var draws = [bed,Directory.Batch(x:0,z:0,mesh:"surface",level:0,offset:bytes.store(road),
                                         count:1,global:false)]
        XCTAssertEqual(RoadsideTrees.fit(&draws,cityStart:0,bytes:&bytes),0)
        XCTAssertEqual(draws.map(\.count),[1,1])
        XCTAssertEqual(bytes.withUnsafeBytes { $0.load(fromByteOffset:bed.offset,as:Float.self) },5)
    }

    func testRotatedStreetLeavesSpaceForStreetTreesAndPreservesBatchBoundaries() {
        var bytes = Data()
        let road:[Float] = [0,0,0,.pi/2,11.3,1,100,43,0,0,0,0,0,0,0,0]
        let early = Directory.Batch(x:0,z:0,mesh:"spruce",level:1,offset:bytes.store(part(-40,1)),
                                    count:1,global:false)
        let lane = Directory.Batch(x:0,z:0,mesh:"surface",level:0,offset:bytes.store(road),
                                   count:1,global:false,skyline:false)
        let grove = Directory.Batch(x:0,z:0,mesh:"crown",level:0,
            offset:bytes.store(part(35,0)+part(30,7)+part(0,38)),count:3,global:false,skyline:false)
        let forest = Directory.Batch(x:0,z:0,mesh:"conifer",level:0,
            offset:bytes.store(part(-22,-5)),count:1,global:false)
        var draws = [early,lane,grove,forest]
        XCTAssertEqual(RoadsideTrees.fit(&draws,cityStart:1,bytes:&bytes),0)
        XCTAssertEqual(draws.map(\.count),[1,2])
        XCTAssertEqual(draws.map(\.offset),[lane.offset,grove.offset])
        XCTAssertEqual(draws[1].skyline,false)
        func value(_ index:Int) -> Float {
            bytes.withUnsafeBytes { $0.load(fromByteOffset:grove.offset+index*4,as:Float.self) }
        }
        XCTAssertEqual(value(0),30)
        XCTAssertEqual(value(4)*0.51,3,accuracy:0.001)
        XCTAssertEqual(value(6)*0.51,3,accuracy:0.001)
        XCTAssertEqual(value(18),38)
        XCTAssertEqual(value(20),8)
    }

    func testTightestFootprintWinsAtIntersectionWithoutClearingAField() {
        var bytes = Data()
        let street:[Float] = [0,0,0,0,8,1,80,29,0,0,0,0,0,0,0,0]
        let line:[Float] = [0,0,0,.pi/2,6,1,80,7,0,0,0,0,0,0,0,0]
        let field:[Float] = [0,0,0,0,80,0,80,39,0,0,0,0,0,0,0,0]
        let home:[Float] = [24,0,24,0,14,11,18,41,0,0,0,0,0,0,0,0]
        var draws = [
            Directory.Batch(x:0,z:0,mesh:"fanpalm",level:0,
                offset:bytes.store(part(7,3)+part(7,10)+part(24,24)),count:3,global:false),
            Directory.Batch(x:0,z:0,mesh:"surface",level:0,offset:bytes.store(street+line+field),count:3,global:false),
            Directory.Batch(x:0,z:0,mesh:"residence",level:0,offset:bytes.store(home),count:1,global:false)]
        XCTAssertEqual(RoadsideTrees.fit(&draws,cityStart:0,bytes:&bytes),0)
        XCTAssertEqual(draws.map(\.count),[1,3,1])
        XCTAssertEqual(bytes.withUnsafeBytes { $0.load(fromByteOffset:8,as:Float.self) },10)
    }

    func testStationPlantersNeedClearanceAboveTheRetainingWall() {
        func kept(_ top:Float, phase:Float) -> Bool {
            var bytes = Data()
            let base:[Float] = [0,top-5,0,0,10,5,10,6,0,0,0,phase,0,0,0,0]
            var draws = [
                Directory.Batch(x:0,z:0,mesh:"crown",level:0,offset:bytes.store(part(0,0)),count:1,global:false),
                Directory.Batch(x:0,z:0,mesh:"block",level:0,offset:bytes.store(base),count:1,global:false)]
            _ = RoadsideTrees.fit(&draws,cityStart:0,bytes:&bytes)
            return draws.contains { $0.mesh=="crown" && $0.count>0 }
        }
        XCTAssertTrue(kept(-0.13,phase:RoadsideTrees.railFooting))
        XCTAssertFalse(kept(1,phase:RoadsideTrees.railFooting))
        XCTAssertFalse(kept(-0.13,phase:0))
    }
}
