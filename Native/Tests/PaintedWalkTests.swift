import XCTest
import simd
@testable import EstuaryKit

final class PaintedWalkTests: XCTestCase {
    private func style(_ entrance:EntranceStyle) -> FacadeStyle {
        FacadeStyle.make(use:.apartment,neighborhood:.residential,seed:18,
                         overrides:.init(entrance:entrance))
    }

    private func fit(_ entrance:EntranceStyle = .plain, offset:Double = 0, gap:Double? = 6,
                     ground:(Point)->Double = { _ in 8 }, blocked:(Point)->Bool = { _ in false },
                     paved:(Point)->Bool = { _ in false }) -> EntryWalk? {
        EntryWalk.fitPainted(style:style(entrance),front:Point(0,6),axis:Point(1,0),
                             offset:offset,span:8,distance:{ _ in gap },
                             ground:ground,blocked:blocked,paved:paved)
    }

    func testRotatedWalkEndsAtFacadeAndOverlapsOnlyTheSidewalk() throws {
        let axis = Point(-0.8,0.6), inward = Point(-axis.y,axis.x)
        let road = axis*60, door = axis*20+inward*11.3
        let graph = CitySurvey.Graph(segments:[
            .init(a:.zero,b:road,road:0,component:0,footpath:false)
        ],occupied:[],components:[])
        let frontage = HomeFrontage(graph,roads:1,widths:[8],
                                    mouths:StreetMouths(graph,widths:[8],network:nil))
        var paving = PavementSetbacks()
        paving.street(.zero,road,halfWidth:5.65)
        let facade = style(.canopy)
        let path = try XCTUnwrap(EntryWalk.fitPainted(style:facade,front:door,axis:axis,
            offset:0,span:8,distance:{ width in
                frontage.gap(0,from:door,inward:inward,width:width,infill:true)
            },ground:{ 8+0.04*simd_dot($0,inward) },blocked:{ _ in false },paved:paving.paved))
        let v = Point(-sin(path.yaw),cos(path.yaw))
        XCTAssertLessThan(simd_distance(path.center+v*(path.depth/2),door),1e-8)
        XCTAssertLessThan(simd_distance(path.center-v*(path.depth/2),axis*20+inward*5.3),1e-8)
        XCTAssertEqual(path.start+path.rise,8+0.04*11.3+0.15,accuracy:1e-8)
        XCTAssertEqual(path.color,facade.darkTrim ? 0xb1a797:0xc6bcaa)
        XCTAssertEqual(path.level,2)
        XCTAssertTrue(path.planting.isEmpty && path.shrubs.isEmpty)
    }

    func testDoorWidthAndShiftedLotLimits() {
        XCTAssertEqual(fit(.plain)?.width,1.5)
        XCTAssertEqual(fit(.porch)?.width,1.5)
        XCTAssertEqual(fit(.canopy)?.width,2)
        XCTAssertEqual(fit(.portico)?.width,2)
        XCTAssertNil(fit(.shopfront))
        for offset in [-3.2,3.2] {
            XCTAssertNotNil(fit(.plain,offset:offset))
            XCTAssertNil(fit(.canopy,offset:offset))
        }
        XCTAssertNil(fit(gap:nil))
        XCTAssertNil(fit(gap:1.19))
        XCTAssertNil(fit(gap:10.01))
    }

    func testSurveyChecksGradeAndBothEdgesOfTheWholeRun() {
        XCTAssertNotNil(fit(ground:{ 8-0.06*$0.y }))
        XCTAssertNil(fit(ground:{ 8-0.07*$0.y }))
        XCTAssertNil(fit(ground:{ 8+0.08*$0.y }))
        XCTAssertNil(fit(ground:{ $0.x>0.7 && $0.y==3 ? 9:8 }))
        XCTAssertNil(fit(blocked:{ $0.x < -0.7 && $0.y==6 }))
        XCTAssertNil(fit(blocked:{ $0.y==0 }))
        XCTAssertNotNil(fit(paved:{ $0.y<0.35 }))
        XCTAssertNil(fit(paved:{ $0.x>0.7 && $0.y==3 }))
    }
}
