import Foundation
import simd
import XCTest
@testable import EstuaryKit

final class StreetSimplificationTests: XCTestCase {
    private func bake(_ seed:UInt32,_ x:Int,_ row:Int) throws -> CruiseBake {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (base,_) = try Directory.cruiseAssets(url:url,seed:seed)
        return try CruiseBake(x,row:row,directory:base)
    }

    /// Require one shared junction and three usable approaches. A small
    /// elbow next to a tee still has degree three at the tee alone.
    private func checkTee(_ net:StreetNetworkMap, near p:Point, radius:Double) throws -> Point {
        var arms = [Point:[Point]]()
        for e in net.edges {
            if simd_distance(e.a,p)<radius { arms[e.a,default:[]].append(e.b) }
            if simd_distance(e.b,p)<radius { arms[e.b,default:[]].append(e.a) }
        }
        XCTAssertEqual(arms.count,1)
        let tee = try XCTUnwrap(arms.keys.first)
        let neighbors = try XCTUnwrap(arms[tee])
        XCTAssertEqual(neighbors.count,3)
        for (i,q) in neighbors.enumerated() {
            XCTAssertGreaterThan(simd_distance(q,tee),18)
            for r in neighbors.prefix(i) {
                XCTAssertLessThan(simd_dot(simd_normalize(q-tee),simd_normalize(r-tee)),0.65)
            }
        }
        return tee
    }

    func testWarehouseTriangleRetainsLocalAccessWithoutAnExtraStrip() throws {
        let tile = try bake(4_182_473_543,-9946,-8994)
        let net = try XCTUnwrap(tile.directory.streetNetwork)
        let tee = try checkTee(net,near:Point(2609.38,9518.57),radius:15)
        let outer = Point(2707.40,9543.88)
        let path = try XCTUnwrap(net.route(from:tee,to:outer))
        XCTAssertEqual(path.first,tee)
        XCTAssertEqual(path.last,outer)
        XCTAssertLessThan(zip(path,path.dropFirst()).reduce(0.0) {
            $0+simd_distance($1.0,$1.1)
        },180)

        // Inspect the actual Metal rectangles between the two former
        // junctions. Deleting the edge only in the graph leaves stale paint.
        let middle = (outer+Point(2620.76,9521.51))*0.5
        var checked = 0
        tile.bytes.withUnsafeBytes { (raw:UnsafeRawBufferPointer) in
            for draw in tile.directory.draws where draw.mesh=="surface" && !draw.global {
                let parts = raw.baseAddress!.advanced(by:draw.offset).assumingMemoryBound(to:Float.self)
                for i in stride(from:0,to:draw.count*16,by:16) where parts[i+7]==42 || parts[i+7]==43 {
                    let delta = middle-Point(Double(parts[i]),Double(parts[i+2]))
                    guard simd_length_squared(delta)<120*120 else { continue }
                    checked += 1
                    let yaw = Double(parts[i+3])
                    let side = Point(cos(yaw),sin(yaw)), along = Point(-side.y,side.x)
                    XCTAssertTrue(abs(simd_dot(delta,side))>Double(parts[i+4])/2 ||
                                  abs(simd_dot(delta,along))>Double(parts[i+6])/2)
                }
            }
        }
        XCTAssertGreaterThan(checked,0)
    }

    func testHillsideSideStreetMeetsTheTeeWithoutSixMetreJog() throws {
        let tile = try bake(952_140_884,-5104,-3420)
        let net = try XCTUnwrap(tile.directory.streetNetwork)
        let tee = try checkTee(net,near:Point(-3839.96,-1987.40),radius:14)
        let left = Point(-3754.30,-1959.16), right = Point(-3963.65,-1993.76)
        let path = try XCTUnwrap(net.route(from:left,to:right))
        XCTAssertEqual(path.count,3)
        XCTAssertEqual(path.dropFirst().first,tee)
        XCTAssertLessThan(simd_distance(try XCTUnwrap(path.first),left),15)
        XCTAssertEqual(path.last,right)
    }
}
