import XCTest
import simd
@testable import EstuaryKit

final class HomeSideGardenTests:XCTestCase {
    private func strips(offset:Double = 1,spare:Double = 16,paving:PavementSetbacks = .init(),
                        ground:(Point)->Double = { 8+0.02*$0.y+0.01*$0.x },
                        blocked:(Point)->Bool = { _ in false }) throws -> [[Float]] {
        var batch = CivicBatch()
        HomeGarden.sides(center:.zero,axis:Point(1,0),width:14,depth:18,spare:spare,
                         offset:offset,span:22,seed:2,paving:paving,ground:ground,
                         blocked:blocked,to:&batch)
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (directory,bytes) = try Directory.cruiseAssets(url:url,seed:1)
        batch.write(to:&bytes,directory:&directory)
        var result = [[Float]]()
        for draw in directory.draws {
            bytes.withUnsafeBytes { raw in
                for i in 0..<draw.count {
                    let start = draw.offset+i*64
                    result.append(Array(raw[start..<(start+64)].bindMemory(to:Float.self)))
                }
            }
        }
        return result
    }

    func testOffsetHouseKeepsFrontApproachAndMeetsBothPropertyLines() throws {
        let output = try strips()
        let lawns = output.filter { $0[7]==4 }.sorted { $0[0]<$1[0] }
        XCTAssertEqual(lawns.count,2)
        for (strip,range) in zip(lawns,[(-12.0 as Float,-7.0 as Float),(7,10)]) {
            XCTAssertEqual(strip[0]-strip[4]/2,range.0,accuracy:0.001)
            XCTAssertEqual(strip[0]+strip[4]/2,range.1,accuracy:0.001)
            XCTAssertEqual(strip[2]-strip[6]/2,-9,accuracy:0.001)
            XCTAssertEqual(strip[2]+strip[6]/2,24.7,accuracy:0.001)
            XCTAssertEqual(strip[14]/strip[6],0.02,accuracy:0.0001)
            XCTAssertEqual(strip[15]/strip[4],0.01,accuracy:0.0001)
        }
        let hedge = try XCTUnwrap(output.first { $0[7]==0 })
        XCTAssertGreaterThan(hedge[0]-hedge[4]/2,7)
        XCTAssertLessThan(hedge[0]+hedge[4]/2,10)
        XCTAssertGreaterThan(hedge[2]-hedge[6]/2,9)
        XCTAssertLessThan(hedge[2]+hedge[6]/2,24.7)
    }

    func testSideGardensRespectPavementReservationsAndTerrain() throws {
        var paving = PavementSetbacks()
        paving.street(Point(-30,14),Point(30,14),halfWidth:1.5)
        XCTAssertTrue(try strips(paving:paving).isEmpty)
        XCTAssertTrue(try strips(ground:{ 9+$0.y*0.08 }).isEmpty)
        XCTAssertTrue(try strips(ground:{ $0.y>4 ? 7:8 }).isEmpty)
        let leftOnly = try strips(blocked:{ $0.x>7 && $0.y>11 })
        XCTAssertEqual(leftOnly.count,1)
        XCTAssertLessThan(try XCTUnwrap(leftOnly.first)[0],0)
    }
}
