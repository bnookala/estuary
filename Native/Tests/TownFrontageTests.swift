import XCTest
@testable import EstuaryKit

final class TownFrontageTests:XCTestCase {
    func testOnlyFacingLocalOrCollectorLotsSupportTheSite() {
        func face(_ indices:[Int],_ form:RoadForm) -> StreetFace {
            let points = [Point(0,0),Point(100,0),Point(100,100),Point(0,100)]
            let sides = points.indices.map { RoadEdge(a:points[$0],b:points[($0+1)%4],form:form) }
            return StreetFace(sides:sides,indices:indices)
        }
        let faces = [face([0,1,2,3],.street),face([3,4,5,6],.street),
                     face([2,7,8,9],.distributor),face([0,10,11,12],.divided),
                     face([1,13,14,15],.street),face([16,17,18,19],.street)]
        let frontage = TownFrontages(faces,parks:[4],yard:nil) { i,_ in (1,i==2 ? 1:0) }
        let context = frontage.context(faces[0],index:0)
        XCTAssertEqual(context.homes,82,accuracy:0.001)
        XCTAssertEqual(context.shops,82,accuracy:0.001)
    }

    func testHeightDependsOnTownScaleAndSurroundingShops() {
        let town = SettlementProfile(population:8000,density:.compact)
        let city = SettlementProfile(population:120000,density:.compact)
        let centre = TownFrontages.Context(homes:32,shops:200)
        let homes = TownFrontages.Context(homes:200,shops:26)
        for use:Facility in [.hotel,.hospital] {
            XCTAssertTrue(centre.lowRise(use,town,activity:0.9))
            XCTAssertTrue(homes.lowRise(use,city,activity:0.9))
            XCTAssertFalse(centre.lowRise(use,city,activity:0.9))
        }
    }
}
