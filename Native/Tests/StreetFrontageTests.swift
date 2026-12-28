import Foundation
import XCTest
import simd
@testable import EstuaryKit

final class StreetFrontageTests: XCTestCase {
    private var asset: URL {
        URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Assets/Port.esk")
    }

    func testRejoiningACollectorHonoursBlockedGroundAndCrossStreets() throws {
        var (base,_) = try Directory.cruiseAssets(url:asset,seed:148_447_388)
        let tile = CruiseColumn(1085,row:-2890,directory:&base,procedural:true)
        let survey = CitySurvey(tile,Landscape(directory:base,cruise:tile))
        let road = try XCTUnwrap(survey.roads.firstIndex { $0.width>=9.5 })
        let axis = survey.roads[road].axis, normal = Point(-axis.y,axis.x)
        typealias Graph = CitySurvey.Graph
        func link(_ a: Point, _ b: Point) -> Graph.Segment {
            Graph.Segment(a:a,b:b,road:road,component:0,footpath:false)
        }
        let first = link(-axis*180,-axis*42), last = link(axis*42,axis*195)
        let gap = Graph(segments:[first,last],occupied:[],components:[])
        var reserve = Clearing()
        let blocked = gap.refiningBlocks(survey,clear:{ _,_ in false },reserve:&reserve)
        XCTAssertEqual(blocked.segments.count,2)
        let crossing = Graph(segments:[first,last,link(-normal*100,normal*100)],occupied:[],components:[])
        XCTAssertEqual(crossing.refiningBlocks(survey,clear:{ _,_ in true },reserve:&reserve).segments.count,3)
        XCTAssertFalse(reserve.contains(.zero))
        let completed = gap.refiningBlocks(survey,clear:{ _,_ in true },reserve:&reserve)
        XCTAssertEqual(completed.segments.count,3)
        XCTAssertEqual(completed.segments.last?.a,first.b)
        XCTAssertEqual(completed.segments.last?.b,last.a)
        XCTAssertTrue(reserve.contains(.zero))
    }

    func testStaggeredJunctionKeepsFourDestinationsAndRejectsObstructions() throws {
        // The world supplies a street cross-section. The test lays out
        // arbitrary translated and rotated streets, with no world landmarks.
        var (base,_) = try Directory.cruiseAssets(url:asset,seed:148_447_388)
        let tile = CruiseColumn(1085,row:-2890,directory:&base,procedural:true)
        let survey = CitySurvey(tile,Landscape(directory:base,cruise:tile))
        let road = try XCTUnwrap(survey.roads.firstIndex { $0.width<9 })
        typealias Graph = CitySurvey.Graph
        for i in 0..<16 {
            let theta = Double(i)*Double.pi/8
            let u = Point(cos(theta),sin(theta)), v = Point(-u.y,u.x)
            let a = Point(-2357,1024)+u*Double(73*i), b = a+u*10
            let ends = [a-u*110,a+v*97,b+u*80,b-v*65]
            func link(_ a:Point,_ b:Point) -> Graph.Segment {
                Graph.Segment(a:a,b:b,road:road,component:0,footpath:false)
            }
            let g = Graph(segments:[link(ends[0],a),link(a,ends[1]),link(a,b),link(b,ends[2]),link(ends[3],b)],
                          occupied:[],components:[])
            var reserve = Clearing()
            let denied = g.refiningBlocks(survey,clear:{ _,_ in false },reserve:&reserve)
            XCTAssertEqual(denied.segments.count,5)
            let updated = g.refiningBlocks(survey,clear:{ _,_ in true },reserve:&reserve)
            let index = ApproachIndex(survey,updated)
            XCTAssertEqual(updated.segments.count,4)
            XCTAssertEqual(index.streets[ApproachIndex.node(a)]?.count,4)
            for end in ends { XCTAssertEqual(index.streets[ApproachIndex.node(end)]?.count,1) }
        }
    }

    func testLocalCornerCurvesOnlyOnBuildableGround() throws {
        var (base,_) = try Directory.cruiseAssets(url:asset,seed:148_447_388)
        let tile = CruiseColumn(1085,row:-2890,directory:&base,procedural:true)
        let survey = CitySurvey(tile,Landscape(directory:base,cruise:tile))
        let id = try XCTUnwrap(survey.roads.firstIndex { $0.width<8 })
        let a = Point(0,110), b = Point(105,0)
        let graph = CitySurvey.Graph(segments:[
            .init(a:a,b:.zero,road:id,component:0,footpath:false),
            .init(a:.zero,b:b,road:id,component:0,footpath:false)
        ],occupied:[],components:[])
        var reserve = Clearing()
        let blocked = graph.refiningBlocks(survey,clear:{ p,_ in p.x<1 || p.y<1 },reserve:&reserve)
        XCTAssertEqual(blocked.segments.count,2)
        let shore = graph.refiningBlocks(survey,clear:{ _,_ in true },reserve:&reserve,landing:{ $0 == .zero })
        XCTAssertEqual(shore.segments.count,2)
        let curve = graph.refiningBlocks(survey,clear:{ _,_ in true },reserve:&reserve)
        var network = StreetNetworkMap(regional:[])
        for e in curve.segments { network.append(e.a,e.b,.metro) }
        let route = try XCTUnwrap(network.route(from:a,to:b))
        XCTAssertEqual(route.first,a)
        XCTAssertEqual(route.last,b)
        XCTAssertGreaterThan(route.count,8)
        for p in route.dropFirst().dropLast() {
            XCTAssertEqual(simd_distance(p,Point(13,13)),13,accuracy:0.01)
        }
    }

    func testRealignmentRetainsTheFootpathLanding() throws {
        var (base,_) = try Directory.cruiseAssets(url:asset,seed:148_447_388)
        let tile = CruiseColumn(1085,row:-2890,directory:&base,procedural:true)
        let survey = CitySurvey(tile,Landscape(directory:base,cruise:tile))
        typealias Graph = CitySurvey.Graph
        let p = Point(12,0), q = Point.zero, end = Point(12,32)
        func result(pathAt:Point) -> Graph {
            func link(_ a:Point,_ b:Point,_ walk:Bool=false) -> Graph.Segment {
                Graph.Segment(a:a,b:b,road:0,component:0,footpath:walk)
            }
            let g = Graph(segments:[link(Point(-120,0),q),link(q,Point(0,-110)),link(q,p),
                                    link(p,end),link(pathAt,pathAt+Point(80,0),true)],
                          occupied:[],components:[])
            var reserve = Clearing()
            return g.refiningBlocks(survey,clear:{ _,_ in true },reserve:&reserve)
        }
        let updated = result(pathAt:end)
        XCTAssertEqual(updated.segments.count,4)
        XCTAssertTrue(updated.segments.contains { !$0.footpath && $0.a==q && $0.b==end })
        XCTAssertTrue(updated.segments.contains { $0.footpath && $0.a==end })
        XCTAssertEqual(result(pathAt:p).segments.count,5)
    }

    func testNarrowDunmereGrantKeepsTheThroughStreet() throws {
        let (base,_) = try Directory.cruiseAssets(url:asset,seed:1_320_226_459)
        let tile = try CruiseBake(-5978,row:-2448,directory:base)
        let network = try XCTUnwrap(tile.directory.streetNetwork)
        let a = Point(-3889.1,-8864.5), b = Point(-3539.5,-8729.6)
        let path = try XCTUnwrap(network.route(from:a,to:b))
        XCTAssertLessThan(simd_distance(try XCTUnwrap(path.first),a),1)
        XCTAssertLessThan(simd_distance(try XCTUnwrap(path.last),b),1)
        XCTAssertLessThan(zip(path,path.dropFirst()).reduce(0.0) { $0+simd_distance($1.0,$1.1) },380)
        let oldCorner = Point(-3713.9,-8770.2)
        XCTAssertFalse(network.edges.contains { simd_distance($0.a,oldCorner)<1 || simd_distance($0.b,oldCorner)<1 })
    }

    func testFieldHasDirectCollectorAccessWithoutTheTaperedReturns() throws {
        let (base,_) = try Directory.cruiseAssets(url:asset,seed:148_447_388)
        let tile = try CruiseBake(1085,row:-2890,directory:base)
        let network = try XCTUnwrap(tile.directory.streetNetwork)
        let field = try XCTUnwrap(tile.directory.publicSpaces.first {
            $0.use == .football && simd_distance($0.center,Point(-6732,-1268))<60
        })
        XCTAssertGreaterThanOrEqual(field.width,94)
        XCTAssertGreaterThanOrEqual(field.depth,57)
        let a = Point(-6508.6,-1128.0), b = Point(-6429.0,-1110.0)
        let path = try XCTUnwrap(network.route(from:a,to:b))
        XCTAssertLessThan(simd_distance(try XCTUnwrap(path.first),a),1)
        XCTAssertLessThan(simd_distance(try XCTUnwrap(path.last),b),1)
        XCTAssertLessThan(zip(path,path.dropFirst()).reduce(0.0) { $0+simd_distance($1.0,$1.1) },85)
        for old in [Point(-6918.7,-1243.2),Point(-6821.1,-1054.5)] {
            XCTAssertFalse(network.edges.contains { simd_distance($0.a,old)<1 || simd_distance($0.b,old)<1 })
        }
    }
}
