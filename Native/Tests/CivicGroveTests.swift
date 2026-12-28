import XCTest
import simd
@testable import EstuaryKit

final class CivicGroveTests: XCTestCase {
    private func trees(_ seed:UInt32, grade:Double = 0, pavement:Bool = false, checkWalk:Bool = false,
                       blocked:(Point)->Bool = { _ in false }) throws -> [SIMD3<Double>] {
        let pad = PublicSpace(center:.zero,axis:Point(1,0),width:100,depth:80,datum:8.24,
                              gradeX:0,gradeZ:0,use:.garden,seed:seed,town:nil,snowy:false,arid:false,exits:[])
        let site = FacilitySite(pad:pad,use:.hospital,facing:-1,entrance:Point(0,-50))
        // The diagonal street follows x + z/2 = 100.
        let v = [Point(-60,-55),Point(127.5,-55),Point(72.5,55),Point(-60,55)]
        let block = CitySurvey.Block(outline:v.indices.map { .init(p:v[$0],incoming:$0) },
                                     seed:seed,era:1,direction:pad.axis,field:.rural,center:.zero,
                                     style:0,park:false,industry:false)
        let graph = CitySurvey.Graph(segments:v.indices.map {
            .init(a:v[($0+3)%4],b:v[$0],road:$0,component:0,footpath:false)
        },occupied:[],components:[])
        let widths = Array(repeating:7.0,count:4)
        let front = HomeFrontage(graph,roads:4,widths:widths,
                                 mouths:StreetMouths(graph,widths:widths,network:nil))
        var batch = CivicBatch(), paving = PavementSetbacks()
        if pavement { paving.street(Point(75,-55),Point(75,55),halfWidth:5) }
        let model = site.buildingPlan()
        let ground = { (p:Point) in 8+grade*max(0,abs(p.x)-50) }
        CivicVerge.emit(site,model:model,block:block,frontage:front,ground:ground,blocked:blocked,
                        lawnBlocked:blocked,to:&batch,paving:paving)
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (directory,bytes) = try Directory.cruiseAssets(url:url,seed:1)
        batch.write(to:&bytes,directory:&directory)
        var trees = [SIMD3<Double>]()
        for draw in directory.draws where draw.mesh=="crown" {
            bytes.withUnsafeBytes { raw in
                for i in 0..<draw.count {
                    let a = draw.offset+i*64
                    let f = raw[a..<(a+64)].bindMemory(to:Float.self)
                    trees.append(.init(Double(f[0]),Double(f[2]),Double(f[4])/2))
                }
            }
        }
        if checkWalk {
            let gate = try XCTUnwrap(CivicVerge.visitorWalk(site,block:block,frontage:front,
                                     ground:ground,blocked:blocked,model:model))
            XCTAssertEqual(gate.axis,pad.axis)
            for t in trees where t.x>0 { XCTAssertGreaterThanOrEqual(abs(t.y-gate.start.y),5.999) }
        }
        return trees
    }

    func testTaperedVergeKeepsShadeAndClearances() throws {
        let grove = try trees(11,checkWalk:true)
        XCTAssertEqual(grove,try trees(11))
        for (i,t) in grove.enumerated() {
            XCTAssertGreaterThanOrEqual(abs(t.x)-t.z,50)
            XCTAssertLessThanOrEqual(abs(t.y)+t.z,40)
            XCTAssertGreaterThan((100-t.x-t.y/2)/sqrt(1.25)-t.z,5.14)
            for q in grove.prefix(i) {
                XCTAssertGreaterThan(hypot(t.x-q.x,t.y-q.y),q.z+t.z+0.699)
            }
        }
        // Only an angled strip remains available outside the reservation.
        for seed:UInt32 in 1...6 {
            let edge = try trees(seed,blocked:{ $0.x+$0.y/2<80 })
            XCTAssertGreaterThanOrEqual(edge.count,3)
            XCTAssertTrue(edge.allSatisfy { $0.x+$0.y/2>=83.49 })
        }
    }

    func testFallbackPlantingStillRejectsSlopesAndNewPavement() throws {
        XCTAssertTrue(try trees(22,grade:0.09).isEmpty)
        let grove = try trees(22,pavement:true)
        XCTAssertFalse(grove.isEmpty)
        XCTAssertTrue(grove.allSatisfy { abs($0.x-75)>=$0.z+5.99 })
    }
}
