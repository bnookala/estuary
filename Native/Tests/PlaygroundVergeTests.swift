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

    func testLandingStaysNearPlayAndFollowsTheInnerPathGrade() throws {
        let pad = PublicSpace(center:.zero,axis:Point(1,0),width:55,depth:55,datum:8.24,
                              gradeX:0.015,gradeZ:-0.01,use:.garden,seed:21,town:nil,snowy:false,arid:false,exits:[])
        let yard = SiteModel.playground(width:55,depth:55,seed:2)
        for facing in [-1.0,1] {
            let path = try XCTUnwrap(route(facing,blocked:{ $0.x<0 }))
            let level = pad.height(path.start.x,path.start.y)+path.gate.lift
            let walk = CivicVerge.Walk(start:path.start,axis:path.axis,run:path.run,level:level,
                                       rise:0,gate:path.gate)
            func fit(_ model:SiteModel, _ paving:PavementSetbacks = .init()) -> CivicVerge.Landing? {
                CivicVerge.landing(walk,pad:pad,grove:[],paving:paving,
                                   ground:{ pad.height($0.x,$0.y)-0.24 },
                                   clear:{ p,_ in p.x<pad.width/2 },playground:model)
            }
            let rest = try XCTUnwrap(fit(yard))
            XCTAssertLessThan(rest.center.x,10)
            XCTAssertGreaterThan(rest.center.x-3.5,1.25)
            XCTAssertEqual(rest.center.y,path.start.y+facing*(path.gate.width/2+1.7),accuracy:1e-6)
            func shade(_ model:SiteModel, grove:[(point:Point,radius:Double)] = [],
                       clear:(Point,Double)->Bool = { _,_ in true }) -> (point:Point,level:Double)? {
                CivicVerge.benchTree(rest,walk:walk,pad:pad,facing:facing,
                                     playground:model,grove:grove,clear:clear)
            }
            let tree = try XCTUnwrap(shade(yard))
            // The opposite planter is too near the centre path for its crown.
            XCTAssertEqual(tree.point.x,rest.center.x+2.6,accuracy:1e-6)
            XCTAssertEqual(tree.point.y,rest.center.y+0.92*facing,accuracy:1e-6)
            XCTAssertGreaterThan(tree.point.x-2.4,1.25)
            XCTAssertGreaterThan(abs(tree.point.y-walk.start.y)-2.4,walk.gate.width/2)
            let expected = rest.level+2.6*pad.gradeX+0.92*facing*pad.gradeZ+0.64
            XCTAssertEqual(tree.level,expected,accuracy:1e-6)
            XCTAssertNil(shade(yard,grove:[(tree.point+Point(4,0),2)]))
            XCTAssertNil(shade(yard,clear:{ _,_ in false }))
            var sheltered = yard
            sheltered.part("hip",-facing*tree.point.x,-facing*tree.point.y,2.8,4,1,3,0)
            XCTAssertNil(shade(sheltered))
            for x in [-3.5,3.5] {
                let q = rest.center+Point(x,-1.7)*facing
                let atEdge = rest.level+rest.grade.x*x-rest.grade.y*1.7
                XCTAssertEqual(atEdge,pad.height(q.x,q.y)+path.gate.lift,accuracy:1e-6)
            }
            var crowded = yard
            crowded.box(-facing*14,-17.5,0,27,1,10,0)
            XCTAssertNil(fit(crowded))
            var paving = PavementSetbacks()
            paving.street(Point(0,path.start.y),Point(28,path.start.y),halfWidth:6)
            XCTAssertNil(fit(yard,paving))
        }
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
