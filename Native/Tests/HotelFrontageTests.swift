import XCTest
@testable import EstuaryKit

final class HotelFrontageTests: XCTestCase {
    func testWideStreetFrontsRetainTheirBuildingLineAndBreakUpTheRoofline() throws {
        for width in [69.0,80,94,95,113,135] {
            for seed:UInt32 in [0,16,32,.max] {
                let site = SiteModel.streetHotel(width:width,depth:70,seed:seed,floors:5)
                let rooms = site.parts.filter { $0.kind==19 && $0.y>0 }.sorted { $0.position.x<$1.position.x }
                XCTAssertEqual(rooms.count,width<95 ? 3:5)
                XCTAssertTrue(rooms.allSatisfy { $0.width<=33 })
                XCTAssertEqual(Set(rooms.map { $0.height }).count,2)
                XCTAssertGreaterThan(Set(rooms.map { $0.color }).count,1)
                var start = -min(width-5,112)/2
                for bay in rooms {
                    XCTAssertEqual(bay.position.x-bay.width/2,start,accuracy:1e-6)
                    start += bay.width
                }
                XCTAssertEqual(start,min(width-5,112)/2,accuracy:1e-6)
                let entry = try XCTUnwrap(rooms.first { $0.position.x==0 })
                XCTAssertEqual(entry.position.y-entry.depth/2,-site.depth/2+4,accuracy:1e-6)
                XCTAssertTrue(rooms.contains { $0.depth<entry.depth })
            }
        }
    }

    func testShallowFlatRoofTerraceStaysOverOneWing() throws {
        for width in [69.0,85,95,117] {
            for seed:UInt32 in [0,32] {
                let short = SiteModel.streetHotel(width:width,depth:46,seed:seed,floors:5)
                let basin = try XCTUnwrap(short.parts.first { $0.kind==62 })
                let deck = short.parts[try XCTUnwrap(basin.platform)]
                let lower = try XCTUnwrap(short.parts.first { $0.kind==19 && $0.position.x==deck.position.x && $0.y>0 })
                XCTAssertLessThan(deck.width,lower.width)
                XCTAssertLessThan(deck.depth,lower.depth)
                XCTAssertEqual(deck.position,lower.position)
                XCTAssertEqual(deck.y,lower.y+lower.height+0.62,accuracy:1e-6)
                XCTAssertTrue(short.parts.contains { $0.kind==40 && $0.position.x*deck.position.x<0 })
                let deep = SiteModel.streetHotel(width:width,depth:75,seed:seed,floors:5)
                let pools = deep.parts.filter { $0.kind==62 }
                XCTAssertEqual(pools.count,1)
                XCTAssertLessThan(try XCTUnwrap(pools.first).y,1)
                let slate = SiteModel.streetHotel(width:width,depth:46,seed:seed|16,floors:5)
                XCTAssertFalse(slate.parts.contains { $0.kind==62 })
            }
        }
    }
}
