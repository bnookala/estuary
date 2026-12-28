import XCTest
import simd
@testable import EstuaryKit

final class CivicVergeTests: XCTestCase {
    private func walk(_ side:Double, distance:Double = 30, road:Bool = true,
                      grade:Double = 0, use:Facility = .hospital, blocked:(Point)->Bool = { _ in false }) -> CivicVerge.Walk? {
        let w = 50+distance
        let pad = PublicSpace(center:.zero,axis:Point(1,0),width:100,depth:68,datum:8.24,
                              gradeX:0,gradeZ:0,use:.garden,seed:21,town:nil,snowy:false,arid:false,exits:[])
        let site = FacilitySite(pad:pad,use:use,facing:side,entrance:Point(0,side*45))
        let vertices = [Point(-w,-50),Point(w,-50),Point(w,50),Point(-w,50)]
        let block = CitySurvey.Block(outline:vertices.indices.map { .init(p:vertices[$0],incoming:$0) },
                                     seed:21,era:1,direction:pad.axis,field:.rural,center:.zero,
                                     style:0,park:false,industry:false)
        let graph = CitySurvey.Graph(segments:road ? vertices.indices.map {
            .init(a:vertices[($0+3)%4],b:vertices[$0],road:$0,component:0,footpath:false)
        }:[],occupied:[],components:[])
        let widths = Array(repeating:7.0,count:graph.segments.count)
        let mouths = StreetMouths(graph,widths:widths,network:.init(regional:[]))
        let frontage = HomeFrontage(graph,roads:4,widths:widths,mouths:mouths)
        return CivicVerge.visitorWalk(site,block:block,frontage:frontage,ground:{ p in
            8+grade*max(0,abs(p.x)-50)
        },blocked:blocked)
    }

    func testVisitorWalkReachesSidewalkBesideParkingOnEitherOrientation() throws {
        for side in [-1.0,1] {
            for d in [14.0,30,84] {
                let route = try XCTUnwrap(walk(side,distance:d))
                XCTAssertEqual(route.start.x,-side*50,accuracy:0.001)
                XCTAssertEqual(route.axis,Point(-side,0))
                XCTAssertEqual(route.run,d-4.8,accuracy:0.001)
                XCTAssertLessThanOrEqual(abs(route.rise),route.run*0.05)
            }
        }
    }

    func testParkingWalkFollowsMarkedAisleAcrossBothOrientations() throws {
        for side in [-1.0,1] {
            let w = try XCTUnwrap(walk(side,use:.parking))
            XCTAssertEqual(abs(w.start.x),50,accuracy:0.001)
            XCTAssertEqual(w.run,25.2,accuracy:0.001)
            // A 68 m lot uses 3.2 m of planting before four aisle pairs.
            let index = (w.gate.fromFront-3.2)/16.2
            XCTAssertEqual(index-floor(index),0.5,accuracy:0.001)
            XCTAssertEqual(w.start.y,side*(34-w.gate.fromFront),accuracy:0.001)
            XCTAssertEqual(w.gate.inset,1.61)
        }
        XCTAssertNil(walk(-1,road:false,use:.parking))
        XCTAssertNil(walk(1,grade:0.08,use:.parking))
        XCTAssertNil(walk(-1,use:.parking,blocked:{ abs($0.x)>60 }))
    }

    func testSideGateNeedsAnUnobstructedGentleRouteToAnExistingStreet() {
        XCTAssertNil(walk(-1,road:false))
        XCTAssertNil(walk(-1,distance:7))
        XCTAssertNil(walk(1,grade:0.08))
        XCTAssertNil(walk(-1,blocked:{ $0.x>59 && $0.x<64 }))
    }
}
