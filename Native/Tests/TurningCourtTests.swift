import XCTest
import simd
@testable import EstuaryKit

final class TurningCourtTests:XCTestCase {
    func testVehicleSizeTerrainAndClearance() throws {
        let u = Point(0.6,0.8)
        let slope = Point(0.03,-0.02)
        func fit(_ freight:Bool = false, compact:Bool = false, obstacle:Point? = nil) -> TurningCourt? {
            TurningCourt.fit(center:.zero,axis:u,width:7.5,industrial:freight,compact:compact,
                ground:{ 20+simd_dot(slope,$0) },
                blocked:{ p in obstacle.map { simd_distance(p,$0)<1 } ?? false })
        }
        let small = try XCTUnwrap(fit(compact:true))
        let house = try XCTUnwrap(fit())
        let freight = try XCTUnwrap(fit(true))
        XCTAssertLessThan(small.radius,house.radius)
        XCTAssertEqual(house.depth,2*house.radius)
        XCTAssertGreaterThan(freight.radius,house.radius)
        XCTAssertEqual(freight.depth,17)
        XCTAssertLessThan(simd_distance(freight.grade,slope),1e-9)
        XCTAssertNil(fit(obstacle:.zero))
        XCTAssertNil(fit(obstacle:Point(house.radius+1.25,0)))
        XCTAssertNil(fit(true,obstacle:u*9.75+Point(u.y,-u.x)*21.75))
        for ground:(Point)->Double in [{ $0.x*0.06 },{ $0.y>5 ? 12:10 }] {
            XCTAssertNil(TurningCourt.fit(center:.zero,axis:u,width:7.5,industrial:false,
                                           ground:ground,blocked:{ _ in false }))
        }
    }

    func testDrivewaysFindTheNearestCurbAndStayOnTheirOwnStreet() throws {
        func street(_ industrial:Bool) throws -> TurningCourt.Frontages.Street {
            let court = try XCTUnwrap(TurningCourt.fit(center:.zero,axis:Point(1,0),
                width:7.5,industrial:industrial,ground:{ _ in 6 },blocked:{ _ in false }))
            return .init(head:court,length:94)
        }
        let houses = try street(false), yard = try street(true)
        let inward = Point(0,1)
        XCTAssertTrue(houses.serves(Point(-80,0)))
        XCTAssertFalse(houses.serves(Point(-100,0)))
        XCTAssertFalse(houses.serves(Point(-80,10)))
        let straight = try XCTUnwrap(houses.driveway(from:Point(-48,16),inward:inward))
        XCTAssertEqual(straight,10.6,accuracy:0.01)
        let curved = try XCTUnwrap(houses.driveway(from:Point(-5,16),inward:inward))
        XCTAssertLessThan(curved,straight)
        XCTAssertEqual(yard.driveway(from:Point(-4,-24),inward:-inward),3.5)
        XCTAssertNil(yard.driveway(from:Point(-4,15),inward:inward))
        XCTAssertNil(houses.driveway(from:Point(-89,16),inward:inward))
    }

    func testParcelAccessEndsAtActualPavementInBothDirections() {
        let g = CitySurvey.Graph(segments:[
            .init(a:.zero,b:Point(40,0),road:1,component:0,footpath:false),
            .init(a:Point(75,0),b:Point(40,0),road:1,component:0,footpath:false),
            .init(a:Point(75,0),b:Point(120,0),road:1,component:0,footpath:true),
            .init(a:Point(170,0),b:Point(268,0),road:1,component:0,footpath:false)
        ],occupied:[],components:[])
        let access = TurningCourt.Frontages([1,2],g)
        let u = Point(1,0)
        XCTAssertEqual(access.range(1,from:.zero,along:u,lo:5,hi:116).1,75)
        XCTAssertEqual(access.range(1,from:Point(116,0),along:-u,lo:0,hi:116).0,41)
        XCTAssertEqual(access.range(1,from:Point(170,0),along:u,lo:0,hi:120).1,98)
        XCTAssertEqual(access.range(2,from:.zero,along:u,lo:0,hi:90).1,0)
        XCTAssertEqual(access.range(3,from:.zero,along:u,lo:0,hi:90).1,90)
    }

    func testFieldAccessTerminatesAndThroughRoutesRemainRoutable() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (base,_) = try Directory.cruiseAssets(url:url,seed:148_447_388)
        let tile = try CruiseBake(1085,row:-2890,directory:base)
        let net = try XCTUnwrap(tile.directory.streetNetwork)
        let land = Landscape(directory:tile.directory,cruise:tile.column)
        XCTAssertTrue(net.turningCourts.contains { $0.industrial })
        let tip = try XCTUnwrap(net.turningCourts.first { simd_distance($0.center,Point(-6903,-1510))<25 })
        XCTAssertFalse(tip.industrial)
        let p = ApproachIndex.node(tip.center)
        let entrance = Point(-6900.73,-1216.75)
        let path = try XCTUnwrap(net.route(from:p,to:entrance))
        XCTAssertEqual(path.first,p)
        XCTAssertEqual(path.last,entrance)
        XCTAssertLessThan(zip(path,path.dropFirst()).reduce(0.0){ $0+simd_distance($1.0,$1.1) },335)
        var exits = [Point:Int]()
        for (i,edge) in net.edges.enumerated() {
            if net.connectorWidths[i] != nil { XCTAssertEqual(edge.kind,.connector) }
            exits[edge.a,default:0] += 1
            exits[edge.b,default:0] += 1
        }
        var termini = Set<Point>()
        for court in net.turningCourts {
            let q = ApproachIndex.node(court.center)
            XCTAssertTrue(termini.insert(q).inserted)
            XCTAssertEqual(exits[q],1)
            XCTAssertFalse(land.isWet(q))
            XCTAssertLessThan(simd_length(court.grade),0.07)
        }
        var rendered = Set<Point>()
        tile.bytes.withUnsafeBytes { (data:UnsafeRawBufferPointer) in
            for batch in tile.directory.draws where batch.mesh=="surface" && !batch.global {
                let parts = data.baseAddress!.advanced(by:batch.offset).assumingMemoryBound(to:Float.self)
                for i in stride(from:0,to:batch.count*16,by:16) where parts[i+7]==59 || parts[i+7]==60 {
                    rendered.insert(ApproachIndex.node(Point(Double(parts[i]),Double(parts[i+2]))))
                }
            }
        }
        // Quantise the expected position after the same Double to Float upload.
        let expected = Set(net.turningCourts.map { ApproachIndex.node(Point(SIMD2<Float>($0.center))) })
        XCTAssertEqual(rendered.count,expected.count)
        XCTAssertTrue(rendered == expected)
    }
}
