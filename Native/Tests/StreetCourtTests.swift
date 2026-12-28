import XCTest
import simd
@testable import EstuaryKit

final class StreetCourtTests: XCTestCase {
    private func lot(_ x:Double,_ z:Double,back:Bool = false,urban:Bool = true) -> StreetCourt.Lot {
        .init(center:Point(x,z),axis:Point(back ? -1:1,0),width:12,depth:10,
              road:back ? 1:0,seed:0,urban:urban)
    }

    func testSidePassageStopsAtMidpointAndRespectsDetachedLots() {
        let left = lot(20,13), right = lot(37,13)
        let row = StreetCourt(lots:[left,right,lot(4,13,urban:false),lot(58,13)])
        XCTAssertEqual(row.span(left).lo,-6)
        XCTAssertEqual(row.span(right).hi,6)
        XCTAssertEqual(left.center.x+row.span(left).hi,28.5)
        XCTAssertEqual(right.center.x+row.span(right).lo,28.5)
    }

    func testOppositeRowsShareOnlyTheirCommonWidth() throws {
        let a = lot(20,13), b = lot(24,33,back:true)
        let left = StreetCourt.Interval(lo:-7,hi:8)
        let right = StreetCourt.Interval(lo:-6,hi:7)
        let (range,gap) = try XCTUnwrap(StreetCourt.rear(a,b,left,right))
        XCTAssertEqual(range.lo,-3)
        XCTAssertEqual(range.hi,8)
        XCTAssertEqual(gap,10)
        let (opposite,_) = try XCTUnwrap(StreetCourt.rear(b,a,right,left))
        XCTAssertEqual(a.center.x+range.lo,b.center.x-opposite.hi)
        XCTAssertEqual(a.center.x+range.hi,b.center.x-opposite.lo)
        let angled = StreetCourt.Lot(center:b.center,axis:Point(-0.8,0.6),width:12,
                                   depth:10,road:1,seed:0,urban:true)
        for other in [angled,lot(24,33,back:true,urban:false),lot(24,53,back:true),
                      lot(40,33,back:true),lot(24,22,back:true),lot(24,33)] {
            XCTAssertNil(StreetCourt.rear(a,other,left,right))
        }
    }

    // Inspect the instance payload used for rendering, including slope and
    // material. Both roads are 8 m wide with a 1.65 m sidewalk on each side.
    private func panels(_ lots:[StreetCourt.Lot],grade:Point = .zero,trees:[Point] = [],
                        blocked:(Point)->Bool = { _ in false }) throws -> [[Float]] {
        let graph = CitySurvey.Graph(segments:[
            .init(a:Point(0,0),b:Point(60,0),road:0,component:0,footpath:false),
            .init(a:Point(60,46),b:Point(0,46),road:1,component:0,footpath:false)
        ],occupied:[],components:[])
        let widths = [8.0,8.0]
        let front = HomeFrontage(graph,roads:2,widths:widths,
                                 mouths:StreetMouths(graph,widths:widths,network:nil))
        var batch = CivicBatch(), paving = PavementSetbacks()
        for e in graph.segments { paving.street(e.a,e.b,halfWidth:5.65) }
        StreetCourt(lots:lots,trees:trees).emit(edges:[],frontage:front,paving:paving,
            ground:{ 8+simd_dot($0,grade) },blocked:blocked,to:&batch)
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

    func testSlopedApronsMeetWalksAndShortCourtJoinsBothRearWalls() throws {
        let lots = [lot(20,13),lot(20,33,back:true)]
        let output = try panels(lots,grade:Point(0.02,0.03))
        XCTAssertTrue(output.allSatisfy { $0[7]==52 })
        let spans = output.sorted { $0[2]<$1[2] }
        let expected:[(Float,Float)] = [(5.3,8),(18,28),(38,40.7)]
        XCTAssertEqual(spans.count,expected.count)
        for (part,ends) in zip(spans,expected) {
            XCTAssertEqual(part[2]-part[6]/2,ends.0,accuracy:0.001)
            XCTAssertEqual(part[2]+part[6]/2,ends.1,accuracy:0.001)
            XCTAssertEqual(abs(part[14]/part[6]),0.03,accuracy:0.0001)
            XCTAssertEqual(abs(part[15]/part[4]),0.02,accuracy:0.0001)
        }
    }

    func testSharedTreeGetsOnlyOneBedAndRequiresClearCorners() throws {
        let lots = [lot(20,14),lot(20,32,back:true)]
        let tree = Point(20,23)
        let output = try panels(lots,trees:[tree])
        XCTAssertEqual(output.filter { $0[7]==0 }.count,1)
        XCTAssertEqual(output.filter { $0[7]==4 }.count,1)
        let reserved = try panels(lots,trees:[tree],blocked:{ $0.x>21 && $0.y>24 })
        XCTAssertFalse(reserved.contains { $0[7]==0 || $0[7]==4 })
    }

    func testGardensReservationsAndSteepGroundRemainUnpaved() throws {
        let pair = [lot(20,13),lot(20,33,back:true)]
        XCTAssertTrue(try panels(pair,grade:Point(0.06,0.06)).isEmpty)
        XCTAssertTrue(try panels(pair,blocked:{ _ in true }).isEmpty)
        XCTAssertTrue(try panels([pair[0],lot(20,33,back:true,urban:false)]).isEmpty)
        let broad = try panels([lot(20,11),lot(20,35,back:true)])
        XCTAssertTrue(broad.contains { $0[7]==4 })
        XCTAssertFalse(broad.contains { $0[7]==52 && abs($0[2]-23)<5 })
    }
}
