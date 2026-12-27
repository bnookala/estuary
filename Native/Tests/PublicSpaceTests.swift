import Metal
import XCTest
import simd
@testable import EstuaryKit

final class PublicSpaceTests: XCTestCase {
    func testFitRespectsEveryStreetAndRejectsBlockedOrSteepGround() throws {
        let corners = [Point(-100,-62),Point(106,-60),Point(82,68),Point(-94,61)]
        let streets = corners.indices.map {
            PublicSpace.Edge(a:corners[$0],b:corners[($0+1)%4],margin:7)
        }
        func site(_ seed:UInt32, grade:Double = 0.003, reserved:Bool = false) -> PublicSpace? {
            PublicSpace.fit(streets,center:.zero,seed:seed,jobs:0.5,density:0.84,
                            ground:{ 10+grade*$0.x },blocked:{ reserved && $0.x > 22 })
        }
        let park = try XCTUnwrap(site(1847))
        for x in [-park.width/2,park.width/2] {
            for z in [-park.depth/2,park.depth/2] {
                let point = park.point(x,z)
                for e in streets {
                    let u = simd_normalize(e.b-e.a)
                    XCTAssertGreaterThanOrEqual(simd_dot(point-e.a,Point(-u.y,u.x)),e.margin-0.001)
                }
            }
        }
        XCTAssertNil(site(31,grade:0.08))
        XCTAssertNil(site(31,reserved:true))
        XCTAssertEqual(park.use,site(1847)?.use)
        let candidates = [(1,Point(0,0),0.5,350.0),(2,Point(200,0),0.8,350.0),(3,Point(740,0),0.7,350.0)]
        XCTAssertEqual(PublicSpace.winners(candidates),[2,3])
        XCTAssertEqual(PublicSpace.winners(candidates.reversed()),[2,3])
    }

    func testPublicSitesAndTrainService() throws {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let scene = try EstuaryScene(device:device)
        let fixed = scene.directory.publicSpaces
        XCTAssertTrue(fixed.contains { $0.town==0 })
        XCTAssertTrue(fixed.contains { $0.town==8 })
        XCTAssertGreaterThan(Set(fixed.map(\.use)).count,3)
        let tile = try CruiseTile(0,scene:scene)
        let d = tile.directory
        let network = try XCTUnwrap(d.metroRail)
        let sites = d.publicSpaces.filter { $0.town==nil }
        XCTAssertGreaterThan(sites.count,45)
        XCTAssertTrue(sites.allSatisfy { !network.near($0.center) })
        XCTAssertEqual(Set(sites.map(\.use)),Set(PublicSpace.Use.allCases))
        XCTAssertEqual(network.lines.count,2)
        // The woodland pass used to run before these fields were known.
        for batch in d.draws where batch.mesh=="conifer" {
            let origin = Point(Double(batch.x),Double(batch.z))
            let nearby = sites.filter { simd_distance_squared($0.center,origin)<500*500 }
            if nearby.isEmpty { continue }
            let data = tile.buffer.contents().advanced(by:batch.offset).assumingMemoryBound(to:Float.self)
            for i in stride(from:0,to:batch.count*16,by:16) {
                let q = Point(Double(data[i]),Double(data[i+2]))
                for site in nearby {
                    let v = q-site.center
                    if abs(simd_dot(v,site.axis))<site.width/2 && abs(simd_dot(v,site.normal))<site.depth/2 {
                        XCTFail("A forest tree intrudes on a recreation site")
                        return
                    }
                }
            }
        }
        let services = d.tracks.filter { $0.mesh=="railcar" }
        XCTAssertEqual(services.count,network.lines.count*10)
        for t in services {
            let p = tile.buffer.contents().advanced(by:t.offset).assumingMemoryBound(to:SIMD4<Float>.self)
            var speed = 0.0, paused = 0
            for i in 0..<t.count {
                let a = p[i], b = p[(i+1)%t.count]
                let delta = simd_distance(Point(Double(a.x),Double(a.z)),Point(Double(b.x),Double(b.z)))
                speed = max(speed,delta*Double(t.count)/Double(t.period))
                if delta<0.001 { paused += 1 }
            }
            XCTAssertGreaterThan(speed,12)
            XCTAssertLessThan(speed,35)
            XCTAssertGreaterThan(paused,t.count/20)
        }
    }

    func testMetroProfiles() throws {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let scene = try EstuaryScene(device:device)
        var hubs = 0
        for m in MetroScale.destinations(seed:1847) {
            try autoreleasepool {
                let k = EstuaryCruise.index(m.center)
                let tile = try CruiseTile(k.x,row:k.y,scene:scene)
                let rail = try XCTUnwrap(tile.directory.metroRail)
                var distance = 0.0, top = 0.0, stops = 0
                for line in rail.lines {
                    distance += line.length
                    stops += line.stops.count
                    XCTAssertGreaterThanOrEqual(line.stops.count,3)
                    for (a,b) in zip(line.nodes,line.nodes.dropFirst()) {
                        top = max(top,abs(a.y-b.y)/simd_distance(a.p,b.p))
                        XCTAssertGreaterThan(a.ground,1.5)
                        XCTAssertGreaterThanOrEqual(a.y-a.ground,9.49)
                        XCTAssertLessThan(max(abs(a.p.x),abs(a.p.y)),CruiseColumn.width/2-200)
                    }
                    for i in line.stops {
                        XCTAssertEqual(line.nodes[i].y,line.nodes[max(0,i-2)].y)
                        XCTAssertEqual(line.nodes[i].y,line.nodes[min(line.nodes.count-1,i+2)].y)
                    }
                }
                if rail.lines.count==2 {
                    hubs += 1
                    let a = rail.lines[0], b = rail.lines[1]
                    let l = a.nodes[a.interchange], h = b.nodes[b.interchange]
                    XCTAssertEqual(l.p,h.p)
                    XCTAssertGreaterThanOrEqual(h.y-l.y,12.49)
                    stops -= 1
                }
                let sites = tile.directory.publicSpaces.filter { $0.town==nil }
                print("Civic",m.reference,"parks",sites.count,"lines",rail.lines.count,"stations",stops,
                      "metres",Int(distance),"max grade",top)
                XCTAssertLessThanOrEqual(top,Alignment.railway.grade)
                XCTAssertGreaterThan(sites.count,5)
            }
        }
        XCTAssertGreaterThanOrEqual(hubs,5)
    }
}
