import XCTest
import simd
@testable import EstuaryKit

final class EntryCourtTests:XCTestCase {
    // The real sidewalk starts at z=5.65. The walk runs from 35 cm
    // under its edge to a 2 m landing at the front wall (z=13).
    private func rendered(single:Bool = false, blocked:(Point)->Bool = { _ in false })
        throws -> (walks:Int,panels:Int) {
        let graph = CitySurvey.Graph(segments:[
            .init(a:Point(0,0),b:Point(60,0),road:0,component:0,footpath:false)
        ],occupied:[],components:[])
        let front = HomeFrontage(graph,roads:1,widths:[8],
                                 mouths:StreetMouths(graph,widths:[8],network:nil))
        var paving = PavementSetbacks()
        paving.street(Point(0,0),Point(60,0),halfWidth:5.65)
        let row = [20.0,41.0].map {
            StreetCourt.Lot(center:Point($0,18),axis:Point(1,0),width:12,depth:10,
                            road:0,seed:0,urban:true)
        }
        var court = StreetCourt(lots:single ? [row[0]]:row)
        let path = EntryWalk(center:Point(20,8.15),start:8.18,rise:-0.04,width:2,
                             depth:5.7,color:0xb1a797,level:2,yaw:0)
        court.entries.append((row[0].center,path))
        var batch = CivicBatch()
        court.emit(edges:[],frontage:front,paving:paving,ground:{ 8+$0.x*0.001 },
                   blocked:blocked,to:&batch)
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (directory,bytes) = try Directory.cruiseAssets(url:url,seed:1)
        let first = directory.draws.count
        batch.write(to:&bytes,directory:&directory)
        let draws = directory.draws.dropFirst(first)
        let walks = draws.filter { $0.mesh=="block" && $0.level==2 }.reduce(0){ $0+$1.count }
        let panels = draws.filter { $0.mesh=="surface" }.reduce(0){ $0+$1.count }
        return (walks,panels)
    }

    func testPavedApronReplacesWalkEvenWhenSplit() throws {
        let complete = try rendered()
        XCTAssertEqual(complete.panels,2)
        XCTAssertEqual(complete.walks,0)
        // Force only the first parent panel to split along the centre of the walk.
        let split = try rendered { abs($0.x-20)<0.01 && abs($0.y-9.15)<0.01 }
        XCTAssertEqual(split.panels,3)
        XCTAssertEqual(split.walks,0)
    }

    func testPartiallyPavedOrLoneFrontageKeepsWalk() throws {
        let half = try rendered { $0.x<19 }
        XCTAssertEqual(half.panels,2)
        XCTAssertEqual(half.walks,1)
        let bare = try rendered { _ in true }
        XCTAssertEqual(bare.panels,0)
        XCTAssertEqual(bare.walks,1)
        XCTAssertEqual(try rendered(single:true).walks,1)
    }
}
