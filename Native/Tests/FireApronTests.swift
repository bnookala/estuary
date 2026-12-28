import XCTest
import simd
@testable import EstuaryKit

final class FireApronTests: XCTestCase {
    private func station(_ width:Double, side:Double = 1, end:Double = 50,
                         skew:Double = 0, obstruction:Bool = false, ridge:Bool = false,
                         lane:Bool = false, margin:Double = 6) throws -> FacilitySite {
        let p = PublicSpace(center:.zero,axis:Point(0.8,0.6),width:width,depth:52,datum:8.2,
                            gradeX:0,gradeZ:0,use:.garden,seed:21,town:nil,snowy:false,arid:false,exits:[])
        let street = PublicSpace.Edge(a:p.point(-50,side*42-skew),b:p.point(end,side*42+skew),margin:margin)
        var roads = PavementSetbacks()
        roads.street(street.a,street.b,halfWidth:margin+(margin>5 ? 2.3:1.65))
        if lane { roads.street(p.point(11,26),p.point(11,38),halfWidth:2) }
        return try XCTUnwrap(FacilitySite.fit(p,streets:[street],jobs:0.6,density:0.72,
            transit:0.42,industry:false,ground:{ ridge && simd_dot($0,p.axis)>9 ? 9:8 },
            blocked:{ obstruction && simd_dot($0,p.axis)>8 },paving:roads,
            preference:{ use,_ in use == .fire ? 1:0 }))
    }

    func testApronScalesWithBayCountOnBothFrontages() throws {
        for side in [-1.0,1] {
            let small = try station(36,side:side)
            let large = try station(72,side:side)
            XCTAssertEqual(small.facing,side)
            let a = try XCTUnwrap(small.fireApronWidth)
            let b = try XCTUnwrap(large.fireApronWidth)
            XCTAssertGreaterThan(a,6.1)
            XCTAssertGreaterThan(b,a)
            XCTAssertLessThanOrEqual(b,try XCTUnwrap(large.buildingPlan().parts.first).width)
            XCTAssertEqual(b,try station(120,side:side).fireApronWidth)
        }
    }

    func testSidewalkEndsFlankContinuousAsphaltOnBothGrades() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        for side in [-1.0,1] {
            for margin in [5.0,6] {
                let site = try station(72,side:side,margin:margin)
                let apron = try XCTUnwrap(site.fireApron)
                let inward = -side*site.pad.normal
                for run in [1.1,10] {
                    var batch = CivicBatch()
                    apron.emit(to:&batch,entrance:site.entrance,gate:site.entrance+inward*run,
                               yaw:site.yaw,base:8,top:8.05,bank:side*0.2)
                    var (directory,bytes) = try Directory.cruiseAssets(url:url,seed:1)
                    batch.write(to:&bytes,directory:&directory)
                    let across = -side*site.pad.axis
                    var lanes = [Int:[(start:Double,end:Double,walk:Bool)]]()
                    let lip = min(0.72,apron.width*0.05)
                    for draw in directory.draws where draw.mesh=="surface" {
                        bytes.withUnsafeBytes { raw in
                            let f = raw.bindMemory(to:Float.self)
                            for i in 0..<draw.count {
                                let k = draw.offset/4+i*16
                                let center = Point(Double(f[k]),Double(f[k+2]))-site.entrance
                                let mid = simd_dot(center,inward), x = simd_dot(center,across)
                                let d = Double(f[k+6]), w = Double(f[k+4])
                                let start = mid-d/2, end = mid+d/2
                                let lane = abs(x)<0.001 ? 0:(x>0 ? 1:-1)
                                lanes[lane,default:[]].append((start,end,f[k+7]==52))
                                XCTAssertEqual(x,Double(lane)*(apron.width-lip)/2,accuracy:0.001)
                                XCTAssertEqual(w,lane==0 ? apron.width-2*lip:lip,accuracy:0.001)
                                let cross = side*0.2/apron.width
                                XCTAssertEqual(Double(f[k+15]),cross*w,accuracy:0.001)
                                XCTAssertEqual(Double(f[k+1]),8+(start+0.1)*0.05/(run+0.2)+cross*x,accuracy:0.001)
                                XCTAssertEqual(Double(f[k+14]),d*0.05/(run+0.2),accuracy:0.001)
                                if lane==0 {
                                    XCTAssertEqual(f[k+7],6)
                                    XCTAssertGreaterThanOrEqual(w,apron.width*0.9-0.001)
                                }
                            }
                        }
                    }
                    for lane in [-1,0,1] {
                        let bands = try XCTUnwrap(lanes[lane]).sorted { $0.start<$1.start }
                        var edge = -0.1
                        for band in bands {
                            XCTAssertEqual(band.start,edge,accuracy:0.001)
                            XCTAssertGreaterThan(band.end,band.start)
                            edge = band.end
                        }
                        XCTAssertEqual(edge,run+0.1,accuracy:0.001)
                        if lane==0 { XCTAssertEqual(bands.count,1); continue }
                        let walks = bands.filter { $0.walk }
                        XCTAssertEqual(walks.count,1)
                        let walk = try XCTUnwrap(walks.first)
                        XCTAssertEqual(walk.start,margin>5 ? 0.5 : -0.1,accuracy:0.001)
                        XCTAssertEqual(walk.end,min(run+0.1,margin>5 ? 2.3:1.65),accuracy:0.001)
                    }
                }
            }
        }
    }

    func testConstrainedMouthKeepsExistingEntrance() throws {
        for site in try [station(72,end:9),station(72,skew:4),station(72,obstruction:true),
                         station(72,ridge:true),station(72,lane:true)] {
            XCTAssertNil(site.fireApronWidth)
            XCTAssertEqual(site.use,.fire)
            XCTAssertEqual(site.pad.width,72)
            XCTAssertEqual(site.facing,1)
        }
    }
}
