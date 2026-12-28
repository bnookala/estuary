import XCTest
import simd
@testable import EstuaryKit

final class CivicSideGateTests: XCTestCase {
    private func make(_ use:Facility, width:Double, depth:Double, facing:Double = -1,
                      seed:UInt32 = 11) -> FacilitySite {
        let pad = PublicSpace(center:.zero,axis:Point(1,0),width:width,depth:depth,datum:8.24,
                              gradeX:0,gradeZ:0,use:.garden,seed:seed,town:nil,snowy:false,arid:false,exits:[])
        return FacilitySite(pad:pad,use:use,facing:facing,entrance:Point(0,facing*(depth/2+10)),streetFloors:3)
    }

    func testHospitalGateClearsBaysPlantersAndDeckColumns() throws {
        for (w,d) in [(100.0,55.0),(125,83),(160,80)] {
            for seed:UInt32 in 1...8 {
                let site = make(.hospital,width:w,depth:d,seed:seed)
                let key = planKey(site.pad.center,seed ^ 0x73c94f1a)
                let model = SiteModel.hospital(width:w,depth:d,seed:key,streetFloors:3)
                let gates = CivicSideGate.options(site)
                XCTAssertFalse(gates.isEmpty)
                // A 40 m lot has two 20 m bands. Its midpoint is a pair
                // of parking rows, not an access aisle.
                if d==55 { XCTAssertEqual(gates.map(\.fromFront).sorted(),[22,42]) }
                if w==125 { XCTAssertEqual(try XCTUnwrap(gates.first).fromFront,36,accuracy:0.001) }
                let visitor = w/2-3-(w*0.34-8)/2
                for gate in gates {
                    let z = gate.fromFront-d/2
                    for p in model.parts where p.y<2.4 && (p.kind==53 || p.mesh != "surface") {
                        if p.position.x+p.extent.x>visitor {
                            XCTAssertGreaterThan(abs(p.position.y-z),p.extent.y+gate.width/2)
                        }
                    }
                }
            }
        }
    }

    func testSchoolApproachStartsOnForecourtOrInParkingAisle() {
        for (use,w,d) in [(Facility.elementary,54.0,36.0),(.middle,70,60),(.elementary,125,90),
                          (.high,177,86),(.high,202,89)] {
            let site = make(use,width:w,depth:d)
            let model = use.model(width:w,depth:d,seed:11,streetFloors:3)
            let options = CivicSideGate.options(site)
            XCTAssertEqual(options.count,w>=156 ? 1:2)
            for gate in options {
                let x = gate.side*(w/2-gate.inset), z = gate.fromFront-d/2
                let touched = model.parts.filter {
                    abs($0.position.x-x)<$0.extent.x && abs($0.position.y-z)<$0.extent.y+gate.width/2
                }
                XCTAssertTrue(touched.contains { $0.mesh=="surface" && $0.kind==(w>=156 ? 6:52) })
                XCTAssertFalse(touched.contains { $0.kind==53 || $0.mesh != "surface" })
            }
        }
        XCTAssertTrue(CivicSideGate.options(make(.middle,width:147,depth:58)).isEmpty)
    }

    func testUniversityApproachStaysOnResidenceSideOfDrive() throws {
        for seed:UInt32 in 1...8 {
            for w in [130.0,164] {
                let site = make(.university,width:w,depth:88,seed:seed)
                let key = planKey(site.pad.center,seed ^ 0x73c94f1a)
                let gate = try XCTUnwrap(CivicSideGate.options(site).first)
                let model = SiteModel.university(width:w,depth:88,seed:key,parkingAccess:true,streetFloors:3)
                let p = Point(gate.side*(w/2-gate.inset),gate.fromFront-44)
                XCTAssertTrue(model.parts.contains {
                    $0.kind==52 && abs(p.x-$0.position.x)<$0.extent.x && abs(p.y-$0.position.y)<$0.extent.y
                })
                if let drive = SiteModel.campusDrive(width:w,seed:key) {
                    XCTAssertLessThan(gate.side*drive,0)
                }
            }
        }
    }

    func testSchoolPrefersWiderLawnAndAvoidsNewRoadAcrossIt() throws {
        let vertices = [Point(-72,-60),Point(84,-60),Point(84,60),Point(-72,60)]
        let block = CitySurvey.Block(outline:vertices.indices.map { .init(p:vertices[$0],incoming:$0) },
                                     seed:11,era:1,direction:Point(1,0),field:.rural,center:.zero,
                                     style:0,park:false,industry:false)
        let graph = CitySurvey.Graph(segments:vertices.indices.map {
            .init(a:vertices[($0+3)%4],b:vertices[$0],road:$0,component:0,footpath:false)
        },occupied:[],components:[])
        let widths = Array(repeating:7.0,count:graph.segments.count)
        let mouths = StreetMouths(graph,widths:widths,network:.init(regional:[]))
        let frontage = HomeFrontage(graph,roads:4,widths:widths,mouths:mouths)
        for facing in [-1.0,1] {
            let site = make(.elementary,width:100,depth:78,facing:facing)
            var paving = PavementSetbacks()
            func walk() -> CivicVerge.Walk? {
                CivicVerge.visitorWalk(site,block:block,frontage:frontage,ground:{_ in 8},
                                       blocked:{_ in false},paving:paving)
            }
            let choice = try XCTUnwrap(walk())
            XCTAssertEqual(choice.start,Point(50,facing*(39-15.4)))
            XCTAssertEqual(choice.run,29.2,accuracy:0.001)
            paving.street(Point(68,-60),Point(68,60),halfWidth:4)
            XCTAssertEqual(try XCTUnwrap(walk()).start.x,-50)
            paving.street(Point(-62,-60),Point(-62,60),halfWidth:4)
            XCTAssertNil(walk())
        }
    }
}
