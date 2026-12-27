import XCTest
@testable import EstuaryKit

final class WorldValidationTests: XCTestCase {
    func testOpenOceanHasNoTerrainTriangles() {
        let patch = Directory.Patch(x:0,z:0,start:0,len:3)
        XCTAssertTrue(WorldValidation.terrainIndicesFit(offset:256,count:0,patches:[],length:256))
        XCTAssertFalse(WorldValidation.terrainIndicesFit(offset:256,count:0,patches:[patch],length:256))
        XCTAssertFalse(WorldValidation.terrainIndicesFit(offset:512,count:0,patches:[],length:256))
        XCTAssertFalse(WorldValidation.terrainIndicesFit(offset:256,count:3,patches:[patch],length:256))
        XCTAssertTrue(WorldValidation.terrainIndicesFit(offset:256,count:3,patches:[patch],length:512))
    }

    func testRejectsGradeViolationsInEitherDirection() {
        var audit = WorldValidation()
        audit.checkGrade(.railway,run:100,rise:-3)
        audit.checkGrade(.road,run:100,rise:7)
        XCTAssertNoThrow(try audit.requireValid())
        audit.checkGrade(.railway,run:100,rise:3.01)
        audit.checkGrade(.road,run:100,rise:-7.01)
        XCTAssertThrowsError(try audit.requireValid())
        XCTAssertEqual(audit.failures,["Rail grade","Road grade"])
        XCTAssertEqual(audit.maxRailGrade,0.0301,accuracy:1e-8)
        XCTAssertEqual(audit.maxRoadGrade,0.0701,accuracy:1e-8)
    }

    func testNonfiniteGPUValuesInAnyLaneOrRemainder() {
        var values = [Float](repeating:-Float.greatestFiniteMagnitude,count:19)
        func valid(_ data:[Float]) -> Bool {
            data.withUnsafeBufferPointer { WorldValidation.allFinite($0.baseAddress!,count:$0.count) }
        }
        XCTAssertTrue(valid(values))
        for k in values.indices {
            for v in [Float.infinity,-Float.infinity,Float.nan] {
                values[k] = v
                XCTAssertFalse(valid(values))
            }
            values[k] = 0
        }
    }

    func testSetbackAcrossCellBoundaryWarnsButHighwayFrontageFails() {
        var audit = WorldValidation()
        let factory = Address(point:Point(-1,0),site:1,use:.industry,floors:2,access:.collector)
        let home = Address(point:Point(4,1),site:1,use:.row,floors:2,access:.local)
        audit.inspectLandUse([], [factory,home], [], nil)
        XCTAssertTrue(audit.isValid)
        XCTAssertEqual(audit.warnings.count,1)
        let shop = Address(point:Point(120,0),site:1,use:.mixed,floors:1,access:.highway)
        audit.inspectLandUse([], [shop], [], nil)
        XCTAssertFalse(audit.isValid)
    }

    func testAnAirfieldDoesNotAcceptAddresses() {
        var audit = WorldValidation()
        let port = AirportPlan(center:Point(-1000,3000),elevation:33,yaw:1,seed:1953)
        let home = Address(point:port.center,site:1,use:.apartment,floors:7,access:.local)
        audit.inspectLandUse([], [home], [], port)
        XCTAssertFalse(audit.isValid)
    }
}
