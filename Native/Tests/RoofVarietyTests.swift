import XCTest
@testable import EstuaryKit

final class RoofVarietyTests: XCTestCase {
    // Compare the colours visible in Metal after removing the surface flags.
    private func paint(_ roof:SteppedRoof, _ role:SteppedRoof.Surface) -> Int {
        Int(-roof.trim(.zero,role).y) & 0xfffffc
    }

    func testParcelFinishesSurviveReversedGenerationOrder() {
        for area in [Neighborhood.downtown, .residential] {
            let parcels = UInt32(0)..<80
            func sample(_ id:UInt32) -> SteppedRoof {
                SteppedRoof(street:19,parcel:id,neighborhood:area)
            }
            let row = parcels.map(sample)
            XCTAssertEqual(row,Array(parcels.reversed().map(sample).reversed()))
            XCTAssertGreaterThanOrEqual(Set(row.map { paint($0,.roof) }).count,4)
            let ledges = row.map { paint($0,.ledge) }
            XCTAssertEqual(ledges,row.map { paint($0,.terrace) })
            XCTAssertLessThanOrEqual(Set(ledges).count,2)
        }
    }

    func testTraditionalRowsTemperBlueMetalWithoutLosingOtherFinishes() {
        for area in [Neighborhood.oldTown, .garden] {
            var muted = Set<Int>(), warm = Set<Int>(), patina = Set<Int>()
            for street:UInt32 in 0..<16 {
                for parcel:UInt32 in 0..<128 {
                    let rgb = paint(SteppedRoof(street:street,parcel:parcel,neighborhood:area),.roof)
                    let r = rgb>>16, g = (rgb>>8)&255, b = rgb&255
                    if g>r && g>b { patina.insert(rgb) }
                    else if r>b+12 { warm.insert(rgb) }
                    else {
                        XCTAssertLessThanOrEqual(b-r,10)
                        muted.insert(rgb)
                    }
                }
            }
            // Light and dark finishes remain distinct on both street palettes.
            XCTAssertGreaterThanOrEqual(muted.count,4)
            XCTAssertGreaterThanOrEqual(warm.count,2)
            XCTAssertGreaterThanOrEqual(patina.count,2)
        }
    }

    func testCityRoofsRetainMutedPatinaAlongsideWarmAndCoolFinishes() {
        var warm = 0, cool = 0, patina = 0
        for area in [Neighborhood.downtown, .residential] {
            for street:UInt32 in 0..<32 {
                for parcel:UInt32 in 0..<80 {
                    let rgb = paint(SteppedRoof(street:street,parcel:parcel,neighborhood:area),.roof)
                    let r = rgb>>16, g = (rgb>>8)&255, b = rgb&255
                    if r>b+12 && r>=g { warm += 1 }
                    if b>r+12 && b>=g { cool += 1 }
                    if g>r+10 && g>b+2 && g-min(r,b)<65 { patina += 1 }
                }
            }
        }
        XCTAssertGreaterThan(warm,0)
        XCTAssertGreaterThan(cool,0)
        XCTAssertGreaterThan(patina,0)
    }
}
