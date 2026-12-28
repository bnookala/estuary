import XCTest
import simd
@testable import EstuaryKit

final class MixedGardenTests:XCTestCase {
    private let shop = StreetCourt.Lot(center:Point(20,13),axis:Point(1,0),width:12,depth:10,
        road:0,seed:7,urban:true,loading:5,title:.init(lo:-8,hi:7),rearDepth:21)
    private let house = StreetCourt.Lot(center:Point(26,67),axis:Point(-1,0),width:12,depth:10,
        road:1,seed:9,urban:false,title:.init(lo:-6,hi:9),rearDepth:21,detached:true)

    func testMixedTitlesRespectPrivateGroundAndLoading() throws {
        let span = StreetCourt.Interval(lo:-10,hi:10)
        func fit(_ lot:StreetCourt.Lot) -> (StreetCourt.Interval,Double)? {
            StreetCourt.mixedGarden(shop,lot,span:span)
        }
        let (overlap,end) = try XCTUnwrap(fit(house))
        XCTAssertEqual(overlap.lo,-3)
        XCTAssertEqual(overlap.hi,7)
        XCTAssertEqual(18+end,62-21)
        var deeper = house
        deeper.rearDepth = 28
        XCTAssertEqual(try XCTUnwrap(fit(deeper)).1,16)
        deeper.rearDepth = 38
        XCTAssertNil(fit(deeper))
        deeper.rearDepth = nil
        XCTAssertNil(fit(deeper))
        deeper = house
        deeper.detached = false
        XCTAssertNil(fit(deeper))
        deeper = house
        deeper.title = nil
        XCTAssertNil(fit(deeper))
        let skew = StreetCourt.Lot(center:house.center,axis:Point(-0.8,0.6),width:12,depth:10,
            road:1,seed:9,urban:false,title:house.title,rearDepth:21,detached:true)
        XCTAssertNil(fit(skew))
    }

    func testPairedPrivateMarginsMeetOnlyAtSharedBackLine() throws {
        var first = StreetCourt.Lot(center:shop.center,axis:shop.axis,width:shop.width,
            depth:shop.depth,road:shop.road,seed:8,urban:false,title:shop.title,
            rearDepth:21,detached:true)
        var house = self.house
        first.recordTurf(.init(center:Point(20,28.525),width:12,depth:20.35))
        XCTAssertNil(StreetCourt.backLine(first,house))
        house.recordTurf(.init(center:Point(26,51.625),width:12,depth:20.35))
        XCTAssertNil(StreetCourt.backLine(first,house)) // clipped short by 15 cm
        house.recordTurf(.init(center:Point(26,51.475),width:12,depth:20.35))
        let (span,start,end) = try XCTUnwrap(StreetCourt.backLine(first,house))
        XCTAssertEqual(span.lo,0)
        XCTAssertEqual(span.hi,6)
        XCTAssertEqual(start,20.7,accuracy:0.001)
        XCTAssertEqual(end,23.3,accuracy:0.001)
        let (back,_,_) = try XCTUnwrap(StreetCourt.backLine(house,first))
        XCTAssertEqual(first.center.x+span.lo,house.center.x-back.hi)
        first.rearDepth = 19 // clipped grant
        XCTAssertNil(StreetCourt.backLine(first,house))
        first.rearDepth = 21
        first.loading = 4
        XCTAssertNil(StreetCourt.backLine(first,house))
        first.loading = 0
        first.title = nil
        XCTAssertNil(StreetCourt.backLine(first,house))
    }

    func testDeepTitlesCannotBridgePastActualGrass() {
        var first = StreetCourt.Lot(center:.zero,axis:Point(1,0),width:12,depth:10,
            road:0,seed:8,urban:false,title:shop.title,rearDepth:55,detached:true)
        var second = StreetCourt.Lot(center:Point(0,122),axis:Point(-1,0),width:12,depth:10,
            road:1,seed:9,urban:false,title:house.title,rearDepth:55,detached:true)
        var batch = CivicBatch()
        func record(_ lot:inout StreetCourt.Lot) {
            let lawn = GardenEdge.emit(center:lot.center,axis:lot.axis,width:lot.width,depth:lot.depth,
                spare:54.35,seed:lot.seed,planted:false,paving:.init(),ground:{ _ in 8 },
                blocked:{ _ in false },to:&batch)
            XCTAssertEqual(lawn?.depth,44)
            if let lawn { lot.recordTurf(lawn) }
        }
        record(&first)
        record(&second)
        XCTAssertNil(StreetCourt.backLine(first,second))
    }

    func testLawnOnMinorityUrbanRowStopsAtCrossings() throws {
        let graph = CitySurvey.Graph(segments:[
            .init(a:Point(0,0),b:Point(60,0),road:0,component:0,footpath:false),
            .init(a:Point(60,80),b:Point(0,80),road:1,component:0,footpath:false)
        ],occupied:[],components:[])
        let widths = [8.0,8.0]
        let frontage = HomeFrontage(graph,roads:2,widths:widths,
            mouths:StreetMouths(graph,widths:widths,network:nil))
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        func lawn(crossing:Bool = false,slope:Double = 0.02,blocked:(Point)->Bool = { _ in false }) throws -> [Float]? {
            var paving = PavementSetbacks(), batch = CivicBatch()
            if crossing { paving.street(Point(0,30),Point(60,30),halfWidth:1.5) }
            StreetCourt(lots:[shop,house]).emit(edges:[],frontage:frontage,paving:paving,
                ground:{ 8+$0.y*slope },blocked:blocked,to:&batch)
            var (directory,bytes) = try Directory.cruiseAssets(url:url,seed:1)
            batch.write(to:&bytes,directory:&directory)
            var panels = [[Float]]()
            for draw in directory.draws {
                for i in 0..<draw.count {
                    let start = draw.offset+i*64
                    panels.append(bytes.withUnsafeBytes { Array($0[start..<(start+64)].bindMemory(to:Float.self)) })
                }
            }
            if slope<0.07 { XCTAssertTrue(panels.contains { $0[7]==52 && $0[2]<8 }) }
            return panels.first { $0[7]==4 && $0[2]>18 }
        }
        let ground = try XCTUnwrap(lawn())
        XCTAssertEqual(ground[7],4)
        XCTAssertEqual(ground[2]-ground[6]/2,23,accuracy:0.0001)
        // Meet the rear edge of the private turf, inset 30 cm from the title.
        XCTAssertEqual(ground[2]+ground[6]/2,41.30,accuracy:0.001)
        XCTAssertNil(try lawn(crossing:true))
        XCTAssertNil(try lawn(slope:0.08))
        XCTAssertNil(try lawn(blocked:{ abs($0.y-32)<1 }))
    }
}
