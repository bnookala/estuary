import XCTest
import simd
@testable import EstuaryKit

final class MetroDepotTests: XCTestCase {
    func testLevelShopsExtendTerminalTailsOutsideTrainMovements() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (directory,_) = try Directory.cruiseAssets(url:url,seed:1847)
        let tile = CruiseColumn(0,directory:&directory)
        let map = Landscape(directory:directory,cruise:tile)
        let rail = MetroRail(tile,map,blocked:{ _ in false })
        XCTAssertFalse(rail.depots.isEmpty)
        XCTAssertEqual(Set(rail.depots.map(\.line)).count,rail.depots.count)
        for depot in rail.depots {
            let line = rail.lines[depot.line], node = line.nodes[depot.stop]
            XCTAssertTrue(depot.stop==0 || depot.stop==line.nodes.count-1)
            let u = depot.stop==0 ? -line.axis(depot.stop):line.axis(depot.stop)
            let v = Point(u.y,-u.x)
            XCTAssertEqual(depot.axis,u)
            let mouth = depot.center-u*(MetroRail.Depot.length/2)
            // Three 30 m deck sections beyond the platform centre. Even
            // the leading car of a reversing train reaches just 50.3 m.
            XCTAssertLessThan(simd_distance(mouth,node.p+u*90),1e-6)
            let shop = SiteModel.railDepot(length:MetroRail.Depot.length,seed:depot.seed,
                                           subway:true,color:line.color,tracks:true)
            let tracks = shop.parts.filter { $0.kind==7 }
            XCTAssertEqual(tracks.map { $0.position.x }.sorted(),[-2.38,2.38])
            for track in tracks {
                XCTAssertEqual(track.position.y-track.depth/2,-50)
                XCTAssertEqual(track.y,0.16)
            }
            for car in shop.parts where car.mesh=="railcar" {
                XCTAssertEqual(abs(car.position.x),2.38)
                XCTAssertGreaterThan(car.position.y-car.depth/2,-50)
            }
            for side in [-6.0,0,6] {
                for run in stride(from:0.0,through:MetroRail.Depot.length,by:10) {
                    let q = mouth+u*run+v*side
                    XCTAssertTrue(rail.near(q))
                    XCTAssertTrue(rail.station(q))
                    XCTAssertFalse(map.isWet(q))
                    XCTAssertGreaterThan(node.y-map.ground(q),7.9)
                }
            }
        }
    }
}
