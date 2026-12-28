import XCTest
import simd
@testable import EstuaryKit

final class SiteModelTests: XCTestCase {
    func testAssembliesFitTheirPlotsAndReplay() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (assets,_) = try Directory.cruiseAssets(url:url,seed:1847)
        func check(_ name:String,_ build:@autoclosure () -> SiteModel) {
            let model = build()
            let context = "\(name) \(model.width) × \(model.depth), seed \(model.seed)"
            XCTAssertFalse(model.parts.isEmpty,context)
            XCTAssertEqual(model.parts,build().parts,context)
            for part in model.parts {
                let far = simd_abs(part.position)+part.extent
                let dimensions = [part.width,part.height,part.depth]
                guard assets.meshes[part.mesh] != nil, (0...3).contains(part.level),
                      dimensions.allSatisfy({ $0.isFinite && $0>0 }),
                      part.y.isFinite, part.rise.isFinite, part.yaw.isFinite,
                      far.x<=model.width/2+1e-6, far.y<=model.depth/2+1e-6 else {
                    XCTFail("\(context) has an invalid or out-of-bounds part \(part)")
                    return
                }
            }
        }
        for seed:UInt32 in [0,1,2,3,7,12,16,1847,.max] {
            for use in Facility.allCases {
                let min = use.minimum
                for size in [min,min+Point(7.3,14.1),Point(198,124)] {
                    check(use.rawValue,use.model(width:size.x,depth:size.y,seed:seed))
                }
            }
            for size in [Point(6,7),Point(12,13),Point(23,21)] {
                check("home",.house(width:size.x,depth:size.y,seed:seed,height:6.9,
                                    roof:0x635547,wall:0x998877))
            }
            // A shallow forecourt has no outer verge. The last
            // parking bay must not carry an overhanging tree.
            check("garage with forecourt",.garage(width:92.74,depth:66.72,seed:seed))
            check("small yard",.yard(width:7,depth:5.5,seed:seed))
            check("family yard",.yard(width:19,depth:13,seed:seed))
            check("tennis",.tennis(width:72,depth:72,seed:seed))
            check("basketball",.basketball(width:32,depth:18,seed:seed))
            check("football",.football(width:109,depth:71,seed:seed))
            check("station",.station(width:32,depth:8,seed:seed,terminus:false))
            check("terminus",.station(width:73,depth:9.2,seed:seed,terminus:true))
            check("train depot",.railDepot(length:178,seed:seed,subway:false,color:0xad4731,tracks:false))
            check("subway depot",.railDepot(length:100,seed:seed,subway:true,color:0x186677,tracks:true))
            check("weir",.dam(width:40,depth:32,seed:seed))
            check("dam",.dam(width:230,depth:32,seed:seed))
            check("turbine",.turbine(width:84,depth:84,seed:seed))
        }
    }
}
