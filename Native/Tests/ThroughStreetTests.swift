import Foundation
import XCTest
import simd
@testable import EstuaryKit

final class ThroughStreetTests: XCTestCase {
    func testDetachedMetro() throws {
        try check(seed:1_968_414_193, x:175, row:-335)
    }

    func testContourConnectionToUplandDistrict() throws {
        // The nearest chord to this district would require over 13% grade.
        try check(seed:566_241_005, x:78_954, row:93_776)
    }

    func testKingsfield() throws {
        try check(seed:93_180_043, x:0, row:0)
    }

    private func check(seed:UInt32, x:Int, row:Int) throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Assets/Port.esk")
        let (base,_) = try Directory.cruiseAssets(url:url,seed:seed)
        let tile = try CruiseBake(x,row:row,directory:base)
        let network = try XCTUnwrap(tile.directory.streetNetwork)
        let c = tile.column
        let passes = [c.roadWest,c.roadEast,c.northPass,c.southPass].compactMap { $0 }
        let towns = c.towns.map { tile.directory.stops[$0].center }
        XCTAssertGreaterThan(network.bridgeConnectors,0)
        XCTAssertTrue(network.edges.contains { $0.kind == .connector })
        XCTAssertFalse(towns.isEmpty)

        // Reconstruct components strictly from emitted, centimetre-quantized
        // endpoints. Do not assume distinct regional roads share a component.
        var parent = [Point:Point]()
        func root(_ p:Point) -> Point {
            var x = p
            while let y = parent[x] {
                if let z = parent[y] { parent[x] = z }
                x = y
            }
            return x
        }
        var vertices = Set<Point>()
        for edge in network.edges {
            vertices.insert(edge.a)
            vertices.insert(edge.b)
            let a = root(edge.a), b = root(edge.b)
            if a != b { parent[a] = b }
        }
        func nearest(_ p:Point) throws -> Point {
            try XCTUnwrap(vertices.min { simd_distance_squared($0,p) < simd_distance_squared($1,p) })
        }
        let origin = root(try nearest(XCTUnwrap(passes.first)))
        for site in passes + towns + [c.metro.center - c.origin] {
            let stop = try nearest(site)
            XCTAssertEqual(root(stop),origin,"Detached site at \(site)")
        }
        var total = 0.0, reachable = 0.0
        for edge in network.edges where edge.kind == .metro {
            let metres = simd_distance(edge.a,edge.b)
            total += metres
            if root(edge.a) == origin { reachable += metres }
        }
        XCTAssertGreaterThan(reachable,0.99 * total)
        // The planner sums unsplit spans before rounding the endpoints.
        XCTAssertEqual(total,network.metroMetres,accuracy:total * 0.00001)
        XCTAssertEqual(reachable,network.servedMetres,accuracy:total * 0.00001)
        checkDraws(tile,network)
    }

    private func checkDraws(_ tile:CruiseBake,_ network:StreetNetworkMap) {
        // Recover both endpoints from the Metal instances, removing the
        // joint overlap of the corresponding road design. Index by start X.
        var surfaces = [Int:[(Point,Point,StreetNetworkMap.Kind)]]()
        tile.bytes.withUnsafeBytes { (bytes:UnsafeRawBufferPointer) in
            for draw in tile.directory.draws where draw.mesh == "surface" {
                let p = bytes.baseAddress!.advanced(by:draw.offset).assumingMemoryBound(to:Float.self)
                for i in stride(from:0,to:draw.count*16,by:16) {
                    let kind: StreetNetworkMap.Kind
                    let overlap: Double
                    // Short local stitches, collectors and river arterials.
                    if (p[i+7]==42 && p[i+4]==10.9) || (p[i+7]==30 && p[i+4]==10) ||
                       (p[i+7]==31 && p[i+4]==12.6) {
                        kind = .connector
                        overlap = p[i+7]==42 ? 1.3:0.12
                    } else if p[i+7]==5 && p[i+4]==7.3 {
                        kind = .stationDrive
                        overlap = 0.10
                    } else { continue }
                    let mid = Point(Double(p[i]),Double(p[i+2]))
                    let yaw = Double(p[i+3])
                    let half = Point(-sin(yaw),cos(yaw)) * ((Double(p[i+6])-overlap)/2)
                    let a = mid-half
                    surfaces[Int(floor(a.x)),default:[]].append((a,mid+half,kind))
                }
            }
        }
        for edge in network.edges where edge.kind == .connector || edge.kind == .stationDrive {
            let x = Int(floor(edge.a.x))
            let found = (x-1...x+1).contains { bin in
                surfaces[bin,default:[]].contains { pair in
                    pair.2 == edge.kind && simd_distance(edge.a,pair.0)<0.015 && simd_distance(edge.b,pair.1)<0.015
                }
            }
            if !found { return XCTFail("Missing road surface for \(edge.a) to \(edge.b)") }
        }
    }
}
