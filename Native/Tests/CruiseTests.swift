import Metal
import XCTest
@testable import EstuaryKit

final class CruiseTests: XCTestCase {
    private final class Probe {
        weak var buffer: MTLBuffer?
        @inline(never) func watch(_ stream: EstuaryCruise) -> Data {
            let tile = stream.snapshot()[0]
            buffer = tile.buffer
            return Data(bytes:tile.buffer.contents(),count:tile.buffer.length)
        }
    }
    func testRollingWorld() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        let scene = try EstuaryScene(device:device)
        let stream = EstuaryCruise(scene:scene,generation:.reference)
        let width = CruiseColumn.width
        var times = [Double](), peak = 0, buildings = 0
        var families = Set<String>()
        func copy(_ tile: CruiseTile) -> Data {
            Data(bytes:tile.buffer.contents(),count:tile.buffer.length)
        }
        func checkBoundary(_ west: CruiseTile,_ east: CruiseTile) {
            let d = west.directory
            XCTAssertEqual(west.column.key+1,east.column.key)
            // Terrain vertices store x, elevation, z, normal and packed biome.
            let a = west.buffer.contents().advanced(by:d.vertices).assumingMemoryBound(to:Float.self)
            let b = east.buffer.contents().advanced(by:east.directory.vertices).assumingMemoryBound(to:Float.self)
            for row in 0..<d.side {
                let l = (row*d.side+d.side-1)*7, r = row*d.side*7
                XCTAssertEqual(a[l],-b[r])
                for k in 1...6 { XCTAssertEqual(a[l+k],b[r+k]) }
            }
        }
        try stream.prepare(east:0)
        let probe = Probe()
        let origin = autoreleasepool { probe.watch(stream) }
        for i in 0...32 {
            // As in the Mac render loop, drain temporary Objective-C
            // references before checking the previous frame's resources.
            try autoreleasepool {
                try stream.prepare(east:Double(i)*width)
                let tiles = stream.snapshot()
                let stats = stream.statistics
                XCTAssertEqual(stats.resident,3)
                XCTAssertEqual(stats.evicted,i)
                XCTAssertEqual(tiles.map { $0.column.key },[i,i+1,i-1])
                if i==2 { XCTAssertNil(probe.buffer) }
                peak = max(peak,stats.bytes)
                let t = tiles[0]
                XCTAssertGreaterThan(t.buildings,0)
                buildings += t.buildings
                times.append(t.generationTime)
                for site in t.column.towns { families.insert(t.directory.stops[site].family) }
                checkBoundary(t,tiles[1])
                if i==0 { checkBoundary(tiles[2],t) }
            }
        }
        XCTAssertGreaterThanOrEqual(families.count,9)
        print("Cruise 1048.576 km,",buildings,"buildings,",families.count,"families, peak",
              peak,"buffer bytes, base",scene.buffer.length,"mean",times.reduce(0,+)/Double(times.count),
              "max",times.max()!,"seconds on",device.name)
        // Supersede a pending long jump, then fly back to a discarded square.
        try stream.prefetch(east:-99*width,velocity:-250)
        try stream.prepare(east:0)
        XCTAssertEqual(copy(stream.snapshot()[0]),origin)
        XCTAssertThrowsError(try stream.prefetch(east:.nan))
    }
}

extension CruiseTests {
    func testLiveHandoff() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        let scene = try EstuaryScene(device:device)
        let stream = EstuaryCruise(scene:scene,generation:.reference)
        let renderer = try EstuaryRenderer(scene:scene)
        let queue = try XCTUnwrap(device.makeCommandQueue())
        let pass = MTLRenderPassDescriptor()
        func texture(_ format: MTLPixelFormat) throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:256,height:144,mipmapped:false)
            descriptor.usage = .renderTarget
            return try XCTUnwrap(device.makeTexture(descriptor:descriptor))
        }
        pass.colorAttachments[0].texture = try texture(.bgra8Unorm)
        pass.depthAttachment.texture = try texture(.depth32Float)
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        try stream.prepare(east:0)
        // Cross forward and immediately return. Neither frame can depend on
        // the worker completing the next region while commands are encoded.
        var commands = [MTLCommandBuffer]()
        for x in [16383.0,16385,16382,16386] {
            let cmd = try XCTUnwrap(queue.makeCommandBuffer())
            let ready = try renderer.encodeCruise(stream,command:cmd,target:pass,east:x,seconds:0)
            XCTAssertTrue(ready)
            cmd.commit()
            commands.append(cmd)
        }
        for command in commands {
            command.waitUntilCompleted()
            XCTAssertEqual(command.status,.completed)
        }
        try stream.prepare(east:16386)
        XCTAssertEqual(stream.statistics.resident,3)
    }
}
