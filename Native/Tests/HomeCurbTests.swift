import XCTest
import simd
@testable import EstuaryKit

final class HomeCurbTests:XCTestCase {
    private func panels(_ title:StreetCourt.Interval?, crossing:Bool = false,
                        blocked:(Point)->Bool = { _ in false }) throws -> [[Float]] {
        let graph = CitySurvey.Graph(segments:[
            .init(a:Point(-40,0),b:Point(40,0),road:0,component:0,footpath:false)
        ],occupied:[],components:[])
        let frontage = HomeFrontage(graph,roads:1,widths:[8],
                                    mouths:StreetMouths(graph,widths:[8],network:nil))
        var paving = PavementSetbacks(), batch = CivicBatch()
        paving.street(Point(-40,0),Point(40,0),halfWidth:5.65)
        if crossing { paving.street(Point(13,0),Point(13,30),halfWidth:2) }
        var home = SiteModel(width:16,depth:14,seed:19)
        home.entryX = -3
        home.garageX = 5
        HomeGarden.emit(front:Point(0,12),axis:Point(1,0),width:16,home:home,foundation:10.16,
                        road:0,frontage:frontage,paving:paving,parcel:[],title:title,
                        ground:{ 10+0.02*$0.x+0.01*$0.y },blocked:blocked,to:&batch)
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (directory,bytes) = try Directory.cruiseAssets(url:url,seed:1)
        batch.write(to:&bytes,directory:&directory)
        return directory.draws.flatMap { draw in
            bytes.withUnsafeBytes { raw in
                (0..<draw.count).map { i in
                    let start = draw.offset+i*64
                    return Array(raw[start..<(start+64)].bindMemory(to:Float.self))
                }
            }
        }
    }

    func testAsymmetricGardenMeetsCurbWithoutMovingEntry() throws {
        let original = try panels(nil)
        let extended = try panels(.init(lo:-13,hi:11))
        XCTAssertEqual(extended.count,original.count)
        XCTAssertEqual(extended.filter { $0[7] != 4 },original.filter { $0[7] != 4 })
        let lawn = try XCTUnwrap(extended.first { $0[7]==4 })
        XCTAssertEqual(lawn[0]-lawn[4]/2,-13)
        XCTAssertEqual(lawn[0]+lawn[4]/2,11)
        XCTAssertEqual(lawn[2]-lawn[6]/2,5.65,accuracy:0.001)
        XCTAssertEqual(lawn[15]/lawn[4],0.02,accuracy:0.001)
        XCTAssertEqual(lawn[1],10+0.0565+0.08-0.02,accuracy:0.001)
    }

    func testCrossingAndReservationOnlyClipAffectedSide() throws {
        let title = StreetCourt.Interval(lo:-13,hi:11)
        let crossing = try XCTUnwrap(panels(title,crossing:true).first { $0[7]==4 })
        XCTAssertEqual(crossing[0]-crossing[4]/2,-13)
        XCTAssertEqual(crossing[0]+crossing[4]/2,8)
        let reserved = try XCTUnwrap(panels(title,blocked:{ $0.x < -9 }).first { $0[7]==4 })
        XCTAssertEqual(reserved[0]-reserved[4]/2,-8)
        XCTAssertEqual(reserved[0]+reserved[4]/2,11)
    }
}
