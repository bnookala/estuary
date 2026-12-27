import Metal
import XCTest
import simd
@testable import EstuaryKit

final class CompassTests: XCTestCase {
    private func compare(_ a: CruiseTile,_ b: CruiseTile,south: Bool) {
        let n = a.directory.side
        let u = a.buffer.contents().advanced(by:a.directory.vertices).assumingMemoryBound(to:Float.self)
        let v = b.buffer.contents().advanced(by:b.directory.vertices).assumingMemoryBound(to:Float.self)
        for k in 0..<n {
            let i = (south ? (n-1)*n+k:k*n+n-1)*7
            let j = (south ? k:k*n)*7
            for component in 0..<7 {
                let sign: Float = component==(south ? 2:0) ? -1:1
                if u[i+component] != v[j+component]*sign {
                    XCTFail("Seam \(a.column.index) → \(b.column.index) at \(k), component \(component)")
                    return
                }
            }
        }
    }

    func testCornerCrossingAndReversal() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        let scene = try EstuaryScene(device:device)
        let stream = EstuaryCruise(scene:scene,generation:.reference)
        let renderer = try EstuaryRenderer(scene:scene)
        let queue = try XCTUnwrap(device.makeCommandQueue())
        let pass = MTLRenderPassDescriptor()
        func target(_ format: MTLPixelFormat) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:320,height:180,mipmapped:false)
            d.usage = .renderTarget
            return try XCTUnwrap(device.makeTexture(descriptor:d))
        }
        pass.colorAttachments[0].texture = try target(.bgra8Unorm)
        pass.depthAttachment.texture = try target(.depth32Float)
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        let h = CruiseColumn.width/2, middle = Point(-h,h)
        try stream.prepare(east:middle.x,south:middle.y,velocity:Point(-210,155))
        let resident = try XCTUnwrap(stream.visible(at:middle))
        XCTAssertEqual(resident.count,4)
        compare(resident[0],resident[1],south:false)
        compare(resident[2],resident[3],south:false)
        compare(resident[0],resident[2],south:true)
        compare(resident[1],resident[3],south:true)
        for tile in resident { XCTAssertGreaterThan(tile.metroBuildings,1000) }
        let origin = try XCTUnwrap(resident.first { $0.column.index == .zero })
        XCTAssertTrue(origin.directory.draws.contains { $0.skyline==true })
        var streets = 0
        for batch in origin.directory.draws where batch.mesh=="surface" {
            let data = origin.buffer.contents().advanced(by:batch.offset).assumingMemoryBound(to:Float.self)
            for i in stride(from:0,to:batch.count*16,by:16) where data[i+7]==42 || data[i+7]==43 {
                streets += 1
                if abs(data[i+14]) > 0.07*(data[i+6]-1.3)+0.0001 {
                    XCTFail("A metropolitan street exceeded the road grade")
                    return
                }
            }
        }
        XCTAssertGreaterThan(streets,1000)
        let airport = try XCTUnwrap(origin.column.airport)
        let runway = airport.world(Point(-1100,-850))
        XCTAssertEqual(stream.elevation(east:runway.x,south:runway.y),Float(airport.elevation))
        XCTAssertTrue(origin.directory.tracks.contains { $0.mesh=="airliner" })
        var commands = [MTLCommandBuffer]()
        for delta in [Point(1,-1),Point(-1,1),Point(1,1),Point(-1,-1),Point(2,-2)] {
            let p = middle+delta
            let cmd = try XCTUnwrap(queue.makeCommandBuffer())
            let ok = try renderer.encodeCruise(stream,command:cmd,target:pass,east:p.x,south:p.y,
                                                seconds:62,velocity:simd_normalize(delta)*250)
            XCTAssertTrue(ok)
            cmd.commit()
            commands.append(cmd)
        }
        for cmd in commands {
            cmd.waitUntilCompleted()
            XCTAssertEqual(cmd.status,.completed)
        }
        print("Four-way crossing",stream.statistics)
        XCTAssertThrowsError(try stream.prefetch(east:0,south:.nan))
        XCTAssertThrowsError(try stream.prefetch(east:0,south:0,velocity:Point(0,.infinity)))
        XCTAssertNil(stream.elevation(east:.nan,south:0))
    }

    func testLongJumpAndCornerOfPlanningRegions() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        let scene = try EstuaryScene(device:device)
        let stream = EstuaryCruise(scene:scene,generation:.reference)
        let p = Point(-2.5,2.5)*CruiseColumn.width
        func fingerprint() throws -> Data {
            try stream.prepare(east:p.x,south:p.y)
            let tiles = try XCTUnwrap(stream.visible(at:p))
            XCTAssertEqual(tiles.count,4)
            compare(tiles[0],tiles[1],south:false)
            compare(tiles[2],tiles[3],south:false)
            compare(tiles[0],tiles[2],south:true)
            compare(tiles[1],tiles[3],south:true)
            return Data(bytes:tiles[1].buffer.contents(),count:tiles[1].buffer.length)
        }
        let previous = try fingerprint()
        try stream.prefetch(east:0,south:0,velocity:Point(1000,-100))
        try stream.prepare(east:9_911_778_123,south:-8_765_000_000,velocity:Point(240,10))
        XCTAssertLessThanOrEqual(stream.statistics.resident,9)
        XCTAssertNil(stream.visible(at:p))
        XCTAssertGreaterThanOrEqual(stream.statistics.evicted,4)
        XCTAssertEqual(try fingerprint(),previous)
    }

    func testSharedRoadPasses() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Assets/Port.esk")
        let raw = try Data(contentsOf:url)
        let end = 8 + raw.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset:4,as:UInt32.self)) }
        let base = try JSONDecoder().decode(Directory.self,from:raw[8..<end])
        var links = 0
        func tile(_ x: Int,_ z: Int,_ revision: Int) -> CruiseColumn {
            var d = base
            return CruiseColumn(x,row:z,revision:revision,directory:&d)
        }
        for x in -6...6 {
            for z in -6...6 {
                let a = tile(x,z,0), b = tile(x+1,z,2), c = tile(x,z+1,1)
                XCTAssertEqual(a.origin+a.eastPass,b.origin+b.westPass)
                XCTAssertEqual(a.southPass.map { $0+a.origin },c.northPass.map { $0+c.origin })
                if a.southPass != nil { links += 1 }
            }
        }
        XCTAssertGreaterThan(links,40)
    }

    func testDifficultSites() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        let scene = try EstuaryScene(device:device)
        let locations = [(2,-4),(4,1),(5,40),(-15,60),(15,55),(-20,60),(10,60),(20,60),(-5,55),(-10,60),(0,60)]
        for (x,z) in locations {
            try autoreleasepool {
                let tile = try CruiseTile(x,row:z,scene:scene)
                XCTAssertGreaterThan(tile.buildings,0)
                XCTAssertLessThanOrEqual(tile.column.revision,3)
                if x%5==0 {
                    XCTAssertNotNil(tile.column.airport)
                    XCTAssertTrue(tile.directory.tracks.contains { $0.mesh=="airliner" })
                }
            }
        }
    }
}
