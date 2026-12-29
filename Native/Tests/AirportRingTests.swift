import XCTest
import simd
@testable import EstuaryKit

final class AirportRingTests: XCTestCase {
    private let shells = ["ovalConcourse","gardenConcourse","wheelConcourse"]

    func testContinuousShellProfiles() throws {
        let asset = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (d,bytes) = try Directory.cruiseAssets(url:asset,seed:1847)
        for name in shells {
            let mesh = try XCTUnwrap(d.meshes[name])
            XCTAssertGreaterThan(mesh.count,0)
            XCTAssertEqual(mesh.count%3,0)
            bytes.withUnsafeBytes { buffer in
                let floats = buffer.baseAddress!.advanced(by:mesh.offset).assumingMemoryBound(to:Float.self)
                var low: Float = 1, high: Float = 0, deviation: Float = 0
                var outer = false, inner = false, skylight = false
                for i in stride(from:0,to:mesh.count*7,by:7) {
                    let p = SIMD2(floats[i],floats[i+2])
                    let n = SIMD3(floats[i+3],floats[i+4],floats[i+5])
                    let radius = simd_length(p)
                    guard radius.isFinite, simd_length(n).isFinite else { return XCTFail("Invalid vertex in \(name)") }
                    low = min(low,radius)
                    high = max(high,radius)
                    deviation = max(deviation,abs(simd_length(n)-1))
                    let face = simd_dot(SIMD2(n.x,n.z),p)
                    if floats[i+6] == 0 {
                        if face > 0.48 { outer = true }
                        if face < -0.33 { inner = true }
                    }
                    if floats[i+6] == 13 && n.y > 0 { skylight = true }
                }
                XCTAssertGreaterThan(low,0.33)
                XCTAssertLessThan(high,0.51)
                XCTAssertLessThan(deviation,0.0001)
                XCTAssertTrue(outer && inner && skylight)
            }
        }
    }

    func testEveryStandFacesOutAndReachesItsLane() throws {
        let cases: [(AirportPlan.Family,Int,Int)] = [(.rotunda,1,41),(.courtyard,2,48),(.necklace,3,53)]
        for (family,count,gates) in cases {
            let plan = AirportPlan(center:.zero,elevation:0,yaw:0,seed:1847,family:family)
            let parts = plan.model().parts
            let rings = parts.filter { shells.contains($0.mesh) }
            XCTAssertEqual(rings.count,count)
            let heads = parts.filter { $0.mesh == "drum" && $0.width == 4.6 }
            XCTAssertEqual(heads.count,gates + 2)
            XCTAssertEqual(plan.layout.contactStands,gates + 2)
            let lines = parts.filter { $0.mesh == "surface" && $0.color == 0xffc548 }
            let lanes = lines.filter { $0.depth == 1.55 }
            let stands = lines.filter { ($0.depth == 1.3 || $0.depth == 1.32) && $0.y == 0.31 }
            XCTAssertEqual(stands.count,gates)
            var positions = [Point]()
            for stand in stands {
                let reach=(stand.width-0.1)/2
                let nose = stand.position-stand.axis*reach
                let wall = nose-stand.axis*(stand.depth==1.32 ? 20:16)
                let lane = stand.position+stand.axis*reach
                XCTAssertGreaterThanOrEqual(simd_distance(wall,lane),stand.depth==1.32 ? 145:125.99)
                let ring = try XCTUnwrap(rings.first {
                    let radial = (wall-$0.position)/Point($0.width/2,$0.depth/2)
                    return abs(simd_length(radial)-1)<0.001
                })
                let axes = Point(ring.width,ring.depth)
                let outward = simd_normalize((wall-ring.position)/(axes*axes))
                XCTAssertGreaterThan(simd_dot(outward,stand.axis),0.999)
                XCTAssertTrue(heads.contains { simd_distance(nose,$0.position)<8 })
                // Include the empty positions in the clearance check.
                let center = nose+stand.axis*19
                for other in positions { XCTAssertGreaterThan(simd_distance(center,other),54) }
                positions.append(center)
                XCTAssertTrue(lanes.contains {
                    let half = $0.width/2
                    let along = simd_dot(lane-$0.position,$0.axis)
                    let closest = $0.position+$0.axis*min(half,max(-half,along))
                    return simd_distance(lane,closest)<1.5
                })
            }
        }
    }
}
