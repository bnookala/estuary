import XCTest
import simd
@testable import EstuaryKit

final class HomeGardenTests:XCTestCase {
    private func panels(garage:Double? = 5,grade:Point = Point(0.02,0.01),foundation:Double = 10.16,
                        crossing:Bool = false, green:PublicSpace.Edge? = nil, frontWall:Int? = nil,
                        blocked:(Point)->Bool = { _ in false }) throws -> [[Float]] {
        let graph = CitySurvey.Graph(segments:[
            .init(a:Point(-40,0),b:Point(40,0),road:0,component:0,footpath:false)
        ],occupied:[],components:[])
        let front = HomeFrontage(graph,roads:1,widths:[8],
                                 mouths:StreetMouths(graph,widths:[8],network:nil))
        var batch = CivicBatch(), paving = PavementSetbacks()
        paving.street(Point(-40,0),Point(40,0),halfWidth:green?.margin ?? 5.65)
        if crossing { paving.street(Point(6,-10),Point(6,25),halfWidth:2) }
        var home = SiteModel(width:16,depth:14,seed:19)
        home.entryX = garage.map { $0>0 ? -3:3 } ?? 0
        home.garageX = garage
        let parcel:[BlockFrontage.Wall] = green == nil ? [] : [
            .init(a:Point(-40,0),axis:Point(1,0),inward:Point(0,1),length:80,margin:6,age:1)
        ]
        HomeGarden.emit(front:Point(0,12),axis:Point(1,0),width:16,home:home,foundation:foundation,
                        road:0,frontage:front,paving:paving,parcel:parcel,footway:green,frontWall:frontWall,
                        ground:{ 10+simd_dot($0,grade) },blocked:blocked,to:&batch)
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

    func testPedestrianFrontageNeverSelectsGarage() {
        var converted = 0
        for seed in UInt32(1)...128 {
            let home = SiteModel.house(width:16,depth:14,seed:seed,height:7,roof:0,wall:0)
            let path = SiteModel.house(width:16,depth:14,seed:seed,height:7,roof:0,wall:0,allowsGarage:false)
            XCTAssertNil(path.garageX)
            XCTAssertLessThan(abs(path.entryX)+0.825,8)
            if home.garageX != nil { converted += 1 }
            else { XCTAssertEqual(home.parts,path.parts) }
        }
        XCTAssertGreaterThan(converted,0)
        XCTAssertLessThan(converted,128)
    }

    func testPedestrianLawnUsesTrimmedSpanAndOnlyRelaxesFrontWall() throws {
        let path = PublicSpace.Edge(a:Point(-28,0),b:Point(34,0),margin:1.35)
        let short = PublicSpace.Edge(a:Point(20,0),b:Point(6,0),margin:1.35)
        // One end of this facade can face a path without the door facing it.
        XCTAssertNotNil(HomeGarden.footway([short],from:Point(0,12),inward:Point(0,1),width:16))
        XCTAssertNil(HomeGarden.footway([short],from:Point(0,12),inward:Point(0,1),width:10))
        XCTAssertNil(HomeGarden.footway([path],from:Point(0,12),inward:Point(0,-1),width:16))
        XCTAssertTrue(try panels(garage:nil,green:short,frontWall:0).isEmpty)
        XCTAssertTrue(try panels(garage:nil,green:path).isEmpty)
        XCTAssertTrue(try panels(garage:nil,crossing:true,green:path,frontWall:0).isEmpty)
        let parts = try panels(garage:nil,green:path,frontWall:0)
        let turf = try XCTUnwrap(parts.first { $0[7]==4 })
        XCTAssertEqual(turf[2]-turf[6]/2,1.35,accuracy:0.001)
        XCTAssertFalse(parts.contains { $0[7]==6 })
    }

    func testGardenJoinsCurbAndHedgeClearsDoorAndGarage() throws {
        for side:Float in [-1,1] {
            let parts = try panels(garage:5*Double(side))
            XCTAssertEqual(parts.count,3)
            let walk = try XCTUnwrap(parts.first { $0[7]==6 })
            let hedge = try XCTUnwrap(parts.first { $0[7]==0 })
            let lawn = try XCTUnwrap(parts.first { $0[7]==4 })
            XCTAssertEqual(walk[0],-3*side)
            XCTAssertGreaterThan(abs(hedge[0]-walk[0])-hedge[4]/2,walk[4]/2)
            XCTAssertGreaterThan(abs(hedge[0]-5*side)-hedge[4]/2,1.65)
            for part in [walk,lawn] {
                XCTAssertEqual(part[2]-part[6]/2,5.65,accuracy:0.001)
                XCTAssertEqual(part[2]+part[6]/2,12,accuracy:0.001)
                XCTAssertEqual(part[14]/part[6],0.01,accuracy:0.001)
                XCTAssertEqual(part[15]/part[4],0.02,accuracy:0.001)
            }
        }
        XCTAssertFalse(try panels(garage:nil).contains { $0[7]==6 })
    }

    func testRejectsCrossStreetReservationOrSteepFrontage() throws {
        XCTAssertTrue(try panels(crossing:true).isEmpty)
        XCTAssertTrue(try panels(blocked:{ $0.x>6 }).isEmpty)
        XCTAssertTrue(try panels(grade:Point(0.05,0.06)).isEmpty)
    }

    func testRaisedPorchGetsSolidTreadsWhereTheDriveBypassesTheDoor() throws {
        for side:Float in [-1,1] {
            let parts = try panels(garage:5*Double(side),grade:Point(0.02,0.03),foundation:11)
            let walk = try XCTUnwrap(parts.first { $0[7]==6 })
            let stairs = parts.filter { $0[7]==0 && $0[4]==1.65 }.sorted { $0[2]<$1[2] }
            XCTAssertTrue((2...7).contains(stairs.count))
            XCTAssertEqual(walk[14]/walk[6],0.03,accuracy:0.001)
            var edge = walk[2]+walk[6]/2
            var low = walk[1]+walk[14]-abs(walk[15])/2, high = low+abs(walk[15])
            for step in stairs {
                XCTAssertEqual(step[0],-3*side)
                XCTAssertEqual(step[2]-step[6]/2,edge,accuracy:0.001)
                XCTAssertLessThan(step[1],10+0.02*step[0]+0.03*step[2])
                let top = step[1]+step[5]
                XCTAssertGreaterThan(top,high)
                XCTAssertLessThanOrEqual(top-low,0.1751)
                low = top
                high = top
                edge += step[6]
            }
            XCTAssertEqual(edge,12,accuracy:0.001)
            XCTAssertEqual(high,11.04,accuracy:0.001)
        }
    }
}
