import XCTest
@testable import EstuaryKit

final class WoodlandFieldTests: XCTestCase {
    private func opening(_ share: Double = 1, height: Double = 50, grade: Double = 0.01,
                         bank: Double = 0, density: Double = 0) -> Double {
        Woodlands.fieldOpening(cultivation:share,elevation:height,grade:grade,
                               bank:bank,density:density)
    }

    func testCultivationGraduallyThinsLowlandConifers() {
        // The terrain uses four bits of cultivation per vertex.
        let levels = (0...15).map { opening(Double($0)/15) }
        XCTAssertEqual(levels,levels.sorted())
        XCTAssertEqual(levels[3],0)
        XCTAssertGreaterThan(levels[7],0)
        XCTAssertLessThan(levels[7],levels[12])
        XCTAssertGreaterThan(levels[15],0.9)
        XCTAssertLessThan(levels[15],1)
    }

    func testPreserveBanksSlopesAndUrbanTreesEvenInFertileSoil() {
        XCTAssertEqual(opening(height:1),0)
        XCTAssertEqual(opening(height:260),0)
        XCTAssertEqual(opening(grade:0.09),0)
        XCTAssertEqual(opening(bank:0.2),0)
        XCTAssertEqual(opening(density:0.09),0)
        for partial in [opening(height:200),opening(grade:0.05),
                        opening(bank:0.10),opening(density:0.05)] {
            XCTAssertGreaterThan(partial,0)
            XCTAssertLessThan(partial,opening())
        }
    }
}
