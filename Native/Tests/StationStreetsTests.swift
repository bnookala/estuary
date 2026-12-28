import Foundation
import XCTest
import simd
@testable import EstuaryKit

final class StationStreetsTests:XCTestCase {
    func testApproachPavesThroughToCollectorsWithoutBlanketingFarmNetwork() {
        let a = Point(-100,0), b = Point.zero, c = Point(100,0)
        let d = Point(-100,125), e = Point(100,125)
        let roads = [
            RoadEdge(a:a,b:b,form:.farm), RoadEdge(a:b,b:c,form:.farm),
            RoadEdge(a:a,b:d,form:.farm), RoadEdge(a:c,b:e,form:.distributor),
            RoadEdge(a:d,b:e,form:.distributor), RoadEdge(a:a,b:Point(-350,0),form:.farm)
        ]
        XCTAssertEqual(StationStreets.paving(roads,landings:[b]),[0,1,2])
        XCTAssertEqual(StationStreets.paving(roads,landings:[Point(-30,0)]),[0,1,2])
        XCTAssertTrue(StationStreets.paving(roads,landings:[]).isEmpty)
    }

    func testRaisedBayRampEntersStreetSquarely() throws {
        let start = Point(0,0), end = Point(116,30)
        let surveyed = try XCTUnwrap(RoutePlanner(ground:{ _ in 12 }).profile(
            StationStreets.ramp(from:start,to:end,along:Point(1,0),out:Point(0,1)),start:17.75,end:12.24))
        let route = StationStreets.landing(surveyed)
        let shoulder = try XCTUnwrap(route.samples.dropLast().last)
        XCTAssertGreaterThan(route.length-shoulder.distance,8)
        XCTAssertEqual(shoulder.level,12.24,accuracy:0.001)
        XCTAssertEqual(route.samples[0].level,17.75,accuracy:0.001)
        let directions = zip(route.samples,route.samples.dropFirst()).map { a,b -> Point in
            XCTAssertLessThanOrEqual(abs(a.level-b.level)/simd_distance(a.point,b.point),0.07)
            return simd_normalize(b.point-a.point)
        }
        XCTAssertGreaterThan(try XCTUnwrap(directions.first?.y),0.99)
        XCTAssertGreaterThan(try XCTUnwrap(directions.last?.y),0.99)
        for (a,b) in zip(directions,directions.dropFirst()) {
            XCTAssertGreaterThan(simd_dot(a,b),cos(12 * Double.pi/180))
        }
    }

    func testCollectorElbowsAreRoutableArcsButGatesAndJunctionsStayPut() throws {
        let a = Point(-130,0), b = Point.zero, c = Point(8,120), d = Point(115,0)
        let streets = [RoadEdge(a:b,b:a,form:.distributor),RoadEdge(a:b,b:c,form:.distributor)]
        let rounded = Settlements.roundElbows(streets,fixed:[])
        let path = try XCTUnwrap(StreetNetworkMap(regional:rounded).route(from:a,to:c))
        XCTAssertGreaterThan(path.count,7)
        XCTAssertFalse(path.contains(b))
        XCTAssertEqual(path.first,a)
        XCTAssertEqual(path.last,c)
        for i in 1..<(path.count-1) {
            let u = simd_normalize(path[i]-path[i-1]), v = simd_normalize(path[i+1]-path[i])
            XCTAssertGreaterThan(simd_dot(u,v),cos(12 * Double.pi/180))
        }
        XCTAssertEqual(Settlements.roundElbows(streets,fixed:[b]).count,2)
        let tee = streets+[RoadEdge(a:d,b:b,form:.farm)]
        XCTAssertEqual(Settlements.roundElbows(tee,fixed:[]).count,3)
    }

    func testQuayExitAvoidsTheCraneApron() {
        let stop = RegionalRail.Stop(name:"Wharf",role:.yard,p:Point(530,-230),
                                    axis:Point(0.6,0.8),level:8,wharf:210)
        let paths = stop.loadingCircuit()
        XCTAssertTrue(paths.contains { $0.contains(stop.at(-206,72)) })
        for p in paths.flatMap({ $0 }) {
            XCTAssertLessThanOrEqual(simd_dot(p-stop.p,stop.side),94.01)
        }
    }

    func testNorthfordTruckCircuitAndPassengerCurbAreSeparateAndRoutable() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (base,_) = try Directory.cruiseAssets(url:url,seed:604_467_687)
        let tile = try CruiseBake(-2214,row:2871,directory:base)
        let railway = try XCTUnwrap(tile.directory.regionalRail)
        let yard = try XCTUnwrap(railway.stops.first { $0.name=="Northford" })
        let streets = try XCTUnwrap(tile.directory.streetNetwork)
        var publicNodes = Set<Point>(), links = [Point:Set<Point>]()
        for e in streets.edges {
            if e.kind != .stationDrive {
                publicNodes.insert(e.a)
                publicNodes.insert(e.b)
                continue
            }
            XCTAssertTrue(links[e.a,default:[]].insert(e.b).inserted)
            XCTAssertTrue(links[e.b,default:[]].insert(e.a).inserted)
        }
        func reachable(_ p:Point) throws -> Set<Point> {
            let start = try XCTUnwrap(links.keys.first { simd_distance($0,p)<0.01 })
            var seen:Set<Point> = [start], stack = [start]
            while let u = stack.popLast() {
                for v in links[u] ?? [] where seen.insert(v).inserted { stack.append(v) }
            }
            XCTAssertFalse(seen.isDisjoint(with:publicNodes))
            return seen
        }
        let passenger = try reachable(yard.at(-87,-27))
        let freight = try reachable(yard.at(18,94))
        XCTAssertTrue(passenger.isDisjoint(with:freight))
        for path in yard.loadingCircuit() {
            for p in path {
                XCTAssertTrue(freight.contains { simd_distance($0,p)<0.01 })
                // Both faces follow the yard's flat deck and remain wholly
                // within its reservation, away from the tracks.
                XCTAssertGreaterThan(simd_dot(p-yard.p,yard.side),49)
                XCTAssertLessThanOrEqual(simd_dot(p-yard.p,yard.side),94.01)
                XCTAssertLessThan(abs(simd_dot(p-yard.p,yard.axis)),yard.half)
            }
        }
    }
}
