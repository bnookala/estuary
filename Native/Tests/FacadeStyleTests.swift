import XCTest
import simd
@testable import EstuaryKit

final class FacadeStyleTests: XCTestCase {
    private let asset = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")

    func testProgramAndDistrictGuideAutomaticChoices() {
        for district in Neighborhood.allCases {
            for use in BuildingUse.allCases {
                let style = FacadeStyle.make(use:use,neighborhood:district,seed:1847,streetSeed:72)
                XCTAssertEqual(style,.make(use:use,neighborhood:district,seed:1847,streetSeed:72))
                if use == .shop { XCTAssertEqual(style.entrance,.shopfront) }
                if use == .hospital || use == .workshop { XCTAssertEqual(style.balconies,.none) }
            }
        }
        func apartments(_ district:Neighborhood) -> [FacadeStyle] {
            (UInt32(0)..<64).map { .make(use:.apartment,neighborhood:district,seed:$0) }
        }
        let old = apartments(.oldTown), coast = apartments(.waterfront)
        XCTAssertNotEqual(old.map(\.material),coast.map(\.material))
        XCTAssertNotEqual(old.map(\.windows),coast.map(\.windows))
        XCTAssertTrue(coast.contains { $0.balconies == .continuous })
        XCTAssertGreaterThan(Set(old.map(\.color)).count,1)
    }

    func testReferenceShellAndAllFinishesShareTheSamePlot() {
        for use in BuildingUse.allCases {
            let shell = use.model(style:nil)
            XCTAssertTrue(shell.parts.allSatisfy { $0.wall == .zero })
            for (i,form) in RoofForm.allCases.enumerated() {
                let area = Neighborhood.allCases[i % Neighborhood.allCases.count]
                let style = FacadeStyle.make(use:use,neighborhood:area,seed:UInt32(i),overrides:.init(roof:form))
                let model = use.model(style:style)
                XCTAssertEqual(shell.width,model.width)
                XCTAssertEqual(shell.depth,model.depth)
                XCTAssertTrue(model.parts.contains { $0.wall == style.encoded(rails:false) })
                for p in model.parts {
                    let extent = simd_abs(p.position)+p.extent
                    XCTAssertLessThanOrEqual(extent.x,shell.width/2+1e-6,use.rawValue)
                    XCTAssertLessThanOrEqual(extent.y,shell.depth/2+1e-6,use.rawValue)
                    XCTAssertGreaterThan(min(p.width,p.height,p.depth),0,use.rawValue)
                }
            }
        }
    }

    func testPinsSurviveRerollsWithoutChangingOtherDraws() {
        let pin = FacadeOverrides(material:.stone,windows:.paired,balconies:BalconyStyle.none)
        for seed: UInt32 in [0,1,2,1847,.max] {
            let auto = FacadeStyle.make(use:.hotel,neighborhood:.waterfront,seed:seed)
            let chosen = FacadeStyle.make(use:.hotel,neighborhood:.waterfront,seed:seed,overrides:pin)
            XCTAssertEqual(chosen.material,.stone)
            XCTAssertEqual(chosen.windows,.paired)
            XCTAssertEqual(chosen.balconies,.none)
            XCTAssertEqual(chosen.color,auto.color)
            XCTAssertEqual(chosen.entrance,auto.entrance)
            XCTAssertEqual(chosen.accent,auto.accent)
            XCTAssertEqual(chosen.roof,auto.roof)
        }
    }

    func testMetalWallCodeLeavesBothSlopeLanesIntact() throws {
        let style = FacadeStyle(seed:4,material:.glass,color:.blue,windows:.tall,
                                balconies:.projecting,entrance:.shopfront,accent:.shutters,roof:.hip)
        // Mirror the field positions in World.metal independently of case order.
        let finish: Int = 5 | (4<<3) | (2<<6) | (3<<8) | (1<<11)
        let code = (1<<20) | (1<<15) | finish
        XCTAssertEqual(style.encoded(positiveZ:true).x,-Float(code | (1<<13) | (1<<14) | (1<<16)))
        var model = SiteModel(width:22,depth:14,seed:4)
        model.part("residence",0,0,0,12,7,8,0x964f37,41,0,.pi/2)
        model.finishWalls(style)
        var kit = CivicBatch()
        model.emit(to:&kit,center:.zero,yaw:0,datum:10,gradeX:0.01,gradeZ:0.02)
        var (directory,bytes) = try Directory.cruiseAssets(url:asset,seed:4)
        kit.write(to:&bytes,directory:&directory)
        let draw = try XCTUnwrap(directory.draws.first)
        let v = bytes.withUnsafeBytes { Array($0[draw.offset..<(draw.offset+64)].bindMemory(to:Float.self)) }
        XCTAssertEqual(v[8],Float(0x96)/255,accuracy:1e-6) // roof
        XCTAssertEqual(v[12],-Float(code))
        XCTAssertEqual(v[13],Float(style.color.rgb))
        XCTAssertEqual(v[14],-0.08,accuracy:1e-6)
        XCTAssertEqual(v[15],0.24,accuracy:1e-6)
    }

    func testDoorsAndBalconiesFitClearFrontageAtBothDetailLevels() throws {
        let (directory,_) = try Directory.cruiseAssets(url:asset,seed:1)
        for sparse in [false,true] {
            for entry in EntranceStyle.allCases {
                for rail in BalconyStyle.allCases {
                    let pin = FacadeOverrides(material:.brick,balconies:rail,entrance:entry,accent:.awnings)
                    let style = FacadeStyle.make(use:.apartment,neighborhood:.oldTown,seed:4,overrides:pin)
                    func build() -> [SiteModel.Part] {
                        var model = SiteModel(width:20,depth:8,seed:4)
                        model.frontage(style,x:2,z:-1,width:16,height:16.25,projection:3,sparse:sparse)
                        return model.parts
                    }
                    let parts = build()
                    XCTAssertEqual(parts,build())
                    XCTAssertTrue(parts.contains { $0.mesh=="entryLeaf" || $0.mesh=="glazedPair" })
                    XCTAssertEqual(parts.contains { $0.mesh=="glassDeck" || $0.mesh=="railedDeck" },rail != .none)
                    for p in parts {
                        XCTAssertNotNil(directory.meshes[p.mesh],p.mesh)
                        XCTAssertLessThanOrEqual(abs(p.position.x-2)+p.extent.x,8.000001)
                        XCTAssertLessThanOrEqual(abs(p.position.y+2.5)+p.extent.y,1.500001)
                        XCTAssertTrue(p.y>=0 && p.y+p.height<=16.250001 && min(p.width,p.depth,p.height)>0)
                    }
                }
            }
        }
    }

    func testSurveyedEntryBridgesBuriedFoundationWithoutChangingUpperFloors() throws {
        for entrance in EntranceStyle.allCases {
            let style = FacadeStyle.make(use:.apartment,neighborhood:.residential,seed:10,
                overrides:.init(material:.brick,balconies:.projecting,entrance:entrance))
            func strip(_ d:Double,_ lift:Double,sparse:Bool = true) -> [SiteModel.Part] {
                var site = SiteModel(width:18,depth:d*2,seed:10)
                site.frontage(style,x:0,z:0,width:18,height:16.25,projection:d,
                              sparse:sparse,entryRise:lift)
                return site.parts
            }
            XCTAssertEqual(strip(2,0.53,sparse:false),strip(2,0,sparse:false))
            XCTAssertEqual(strip(0.6,0.53),strip(0.6,0))
            if entrance == .porch || entrance == .portico {
                XCTAssertEqual(strip(2,0.53),strip(2,0))
                continue
            }
            for d in [0.76,1.55,2.0] {
                let parts = strip(d,0.53)
                let door = try XCTUnwrap(parts.first { $0.mesh=="glazedPair" && $0.y<3 })
                XCTAssertEqual(door.y,0.53)
                XCTAssertGreaterThanOrEqual(door.height,2)
                let stone = parts.filter { $0.kind==52 }
                XCTAssertEqual(stone.count,d>=1.55 ? 2:1)
                var edge = -d
                for slab in stone {
                    XCTAssertEqual(slab.position.y-slab.depth/2,edge,accuracy:1e-6)
                    XCTAssertLessThanOrEqual(slab.rise,slab.depth*0.061)
                    XCTAssertEqual(slab.y+slab.height+slab.rise/2,door.y,accuracy:1e-6)
                    XCTAssertGreaterThan(slab.width,door.width)
                    XCTAssertLessThanOrEqual(slab.width,18)
                    edge = slab.position.y+slab.depth/2
                }
                XCTAssertEqual(edge,0,accuracy:1e-6)
                XCTAssertEqual(parts.filter { $0.y>=3.25 },strip(d,0).filter { $0.y>=3.25 })
            }
        }
    }

    func testEntryWalkMeetsSlopingLandingWithoutCrossingObstacles() throws {
        let style = FacadeStyle.make(use:.apartment,neighborhood:.residential,seed:10,
            overrides:.init(material:.brick,entrance:.canopy))
        var site = SiteModel(width:18,depth:4,seed:10)
        site.frontage(style,x:0,z:0,width:18,height:16.25,projection:2,sparse:true,entryRise:0.53)
        let slab = try XCTUnwrap(site.parts.first)
        let front = Point(0,8)
        func fit(_ length:Double?,offset:Double = 0,slope:Double = 0,
                 blocked:(Point)->Bool = { _ in false },paved:(Point)->Bool = { _ in false }) -> EntryWalk? {
            EntryWalk.fit(landing:slab,datum:1.67,front:front,axis:Point(1,0),offset:offset,span:18,
                          distance:{ _ in length },ground:{ 2+($0.y-8)*slope },blocked:blocked,paved:paved)
        }
        let path = try XCTUnwrap(fit(8,slope:0.013,paved:{ $0.y<0.35 }))
        XCTAssertEqual(path.center,Point(0,3))
        XCTAssertEqual(path.depth,6)
        XCTAssertEqual(path.width,2)
        XCTAssertEqual(path.color,slab.color)
        XCTAssertEqual(path.start+path.rise,1.67+slab.y+slab.height-slab.rise/2,accuracy:0.0001)
        XCTAssertLessThanOrEqual(abs(path.rise),path.depth*0.07)
        XCTAssertNil(fit(nil))
        XCTAssertNil(fit(2.2))
        XCTAssertNil(fit(13))
        XCTAssertNil(fit(8,offset:8.5))
        XCTAssertNil(fit(8,slope:0.08))
        XCTAssertNil(fit(8,blocked:{ $0.x>0.9 && $0.y==3 }))
        XCTAssertNil(fit(8,paved:{ $0.y==2 }))
    }

    func testFireStationRetainsServiceBaysAndEquipment() {
        let original = SiteModel.fire(width:59,depth:36,seed:32)
        let site = Facility.fire.model(width:59,depth:36,seed:32,neighborhood:.oldTown)
        let style = FacadeStyle.make(use:.fire,neighborhood:.oldTown,seed:32)
        XCTAssertTrue(site.parts.contains { $0.wall == style.encoded(door:false) && $0.color == style.color.rgb })
        XCTAssertEqual(original.parts.filter { $0.kind==0 },site.parts.filter { $0.kind==0 })
    }

    func testHouseEntranceChangesLeaveTheDriveAndRoofInPlace() {
        for seed in UInt32(0)..<32 {
            func home(_ entry:EntranceStyle) -> SiteModel {
                let style = FacadeStyle.make(use:.house,neighborhood:.garden,seed:seed,
                                             overrides:.init(entrance:entry))
                return .house(width:16,depth:13,seed:seed,height:7,roof:0x965137,wall:style.color.rgb,style:style)
            }
            let a = home(.porch), b = home(.canopy)
            XCTAssertEqual(b.parts,home(.canopy).parts)
            XCTAssertEqual(a.entryX,b.entryX)
            XCTAssertEqual(a.garageX,b.garageX)
            XCTAssertEqual(a.parts.filter { $0.kind==3 },b.parts.filter { $0.kind==3 })
            XCTAssertTrue(b.parts.contains { $0.kind==12 && $0.wall.x<0 })
            for part in b.parts {
                let extent = simd_abs(part.position)+part.extent
                XCTAssertTrue(extent.x<=8.000001 && extent.y<=6.500001,"Seed \(seed) · \(part.mesh)")
            }
        }
    }
}
