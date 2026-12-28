import XCTest
import simd
@testable import EstuaryKit

final class MountainAccessTests: XCTestCase {
    func testPassKeepsTeesApartAndRejectsUnsafeOrRegionalArms() throws {
        typealias Anchor = StreetNetworkMap.Anchor
        let planner = RoutePlanner(ground:{ _ in 10 })
        let route = try XCTUnwrap(planner.profile([.zero,Point(2200,0)],start:10.5,end:10.5))
        let exits = [
            Anchor(p:Point(550,50),y:10.3,district:1),
            Anchor(p:Point(770,65),y:10.3,district:2),   // too near the first tee
            Anchor(p:Point(1100,60),y:10.3,district:-1), // regional
            Anchor(p:Point(1320,66),y:10.3,district:1),  // same subdivision
            Anchor(p:Point(1540,48),y:19,district:3),    // steep
            Anchor(p:Point(1870,55),y:10.3,district:4)
        ]
        let tees = StreetNetworkMap.passAccess(route,district:8,planner:planner,
            nearby:{ _ in exits },obstructed:{ $0.a.district==4 },allowed:{ _ in true })
        XCTAssertEqual(tees.map { $0.offer.a.district },[1])
        XCTAssertEqual(tees.first?.offer.b.p,Point(550,0))
        let blocked = StreetNetworkMap.passAccess(route,district:8,planner:planner,
            nearby:{ _ in exits },obstructed:{ _ in false },allowed:{ _ in false })
        XCTAssertTrue(blocked.isEmpty)
    }

    func testRoadAndBothTeesHaveContinuousRenderedPavement() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (base,_) = try Directory.cruiseAssets(url:url,seed:1_336_986_964)
        let tile = try CruiseBake(-86341,row:-99662,directory:base)
        let network = try XCTUnwrap(tile.directory.streetNetwork)
        for (a,b) in [(Point(6312.65,573.28),Point(6324.69,564.69)),
                      (Point(5920.69,436.47),Point(5982.20,327.10))] {
            let route = try XCTUnwrap(network.route(from:a,to:b))
            XCTAssertEqual(route.first,a)
            XCTAssertEqual(route.last,b)
            let run = zip(route,route.dropFirst()).reduce(0.0) { $0+simd_distance($1.0,$1.1) }
            XCTAssertLessThan(run,simd_distance(a,b)*1.02)
            var paved = 0
            var approachLevels = [Float]()
            tile.bytes.withUnsafeBytes { (bytes:UnsafeRawBufferPointer) in
                for draw in tile.directory.draws where draw.mesh=="surface" {
                    let p = bytes.baseAddress!.advanced(by:draw.offset).assumingMemoryBound(to:Float.self)
                    for i in stride(from:0,to:draw.count*16,by:16) where p[i+7]==30 {
                        let mid = Point(Double(p[i]),Double(p[i+2]))
                        if simd_distance(mid,b)>run+25 { continue }
                        let yaw = Double(p[i+3]), length = Double(p[i+6])-0.12
                        let half = Point(-sin(yaw),cos(yaw))*(length/2)
                        let x = mid-half, z = mid+half
                        // Each strip stores its starting elevation and signed rise.
                        if simd_distance(x,b)<0.015 && p[i+12]>0 { approachLevels.append(p[i+1]) }
                        if simd_distance(z,b)<0.015 && p[i+13]>0 { approachLevels.append(p[i+1]+p[i+14]) }
                        if zip(route,route.dropFirst()).contains(where:{
                            simd_distance(x,$0)<0.015 && simd_distance(z,$1)<0.015
                        }) {
                            XCTAssertLessThanOrEqual(abs(Double(p[i+14])),length*0.07)
                            paved += 1
                        }
                    }
                }
            }
            XCTAssertEqual(paved,route.count-1)
            XCTAssertEqual(approachLevels.count,3)
            let low = try XCTUnwrap(approachLevels.min())
            let high = try XCTUnwrap(approachLevels.max())
            XCTAssertLessThan(high-low,0.01,"Pavement heights at \(b) differ: \(approachLevels)")
        }
    }
}
