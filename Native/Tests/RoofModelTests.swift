import XCTest
import simd
@testable import EstuaryKit

final class RoofModelTests: XCTestCase {
    func testEveryRoofFitsBothWingDirectionsAndItsHeadroom() {
        for form in RoofForm.allCases {
            for size in [Point(7.7,18),Point(35,11),Point(9,9)] {
                for limit in [0.83,3.4] {
                    let roof = SiteModel.roof(width:size.x,depth:size.y,seed:37,form:form,color:0xa45639,limit:limit)
                    XCTAssertEqual(roof.parts.first?.color,0xa45639)
                    for p in roof.parts {
                        let reach = simd_abs(p.position)+p.extent
                        XCTAssertLessThanOrEqual(reach.x,size.x/2+1e-6,form.rawValue)
                        XCTAssertLessThanOrEqual(reach.y,size.y/2+1e-6,form.rawValue)
                        XCTAssertGreaterThanOrEqual(p.y-abs(p.rise)/2,-1e-6,form.rawValue)
                        XCTAssertLessThanOrEqual(p.y+p.height+abs(p.rise)/2,limit+1e-6,form.rawValue)
                    }
                    let first = roof.parts[0]
                    if size.x != size.y {
                        XCTAssertEqual(first.yaw,size.x<size.y ? .pi/2:0,accuracy:1e-6)
                    }
                }
            }
        }
    }

    func testHomesKeepTheirDoorsAndRoofEnvelopeAcrossFinishes() throws {
        var types = Set<String>(), arrays = 0
        for seed in UInt32(0)..<96 {
            func build(_ color:Int,_ snow:Bool = false) -> SiteModel {
                .house(width:16,depth:13,seed:seed,height:6.8,roof:color,wall:0xe4cfb4,snow:snow)
            }
            let a = build(0x974a34), b = build(0x456670), winter = build(0xe3edec,true)
            XCTAssertEqual(a.entryX,b.entryX)
            XCTAssertEqual(a.garageX,winter.garageX)
            XCTAssertEqual(a.parts.map(\.position),b.parts.map(\.position))
            let cap = try XCTUnwrap(a.parts.first { $0.kind==3 })
            types.insert(cap.mesh)
            XCTAssertEqual(cap.y+cap.height,6.8,accuracy:1e-6)
            XCTAssertEqual(cap.color,0x974a34)
            XCTAssertEqual(b.parts.first { $0.kind==3 }?.color,0x456670)
            XCTAssertEqual(winter.parts.first { $0.kind==3 }?.mesh,"gable")
            for panel in a.parts where panel.kind==66 {
                arrays += 1
                XCTAssertEqual(cap.mesh,"gable")
                XCTAssertEqual(panel.yaw,cap.yaw)
                XCTAssertEqual(panel.rise/panel.depth,cap.height*2/cap.depth,accuracy:1e-6)
                XCTAssertLessThan(panel.y+panel.height+panel.rise/2,6.8)
            }
        }
        XCTAssertEqual(types,["gable","hip","mansard"])
        XCTAssertGreaterThan(arrays,0)
    }

    func testWorkshopsAndApartmentsGetDifferentProfiles() {
        func options(_ industry:Bool,_ height:Double) -> Set<RoofForm> {
            Set((UInt32(0)..<128).compactMap {
                RoofForm.urban(seed:$0,industrial:industry,apartment:!industry,original:true,height:height)
            })
        }
        XCTAssertEqual(options(true,12),[.gable,.sawtooth,.barrel])
        XCTAssertEqual(options(false,12),[.hip,.gable])
        XCTAssertEqual(options(false,20),[.mansard])
        XCTAssertTrue(options(false,36).isEmpty)
    }

    func testDistantRoofColoursWinAgainstAnEqualWallFootprint() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (d,bytes) = try Directory.cruiseAssets(url:url,seed:1847)
        let colours: [SIMD3<Float>] = [.init(0.72,0.35,0.25),.init(0.25,0.48,0.38),.init(0.27,0.35,0.48)]
        for mesh in ["barrel","block"] {
            var parts = [Float]()
            for i in 0..<4096 {
                let which = i%colours.count
                let c = mesh=="block" ? SIMD3<Float>(repeating:0.78):colours[which]
                let wall = mesh=="block"
                parts += [Float(which*80),wall ? 0:8,0,0,32,wall ? 8:2,24,wall ? 19:3,
                          c.x,c.y,c.z,0,0,0,0,0]
            }
            d.draws.append(.init(x:512,z:512,mesh:mesh,level:0,offset:bytes.store(parts),
                                 count:4096,global:false,skyline:false))
        }
        FarCity.bake(from:0,bytes:&bytes,directory:&d)
        let atlas = try XCTUnwrap(d.farCity)
        var finishes = Set<UInt8>()
        for i in colours.indices {
            let x = FarCity.side/2+Int(Float(i*80)*FarCity.cellsPerMetre)-atlas.x
            let y = FarCity.side/2-atlas.z
            let ink = bytes[atlas.offset+y*atlas.width+x] & 15
            XCTAssertGreaterThanOrEqual(ink,10)
            finishes.insert(ink)
        }
        XCTAssertEqual(finishes.count,colours.count)
    }
}
