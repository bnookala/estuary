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
                        rearRoad:Double = 46,crossing:Double? = nil,
                        blocked:(Point)->Bool = { _ in false }) throws -> [[Float]] {
        let graph = CitySurvey.Graph(segments:[
            .init(a:Point(0,0),b:Point(60,0),road:0,component:0,footpath:false),
            .init(a:Point(60,rearRoad),b:Point(0,rearRoad),road:1,component:0,footpath:false)
        ],occupied:[],components:[])
        let widths = [8.0,8.0]
        let front = HomeFrontage(graph,roads:2,widths:widths,
                                 mouths:StreetMouths(graph,widths:widths,network:nil))
        var batch = CivicBatch(), paving = PavementSetbacks()
        for e in graph.segments { paving.street(e.a,e.b,halfWidth:5.65) }
        if let y = crossing { paving.street(Point(0,y),Point(60,y),halfWidth:3) }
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

    func testPairAmongHousesKeepsLoadingAndFillsOnlyClearGaps() throws {
        func row(_ x:Double,back:Bool = false,home:Bool = false) -> StreetCourt.Lot {
            var a = lot(x,back ? 67:13,back:back,urban:!home)
            a.detached = home
            a.title = .init(lo:-7,hi:7)
            a.rearDepth = 21
            a.loading = home ? 0:5
            return a
        }
        var block = [row(20),row(20,back:true),row(36,home:true),
                     row(36,back:true,home:true),row(52,home:true)]
        // The same lots with unplanted gardens must not leave a
        // narrow grass strip on its own between two bare titles.
        let bare = try panels(block,rearRoad:80)
        XCTAssertFalse(bare.contains { $0[7]==4 && abs($0[0]-36)<1 && abs($0[2]-40)<1 })
        for i in [2,3] {
            let lot = block[i]
            let pad = PavementSetbacks.Pad(center:lot.center+lot.inward*(5+0.35+20.35/2),
                                           width:lot.width,depth:20.35)
            block[i].recordTurf(pad)
        }
        let parts = try panels(block,rearRoad:80)
        let yard = try XCTUnwrap(parts.first { $0[7]==4 && abs($0[0]-20)<1 && abs($0[2]-40)<1 })
        XCTAssertEqual(yard[2]-yard[6]/2,23)
        XCTAssertEqual(yard[2]+yard[6]/2,57)
        let margin = try XCTUnwrap(parts.first { $0[7]==4 && abs($0[0]-36)<1 && abs($0[2]-40)<1 })
        XCTAssertEqual(margin[6],2.6,accuracy:0.001)
        let divided = try panels(block,rearRoad:80,crossing:40)
        XCTAssertFalse(divided.contains { $0[7]==4 && abs($0[2]-40)<1 })
    }

    func testMixedLawnKeepsShadeAndSeatOnPublicSideOfBackLine() throws {
        var a = lot(20,13), b = lot(20,67,back:true,urban:false)
        a.title = .init(lo:-7,hi:7)
        b.title = a.title
        a.rearDepth = 21
        b.rearDepth = 21
        a.loading = 5
        b.detached = true
        let grade = Point(0.01,0.02)
        let parts = try panels([a,b],grade:grade,rearRoad:80)
        let tree = try XCTUnwrap(parts.first { $0[7]==9 })
        let hedge = try XCTUnwrap(parts.first { $0[7]==0 && $0[4]<1 })
        let seat = try XCTUnwrap(parts.first { $0[7]==0 && $0[4]>2 })
        XCTAssertGreaterThan(tree[2]-tree[6]/2,23)
        XCTAssertLessThan(tree[2]+tree[6]/2,39)
        XCTAssertGreaterThan(hedge[2]-hedge[6]/2,23)
        XCTAssertLessThan(hedge[2]+hedge[6]/2,39)
        XCTAssertEqual(hedge[14]/hedge[6],0.02,accuracy:0.0001)
        XCTAssertEqual(abs(seat[0]-hedge[0]),1.12,accuracy:0.001)
        XCTAssertGreaterThan(abs(seat[0]-20)-seat[6]/2,3)
        XCTAssertEqual(seat[1],8.083+seat[0]*0.01+seat[2]*0.02,accuracy:0.001)
        let older = Point(Double(tree[0]),Double(tree[2]))
        let retained = try panels([a,b],trees:[older],rearRoad:80)
        XCTAssertTrue(retained.contains { $0[7]==4 })
        XCTAssertFalse(retained.contains { $0[7]==9 || $0[7]==0 })
        let crossing = try panels([a,b],rearRoad:80,crossing:34)
        XCTAssertFalse(crossing.contains { $0[7]==9 || $0[7]==0 })
        let slope = try panels([a,b],grade:Point(0,0.06),rearRoad:80)
        XCTAssertFalse(slope.contains { $0[7]==9 || $0[7]==0 })
    }

    func testNewThroughStreetInterruptsShortRearAlley() throws {
        let lots = [lot(20,13),lot(20,33,back:true)]
        let result = try panels(lots,crossing:23)
        XCTAssertEqual(result.count,2)
        XCTAssertFalse(result.contains { $0[2]>18 && $0[2]<28 })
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

    func testDeepGardenFitsBetweenServiceApronsAndKeepsMatureTrees() throws {
        var a = lot(20,13), b = lot(20,77,back:true)
        a.loading = 6
        b.loading = 8
        let all = try panels([a,b],grade:Point(0.01,0.02),rearRoad:90)
        let rear = all.filter { $0[2]>18 && $0[2]<72 }
        let garden = try XCTUnwrap(rear.first { $0[7]==4 })
        XCTAssertEqual(garden[2],44,accuracy:0.001)
        XCTAssertEqual(garden[6],36.4,accuracy:0.001)
        XCTAssertEqual(rear.filter { $0[7]==52 }.count,2)
        let trees = rear.filter { $0[7]==9 }
        XCTAssertEqual(trees.count,2)
        for t in trees {
            XCTAssertGreaterThan(t[2]-t[6]/2,25.8)
            XCTAssertLessThan(t[2]+t[6]/2,62.2)
        }
        let existing = trees.map { Point(Double($0[0]),Double($0[2])) }
        let retained = try panels([a,b],trees:existing,rearRoad:90)
        XCTAssertFalse(retained.contains { $0[7]==9 })
        XCTAssertTrue(retained.contains { $0[7]==4 })
    }

    func testDeepGardenCannotBridgeStreetReserveOrDetachedTitle() throws {
        let a = lot(20,13), b = lot(20,77,back:true)
        let street = try panels([a,b],rearRoad:90,crossing:33)
        let rail = try panels([a,b],rearRoad:90,blocked:{ abs($0.y-54)<3 })
        let house = try panels([a,lot(38,13),lot(20,77,back:true,urban:false)],rearRoad:90)
        let steep = try panels([a,b],grade:Point(0,0.10),rearRoad:90)
        let field = try panels([a,lot(20,105,back:true)],rearRoad:118)
        for result in [street,rail,house,steep,field] {
            XCTAssertFalse(result.contains { $0[2]>18 && $0[2]<72 })
        }
    }
}
