import XCTest
import simd
@testable import EstuaryKit

final class ApproachEdgeTests:XCTestCase {
    private func frontage(_ width:Double) -> HomeFrontage {
        let graph = CitySurvey.Graph(segments:[
            .init(a:Point(0,0),b:Point(80,0),road:0,component:0,footpath:false),
            .init(a:Point(-80,0),b:Point(0,0),road:1,component:0,footpath:false)
        ],occupied:[],components:[])
        let widths = [width,8.0]
        return HomeFrontage(graph,roads:2,widths:widths,
            mouths:StreetMouths(graph,widths:widths,network:StreetNetworkMap(regional:[])))
    }

    private func walks(width:Double, crossing:Bool = false,
                       blocked:(Point)->Bool = { _ in false }) throws -> [Double] {
        var batch = CivicBatch(), paving = PavementSetbacks()
        paving.street(.zero,Point(80,0),halfWidth:width/2+(width>10 ? 2.3:1.65))
        if crossing { paving.street(Point(8,7),Point(16,7),halfWidth:0.95) }
        var home = SiteModel(width:12,depth:16,seed:19)
        home.entryX = 0
        HomeApproach.emit(home:home,front:Point(12,14),axis:Point(1,0),foundation:10,
            road:0,frontage:frontage(width),walks:[:],footway:nil,paving:paving,
            parcel:[],frontWall:0,grant:.init(lo:-7,hi:7),garden:false,title:nil,
            ground:{ _ in 10 },blocked:blocked,gardenBlocked:blocked,to:&batch)
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (directory,bytes) = try Directory.cruiseAssets(url:url,seed:1)
        batch.write(to:&bytes,directory:&directory)
        var result = [Double]()
        for draw in directory.draws where draw.level==1 {
            bytes.withUnsafeBytes { raw in
                for i in 0..<draw.count {
                    let k = draw.offset+i*64
                    let v = raw[k..<(k+64)].bindMemory(to:Float.self)
                    if v[7]==6 && v[4]==1.65 { result.append(Double(v[2]-v[6]/2)) }
                }
            }
        }
        return result
    }

    func testTaperAcceptsOnlyItsOwnEnvelope() throws {
        let f = frontage(12)
        let gap = try XCTUnwrap(f.gap(0,from:Point(12,14),inward:Point(0,1),width:1.65))
        XCTAssertLessThan(14-gap,6)
        let ends = try walks(width:12)
        XCTAssertEqual(ends.count,1)
        XCTAssertEqual(try XCTUnwrap(ends.first),14-gap,accuracy:0.001)
        XCTAssertTrue(try walks(width:12,crossing:true).isEmpty)
    }

    func testShortenOnlyTheOverlapAndRetainEveryInteriorSample() throws {
        let ends = try walks(width:8,blocked:{ $0.y<5.5 })
        XCTAssertEqual(try XCTUnwrap(ends.first),5.65,accuracy:0.001)
        let oldProbe = 5.3+8.7/9
        XCTAssertTrue(try walks(width:8,blocked:{ abs($0.y-oldProbe)<0.01 }).isEmpty)
        XCTAssertTrue(try walks(width:8,blocked:{ $0.y<5.7 }).isEmpty)
    }

    func testSkewTipMustMeetSidewalkAcrossItsFullWidth() {
        let f = frontage(8), n = Point(0.6,0.8)
        XCTAssertNil(f.sidewalk(0,at:Point(40,5.5),inward:n,width:1.65))
        XCTAssertNil(f.sidewalk(0,at:Point(40,4.5),inward:n,width:1.65))
        XCTAssertNotNil(f.sidewalk(0,at:Point(40,5),inward:n,width:1.65))
    }
}
