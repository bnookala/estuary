import XCTest
import simd
@testable import EstuaryKit

final class PlaygroundVergeTests:XCTestCase {
    func testSideWalkJoinsShelterOrBranchesBeforeTrees() {
        for (width,depth) in [(42.0,34.0),(55.0,55.0)] {
            let model = SiteModel.playground(width:width,depth:depth,seed:2)
            let gates = CivicVerge.playgroundGates(model)
            XCTAssertEqual(gates.count,2)
            for gate in gates {
                let z = gate.fromFront-depth/2
                let start = width/2-gate.inset
                XCTAssertEqual(start,width<48 ? 16.98:1.23,accuracy:0.001)
                XCTAssertEqual(z,width<48 ? -7.5:-17.5,accuracy:0.001)
                for p in model.parts where p.mesh != "surface" || p.kind != 52 {
                    let clear = p.position.x*gate.side+p.extent.x < start ||
                                abs(p.position.y-z) > p.extent.y+gate.width/2
                    XCTAssertTrue(clear,"Walk intersects \(p.mesh)")
                }
            }
        }
        XCTAssertTrue(CivicVerge.playgroundGates(.playground(width:55,depth:32,seed:2)).isEmpty)
    }

    private func route(_ side:Double, road:Bool = true, obstructions:PavementSetbacks = .init(),
                       blocked:(Point)->Bool = { _ in false }) -> CivicVerge.Walk? {
        let pad = PublicSpace(center:.zero,axis:Point(1,0),width:55,depth:55,datum:8.24,
                              gradeX:0,gradeZ:0,use:.garden,seed:21,town:nil,snowy:false,arid:false,exits:[])
        let site = FacilitySite(pad:pad,use:.playground,facing:side,entrance:Point(0,side*45))
        let corners = [Point(-87.5,-50),Point(87.5,-50),Point(87.5,50),Point(-87.5,50)]
        let block = CitySurvey.Block(outline:corners.indices.map { .init(p:corners[$0],incoming:$0) },
                                     seed:21,era:1,direction:pad.axis,field:.rural,center:.zero,
                                     style:0,park:false,industry:false)
        let graph = CitySurvey.Graph(segments:road ? corners.indices.map {
            .init(a:corners[($0+3)%4],b:corners[$0],road:$0,component:0,footpath:false)
        }:[],occupied:[],components:[])
        let widths = Array(repeating:7.0,count:graph.segments.count)
        let front = HomeFrontage(graph,roads:4,widths:widths,
                                 mouths:StreetMouths(graph,widths:widths,network:nil))
        return CivicVerge.visitorWalk(site,block:block,frontage:front,
                                     ground:{ _ in 8 },blocked:blocked,paving:obstructions)
    }

    func testLongSideGardenReachesExistingSidewalkOnly() throws {
        for facing in [-1.0,1] {
            let walk = try XCTUnwrap(route(facing,blocked:{ $0.x<0 }))
            XCTAssertEqual(walk.start.y,17.5*facing,accuracy:0.001)
            XCTAssertEqual(walk.axis,Point(1,0))
            XCTAssertEqual(walk.run,55.2,accuracy:0.001)
        }
        XCTAssertNil(route(1,road:false))
        XCTAssertNil(route(-1,blocked:{ abs($0.x)<8 }))
        XCTAssertNil(route(-1,blocked:{ abs($0.x)>42 }))
        var paving = PavementSetbacks()
        paving.street(Point(-24,-17),Point(24,-17),halfWidth:2)
        XCTAssertNil(route(-1,obstructions:paving))
    }
}
