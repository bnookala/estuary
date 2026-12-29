import XCTest
@testable import EstuaryKit

final class ShoulderGardenTests:XCTestCase {
    func testGardenNeedsUsableRoof() {
        XCTAssertNil(ShoulderGarden.model(width:4.99,depth:12,seed:0))
        XCTAssertNil(ShoulderGarden.model(width:8,depth:4.49,seed:0))
        XCTAssertNil(ShoulderGarden.model(width:.infinity,depth:8,seed:0))
    }

    func testHandedGardensLeaveTheLandingAndAisleOpen() throws {
        for (w,d) in [(5.0,4.5),(5,14),(16,4.5),(10,8)] {
            var left = 0
            for seed:UInt32 in 0..<32 {
                let garden = try XCTUnwrap(ShoulderGarden.model(width:w,depth:d,seed:seed))
                XCTAssertEqual(garden.parts,ShoulderGarden.model(width:w,depth:d,seed:seed)?.parts)
                XCTAssertLessThanOrEqual(garden.parts.count,13)
                let deck = try XCTUnwrap(garden.parts.first)
                let bed = try XCTUnwrap(garden.parts.first { $0.kind==4 })
                let seat = try XCTUnwrap(garden.parts.first { $0.mesh=="bench" })
                if bed.position.x<0 { left += 1 }
                XCTAssertLessThan(bed.position.x*seat.position.x,0)
                for part in garden.parts.dropFirst() {
                    XCTAssertGreaterThanOrEqual(part.level,1)
                    XCTAssertLessThanOrEqual(abs(part.position.x)+part.extent.x,w/2+1e-6)
                    XCTAssertLessThanOrEqual(abs(part.position.y)+part.extent.y,d/2+1e-6)
                    // Only the door assembly can reach beyond the deck.
                    if part.position.y+part.extent.y>deck.depth/2+1e-6 {
                        XCTAssertTrue(part.position.y-part.extent.y>=deck.depth/2-1e-6 || part.y>=2.7)
                        XCTAssertLessThanOrEqual(part.y+part.height,3.25)
                        continue
                    }
                    XCTAssertGreaterThanOrEqual(part.y,deck.height)
                    XCTAssertLessThanOrEqual(part.y+part.height,1.6)
                    XCTAssertLessThanOrEqual(abs(part.position.x)+part.extent.x,deck.width/2+1e-6)
                    XCTAssertLessThanOrEqual(abs(part.position.y)+part.extent.y,deck.depth/2+1e-6)
                    if part.mesh=="crown" {
                        XCTAssertEqual(part.y,bed.y+bed.height,accuracy:1e-6)
                        XCTAssertLessThanOrEqual(abs(part.position.x-bed.position.x)+part.extent.x,bed.extent.x)
                        XCTAssertLessThanOrEqual(abs(part.position.y-bed.position.y)+part.extent.y,bed.extent.y)
                    }
                    // Only the low parapet can occupy the outermost 30 cm.
                    if min(part.width,part.depth)>0.3 {
                        XCTAssertGreaterThan(abs(part.position.x)-part.extent.x,0.9)
                        XCTAssertLessThanOrEqual(part.position.y+part.extent.y,deck.depth/2-1.6+1e-6)
                    }
                }
            }
            XCTAssertGreaterThan(left,0)
            XCTAssertLessThan(left,32)
        }
    }

    func testGlazedDoorReplacesOneBayAndMeetsTheLanding() throws {
        for width in [5.0,6.2,8,9.3,12] {
            let garden = try XCTUnwrap(ShoulderGarden.model(width:width,depth:4.5,seed:41))
            let deck = try XCTUnwrap(garden.parts.first)
            let sill = try XCTUnwrap(garden.parts.last { $0.kind==52 })
            let door = try XCTUnwrap(garden.parts.first { $0.mesh=="glazedPair" })
            let surround = try XCTUnwrap(garden.parts.first { $0.height==2.8 })
            let cover = try XCTUnwrap(garden.parts.first { $0.y>2.7 })
            XCTAssertEqual(sill.position.y-sill.extent.y,deck.extent.y,accuracy:1e-6)
            XCTAssertEqual(sill.position.y+sill.extent.y,garden.depth/2,accuracy:1e-6)
            XCTAssertEqual(sill.y+sill.height,deck.height)
            XCTAssertEqual(door.y,deck.height)
            XCTAssertEqual(door.position.y-door.extent.y,deck.extent.y,accuracy:1e-6)
            XCTAssertEqual(door.position.y+door.extent.y,surround.position.y-surround.extent.y,accuracy:1e-6)
            XCTAssertEqual(surround.position.y+surround.extent.y,garden.depth/2,accuracy:1e-6)
            XCTAssertEqual(cover.y,surround.y+surround.height,accuracy:1e-6)
            XCTAssertEqual(cover.position.y+cover.extent.y,garden.depth/2,accuracy:1e-6)
            XCTAssertEqual(door.position.x,sill.position.x)
            XCTAssertEqual(door.position.x,surround.position.x)
            XCTAssertLessThan(door.width,sill.width)
            XCTAssertLessThan(abs(door.position.x)+door.extent.x,width/2-0.28)
            let pitch = width/(width/3.2).rounded(.toNearestOrEven)
            let index = (door.position.x+width/2)/pitch-0.5
            XCTAssertEqual(index,index.rounded(),accuracy:1e-6)
            XCTAssertEqual(surround.width,pitch,accuracy:1e-6)
        }
    }

    func testDoorsFaceOntoBothStreetAndCourtyardTerraces() throws {
        let step = StreetWallSetback(wall:13.5,width:38,depth:22,side:1.8,rear:2.1)
        var seen = Set<Bool>()
        for seed:UInt32 in 256..<304 {
            let stack = try XCTUnwrap(ApartmentStack.fit(step,height:42.75,seed:seed))
            let deck = try XCTUnwrap(stack.terrace)
            guard seen.insert(deck.facesRear).inserted else { continue }
            let wing = try XCTUnwrap(stack.wings.first { $0.bottom==deck.level && $0.x==deck.x })
            let garden = try XCTUnwrap(ShoulderGarden.model(width:deck.width,depth:deck.depth,seed:seed))
            var site = SiteModel(width:step.width,depth:step.depth,seed:seed)
            site.append(garden,at:deck.x,deck.z,y:deck.level,yaw:deck.facesRear ? .pi:0)
            let sign = deck.facesRear ? -1.0:1.0
            let door = try XCTUnwrap(site.parts.first { $0.mesh=="glazedPair" })
            let surround = try XCTUnwrap(site.parts.first { $0.height==2.8 })
            XCTAssertEqual(door.axis.x,sign,accuracy:1e-6)
            XCTAssertEqual(surround.position.y+sign*surround.extent.y,wing.z-sign*wing.depth/2,accuracy:1e-6)
            XCTAssertLessThanOrEqual(abs(door.position.x-wing.x)+door.extent.x,wing.width/2)
            XCTAssertLessThan(site.parts.map { $0.y+$0.height }.max() ?? .infinity,wing.top)
        }
        XCTAssertEqual(seen.count,2)
    }
}
