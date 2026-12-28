import XCTest
@testable import EstuaryKit

final class CourtTitleTests: XCTestCase {
    private func lot(_ x:Double,_ lo:Double,_ hi:Double,urban:Bool = true) -> StreetCourt.Lot {
        .init(center:Point(x,13),axis:Point(1,0),width:12,depth:10,
              road:0,seed:0,urban:urban,title:.init(lo:lo,hi:hi))
    }

    func testWidePassageStaysGreenAndSharesTheActualSurveyLine() {
        let a = lot(12,-8,13), b = lot(36,-11,9)
        let row = StreetCourt(lots:[b,a])
        let first = row.bands(a), second = row.bands(b)
        XCTAssertEqual(first.paved.hi,6)
        XCTAssertEqual(second.paved.lo,-6)
        XCTAssertEqual(a.center.x+first.garden.hi,25)
        XCTAssertEqual(b.center.x+second.garden.lo,25)
        // Nothing is planted twice over CornerGarden at the ends.
        XCTAssertEqual(first.garden.lo,-6)
        XCTAssertEqual(second.garden.hi,6)
    }

    func testNearestPrivateOrServiceLotStopsAnUrbanPassage() {
        let a = lot(12,-8,8), house = lot(30,-10,8,urban:false), b = lot(45,-7,8)
        let row = StreetCourt(lots:[b,a,house])
        XCTAssertEqual(row.bands(a).paved.hi,6)
        XCTAssertEqual(row.bands(a).garden.hi,8)
        XCTAssertEqual(row.bands(b).paved.lo,-6)
        XCTAssertEqual(row.bands(b).garden.lo,-7)
        XCTAssertEqual(row.bands(house).garden.width,house.width)
    }

    func testShiftedBuildingKeepsNarrowPassageWithinItsOwnTitle() {
        let a = lot(12,-8,7), b = lot(30,-11,8)
        let row = StreetCourt(lots:[a,b])
        XCTAssertEqual(a.center.x+row.span(a).hi,19)
        XCTAssertEqual(b.center.x+row.span(b).lo,19)
    }

    func testSteppedBacksMeetAtTitleWithoutWideningShortPaving() throws {
        let a = lot(12,-8,13), b = lot(36,-11,9)
        let other = StreetCourt.Lot(center:Point(25,60),axis:Point(-1,0),width:32,
                                   depth:10,road:1,seed:0,urban:true)
        let court = StreetCourt(lots:[a,b,other])
        let opposite = court.bands(other).garden
        let (left,_) = try XCTUnwrap(StreetCourt.rear(a,other,court.bands(a).garden,opposite,limit:72))
        let (right,_) = try XCTUnwrap(StreetCourt.rear(b,other,court.bands(b).garden,opposite,limit:72))
        XCTAssertEqual(a.center.x+left.hi,b.center.x+right.lo)
        XCTAssertEqual(a.center.x+left.lo,9)
        XCTAssertEqual(b.center.x+right.hi,41)
        XCTAssertEqual(court.span(a).width,12)
        XCTAssertEqual(court.span(b).width,12)
    }
}
