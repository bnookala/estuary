import XCTest
import simd
@testable import EstuaryKit

final class HomeApproachTests: XCTestCase {
    private func fit(title:StreetCourt.Interval = .init(lo:-4,hi:4),
                     parcel:[BlockFrontage.Wall] = [], grade:Point = .zero,
                     blocked:(Point)->Bool = { _ in false },
                     paved:(Point)->Bool = { _ in false }) -> HomeApproach? {
        HomeApproach.fit(front:Point(0,8),axis:Point(1,0),offset:0,width:1.65,gap:6,
                         title:title,parcel:parcel,frontWall:0,ground:{10+simd_dot($0,grade)},
                         blocked:blocked,paved:paved)
    }

    func testBothEdgesAndMiddleRespectObstructionsAndSideBoundary() {
        XCTAssertNotNil(fit(paved:{ $0.y<2.4 }))
        for x in [-0.825,0,0.825] {
            func obstacle(_ p:Point) -> Bool { abs(p.x-x)<0.01 && abs(p.y-5)<0.1 }
            XCTAssertNil(fit(blocked:obstacle))
            XCTAssertNil(fit(paved:obstacle))
        }
        XCTAssertNil(fit(title:.init(lo:-0.8,hi:3)))
        let edge = BlockFrontage.Wall(a:.zero,axis:Point(1,0),inward:Point(0,1),length:20,margin:4,age:1)
        let side = BlockFrontage.Wall(a:Point(1,0),axis:Point(0,1),inward:Point(-1,0),length:20,margin:0.2,age:1)
        XCTAssertNotNil(fit(parcel:[edge]))
        XCTAssertNil(fit(parcel:[edge,side]))
        XCTAssertNotNil(fit(grade:Point(0.02,0.06)))
        XCTAssertNil(fit(grade:Point(0.05,0.05)))
    }

    private func panels(footpath:Bool = false, garden:Bool = true,
                        blocked:(Point)->Bool = { _ in false }) throws -> [[Float]] {
        let width = footpath ? 2.7:8.0
        let edge = PublicSpace.Edge(a:Point(-40,0),b:Point(40,0),margin:footpath ? 1.35:5.65)
        let graph = CitySurvey.Graph(segments:[
            .init(a:edge.a,b:edge.b,road:0,component:0,footpath:footpath)
        ],occupied:[],components:[])
        let frontage = HomeFrontage(graph,roads:1,widths:[width],
                                    mouths:StreetMouths(graph,widths:[width],network:nil))
        var paving = PavementSetbacks(), batch = CivicBatch()
        paving.street(edge.a,edge.b,halfWidth:edge.margin)
        var home = SiteModel(width:16,depth:14,seed:19)
        home.entryX = -3
        home.garageX = 5
        HomeApproach.emit(home:home,front:Point(0,12),axis:Point(1,0),foundation:10.82,
            road:0,frontage:frontage,walks:footpath ? [0:[edge]]:[:],footway:footpath ? edge:nil,
            paving:paving,parcel:[],frontWall:0,grant:.init(lo:-10,hi:10),garden:garden,title:nil,
            ground:{ _ in 10 },blocked:blocked,gardenBlocked:blocked,to:&batch)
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

    func testDrivewayGardenSurvivesEvenWhenTheWalkIsBlocked() throws {
        // A reservation starts just beyond the original curb. A walk
        // fitted to the verified garden depth can stop at that curb.
        let curb = try panels(blocked:{ $0.x < -2 && $0.y < 5.5 })
        XCTAssertTrue(curb.contains { $0[7]==4 })
        XCTAssertEqual(curb.filter { $0[4]==1.65 && $0[7]==6 }.count,1)
        // A small obstruction inside the route, between lawn samples,
        // must cancel that walk while keeping turf and driveway.
        let blocked = try panels(blocked:{ abs($0.x+3)<0.1 && abs($0.y-9)<0.5 })
        XCTAssertTrue(blocked.contains { $0[7]==4 })
        XCTAssertTrue(blocked.contains { $0[4]==3.3 })
        XCTAssertFalse(blocked.contains { $0[4]==1.65 })
    }

    func testOneWalkAndOneSetOfTreadsWithOrWithoutGardenOrDriveway() throws {
        for garden in [true,false] {
            for obstructed in [true,false] {
                let parts = try panels(garden:garden,blocked:{ obstructed && $0.x>2 })
                let walks = parts.filter { $0[7]==6 && $0[4]==1.65 }
                XCTAssertEqual(walks.count,1)
                XCTAssertEqual(walks.first?[0],-3)
                XCTAssertEqual(parts.filter { $0[7]==0 && $0[4]==1.65 }.count,5)
                XCTAssertEqual(parts.contains { $0[7]==6 && $0[4]==3.3 },!obstructed)
            }
        }
        let path = try panels(footpath:true,garden:false)
        XCTAssertFalse(path.contains { $0[4]==3.3 })
        XCTAssertTrue(path.contains { $0[7]==6 && $0[4]==1.65 })
        let drive = try panels(blocked:{ $0.x < -2 })
        XCTAssertTrue(drive.contains { $0[4]==3.3 })
        XCTAssertFalse(drive.contains { $0[4]==1.65 })
    }
}
