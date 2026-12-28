import XCTest
@testable import EstuaryKit

final class TownFacilitiesTests:XCTestCase {
    func testBusyVillageCrossroadsDoesNotGainACampusOrMedicalCentre() {
        let village = SettlementProfile(population:1200,density:.compact)
        let town = SettlementProfile(population:7500,density:.suburban)
        let city = SettlementProfile(population:110000,density:.compact)
        let busy = Facility.Demand(density:0.9,jobs:0.65,transit:0,collector:true,industrial:false)
        for use:Facility in [.university,.hospital,.stadium,.hotel,.garage,.taxiDepot,.high] {
            XCTAssertEqual(village.townWeight(use,busy,nearPark:true),0,use.rawValue)
            XCTAssertGreaterThan(city.townWeight(use,busy,nearPark:true),0,use.rawValue)
        }
        XCTAssertEqual(town.townWeight(.hospital,busy,nearPark:false),0)
        XCTAssertGreaterThan(town.townWeight(.hotel,busy,nearPark:false),0)
        for use:Facility in [.library,.elementary,.fire] {
            XCTAssertGreaterThan(village.townWeight(use,busy,nearPark:true),0,use.rawValue)
        }
    }

    func testSmallCityUsesCollectorForHospitalAndPrefersParkForElementarySchool() {
        let small = SettlementProfile(population:22000,density:.suburban)
        let local = Facility.Demand(density:0.65,jobs:0.31,transit:0,collector:false,industrial:false)
        let distributor = Facility.Demand(density:0.65,jobs:0.31,transit:0,collector:true,industrial:false)
        XCTAssertEqual(small.townWeight(.hospital,local,nearPark:false),0)
        XCTAssertGreaterThan(small.townWeight(.hospital,distributor,nearPark:false),0)
        XCTAssertEqual(small.townWeight(.university,distributor,nearPark:false),0)
        XCTAssertGreaterThan(small.townWeight(.elementary,local,nearPark:true),
                             small.townWeight(.elementary,local,nearPark:false))
    }
}
