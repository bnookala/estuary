import XCTest
import simd
@testable import EstuaryKit

final class EntranceLawnTests:XCTestCase {
    // A narrow building with a full-size landing leaves room for turf
    // beside the approach, but too little width for a group of shrubs.
    private func approach(_ gap:Double, garden:UInt32? = 10,
                          blocked:(Point)->Bool = { _ in false }) throws -> EntryWalk? {
        let style = FacadeStyle.make(use:.apartment,neighborhood:.residential,seed:10,
                                     overrides:.init(material:.brick,entrance:.canopy))
        var site = SiteModel(width:7.5,depth:4,seed:10)
        site.frontage(style,x:0,z:0,width:7.5,height:16.25,projection:2,sparse:true,entryRise:0.53)
        let slab = try XCTUnwrap(site.parts.first)
        return EntryWalk.fit(landing:slab,datum:1.67,front:Point(0,gap),axis:Point(1,0),
                             offset:0,span:7.5,distance:{ _ in gap },ground:{ _ in 2 },
                             blocked:blocked,paved:{ _ in false },gardenSeed:garden,
                             facadeWidth:7.5,row:9)
    }

    func testTurfExtendsPastLandingEvenWhenShrubsCannotFit() throws {
        let path = try XCTUnwrap(approach(5.35))
        XCTAssertTrue(path.shrubs.isEmpty)
        XCTAssertEqual(path.depth,3.35,accuracy:1e-8)
        let lawn = try XCTUnwrap(path.planting.first)
        XCTAssertFalse(lawn.bed)
        XCTAssertEqual(lawn.width,7.5)
        XCTAssertEqual(lawn.center.y-lawn.depth/2,0.35,accuracy:1e-8)
        XCTAssertEqual(lawn.center.y+lawn.depth/2,5.35,accuracy:1e-8)
    }

    func testShortOrReservedFrontageKeepsOnlyTheClearWalk() throws {
        XCTAssertTrue(try XCTUnwrap(approach(3.5)).planting.isEmpty)
        XCTAssertTrue(try XCTUnwrap(approach(5.35,garden:nil)).planting.isEmpty)
        let narrow = try XCTUnwrap(approach(5.35,blocked:{ abs($0.x)>1.1 }))
        XCTAssertTrue(narrow.planting.isEmpty)
        XCTAssertNil(try approach(5.35,blocked:{ abs($0.x)<0.5 }))
    }

    func testOnlyEntranceTurfCarriesTheSidewalkMarker() throws {
        var batch = CivicBatch()
        for bed in [false,true] {
            let plot = EntrancePlot(center:Point(5,5),width:4,depth:3,start:2,rise:0,bank:0,
                                    tint:0x738c53,bed:bed)
            plot.emit(yaw:0,level:2,to:&batch)
        }
        batch.add("surface",Point(20,5),2,0,4,1,3,0x738c53,4,2)
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (directory,bytes) = try Directory.cruiseAssets(url:url,seed:1)
        let first = directory.draws.count
        batch.write(to:&bytes,directory:&directory)
        let draw = try XCTUnwrap(directory.draws.dropFirst(first).first)
        XCTAssertEqual(draw.count,3)
        let records = bytes.withUnsafeBytes { raw in
            Array(raw[draw.offset..<(draw.offset+64*draw.count)].bindMemory(to:Float.self))
        }
        XCTAssertEqual((0..<draw.count).map { records[16*$0+7] },[4,78,4])
        XCTAssertEqual((0..<draw.count).map { records[16*$0+11] },[-1,0,0])
    }
}
