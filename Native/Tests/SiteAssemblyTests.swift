import Foundation
import XCTest
import simd
@testable import EstuaryKit

final class SiteAssemblyTests: XCTestCase {
    func testNestedRampReachesTheCorrectCellAndGrade() throws {
        var ramp = SiteModel(width:16,depth:10,seed:1)
        ramp.box(2,-1,1,4,0.3,8,0x336699,6,1,-.pi/2,rise:0.6)
        var deck = SiteModel(width:24,depth:24,seed:2)
        deck.append(ramp,at:4,-2,y:2,yaw:.pi/2)
        var site = SiteModel(width:48,depth:48,seed:3)
        site.append(deck,at:-3,7,y:3,yaw:.pi/2)

        // The two quarter turns put the ramp at (-3,12), facing -X.
        // Local slopes must rotate with the site when it crosses a bin edge.
        var kit = CivicBatch()
        site.emit(to:&kit,center:Point(1018,-8),yaw:-.pi/2,datum:100,gradeX:0.01,gradeZ:0.02)
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (directory,bytes) = try Directory.cruiseAssets(url:url,seed:1)
        kit.write(to:&bytes,directory:&directory)
        let draw = try XCTUnwrap(directory.draws.first)
        XCTAssertEqual(draw.count,1)
        XCTAssertEqual(draw.level,1)
        XCTAssertEqual(draw.mesh,"block")
        XCTAssertEqual(draw.x,1536)
        XCTAssertEqual(draw.z,-512)
        XCTAssertEqual(draw.offset%256,0)
        let v = bytes.withUnsafeBytes { raw in
            Array(raw[draw.offset..<(draw.offset+64)].bindMemory(to:Float.self))
        }
        XCTAssertEqual(v[0],1030)
        XCTAssertEqual(v[2],-5)
        XCTAssertEqual(v[3],0,accuracy:0.00001)
        XCTAssertEqual(Array(v[4..<8]),[4,0.3,8,6])
        XCTAssertEqual(v[14],0.52,accuracy:0.00001)
        XCTAssertEqual(v[15],0.08,accuracy:0.00001)
        XCTAssertEqual(v[1]+v[14]/2,106.21,accuracy:0.00001)
    }

    func testPoolStaysLevelWhenEmbeddedInASlopingGarden() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (directory,bytes) = try Directory.cruiseAssets(url:url,seed:1847)
        var lot = SiteModel(width:30,depth:20,seed:7)
        lot.box(0,-8,0,4,1,2,0x505630)
        lot.append(.pool(width:11,depth:6,seed:7),at:4,2,yaw:.pi/2)
        var kit = CivicBatch()
        lot.emit(to:&kit,center:.zero,yaw:0,datum:10,gradeX:0.02,gradeZ:0.01)
        kit.write(to:&bytes,directory:&directory)
        var water = 0
        for draw in directory.draws where draw.mesh=="surface" {
            bytes.withUnsafeBytes { raw in
                let p = raw.baseAddress!.advanced(by:draw.offset).assumingMemoryBound(to:Float.self)
                for i in stride(from:0,to:draw.count*16,by:16) where p[i+7]==62 {
                    XCTAssertEqual(p[i+1],10+0.1+0.115+0.16,accuracy:0.00001)
                    XCTAssertEqual(p[i+14],0)
                    XCTAssertEqual(p[i+15],0)
                    water += 1
                }
            }
        }
        XCTAssertEqual(water,1)
    }

    func testRecreationSharesSurplusFrontageWithOtherUses() {
        let compact = Facility.baseball.model(width:80,depth:78,seed:15)
        let wide = Facility.baseball.model(width:160,depth:78,seed:15)
        XCTAssertEqual(compact.parts.first { $0.kind==61 },wide.parts.first { $0.kind==61 })
        XCTAssertFalse(compact.parts.contains { $0.kind==49 || $0.kind==53 })
        XCTAssertTrue(wide.parts.contains { $0.kind==49 && $0.position.x < -39 })
        XCTAssertTrue(wide.parts.contains { $0.kind==53 && $0.position.x > 39 })
    }

    func testSchoolUsesTheAvailableFieldAndKeepsParkingAtTheFront() throws {
        let deep = SiteModel.school(width:132,depth:124,seed:12,stage:.high)
        let pitch = try XCTUnwrap(deep.parts.first { $0.kind==46 })
        XCTAssertEqual(pitch.width,105)
        XCTAssertEqual(pitch.depth,68)
        let spaces = deep.parts.filter { $0.kind==53 }
        XCTAssertFalse(spaces.isEmpty)
        XCTAssertTrue(spaces.allSatisfy { $0.position.y+$0.depth/2 < pitch.position.y-pitch.depth/2 })
        XCTAssertTrue(deep.parts.contains { $0.mesh=="coach" })

        // Short sites replace the pitch with regulation courts. Verify the
        // actual net and hoop components are present alongside the paint.
        for seed:UInt32 in [12,13] {
            let compact = SiteModel.school(width:96,depth:60,seed:seed,stage:.high)
            XCTAssertFalse(compact.parts.contains { $0.kind==46 })
            let tennis = seed==12
            let court = tennis ? SiteModel.tennis(width:36,depth:18,seed:seed)
                               : SiteModel.basketball(width:32,depth:18,seed:seed)
            let surface = try XCTUnwrap(compact.parts.first { $0.kind == (tennis ? 48:49) })
            for var part in court.parts {
                part.position += surface.position
                XCTAssertTrue(compact.parts.contains(part))
            }
        }
    }

    func testLodgingAdaptsTheSamePoolToTheCourtyardAndRoof() throws {
        let inn = Facility.hotel.model(width:76,depth:55,seed:42)
        let tower = Facility.hotel.model(width:76,depth:43,seed:42)
        let garden = try XCTUnwrap(inn.parts.first { $0.kind==62 })
        let roof = try XCTUnwrap(tower.parts.first { $0.kind==62 })
        XCTAssertLessThan(garden.y,1)
        XCTAssertGreaterThan(roof.y,25)
        XCTAssertNotNil(garden.platform)
        XCTAssertNotNil(roof.platform)
        XCTAssertFalse(inn.parts.contains { $0.kind==53 })
        XCTAssertTrue(Facility.hotel.model(width:94,depth:55,seed:42).parts.contains { $0.kind==53 })
    }

    func testLargerMotorPoolsAddRowsAndRetainTheirAisles() {
        for use:Facility in [.busDepot,.taxiDepot] {
            let bus = use == .busDepot
            let fleet = bus ? "coach":"saloon"
            let narrow = use.model(width:use.minimum.x,depth:use.minimum.y,seed:0)
            let deep = use.model(width:use.minimum.x,depth:124,seed:0)
            let parked = deep.parts.filter { $0.mesh==fleet }
            let rows = Set(parked.map { $0.position.y }).sorted()
            XCTAssertGreaterThan(rows.count,2)
            XCTAssertGreaterThan(parked.count,narrow.parts.filter { $0.mesh==fleet }.count)
            for (a,b) in zip(rows,rows.dropFirst()) {
                XCTAssertGreaterThan(b-a,bus ? 25:12)
            }
            XCTAssertTrue(use.model(width:198,depth:124,seed:0).parts.contains { $0.kind==53 })
        }
    }

    func testRegionalDepotLeavesTheThroughTracksAndLaddersOpen() {
        let shop = SiteModel.railDepot(length:178,seed:1847,subway:false,color:0x984637,tracks:false)
        XCTAssertFalse(shop.parts.contains { $0.kind==7 })
        let stock = shop.parts.filter { $0.mesh=="diesel" || $0.mesh=="flatcar" }
        XCTAssertEqual(Set(stock.map { $0.position.x }),[-2.85,2.85])
        for car in stock {
            // Regional wagons are authored in metres with 15.5 m bodies.
            XCTAssertLessThan(abs(car.position.y)+7.75,102)
        }
        for part in shop.parts where part.mesh=="gable" {
            XCTAssertGreaterThan(part.extent.y,part.extent.x)
        }
    }
}
