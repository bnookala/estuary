import Metal
import XCTest
@testable import EstuaryKit

final class ExplorationTests: XCTestCase {
    private func flight(_ seed:UInt32) throws -> EstuaryCruise {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        let scene = try EstuaryScene(device:device,cruiseSeed:seed)
        XCTAssertTrue(scene.cruiseOnly)
        XCTAssertEqual(scene.seed,Int(seed))
        XCTAssertTrue(scene.destinations.isEmpty)
        XCTAssertNil(scene.overlook(at:0))
        XCTAssertTrue(scene.directory.draws.isEmpty && scene.directory.tracks.isEmpty)
        XCTAssertTrue(scene.roads.isEmpty && scene.addresses.isEmpty)
        XCTAssertNil(scene.directory.development)
        XCTAssertEqual(scene.directory.vertexCount,0)
        XCTAssertEqual(scene.duration,0)
        XCTAssertEqual(scene.buffer.length,scene.directory.bytes)
        for name in ["surface","block","residence","conifer","airliner"] {
            let mesh = try XCTUnwrap(scene.directory.meshes[name])
            XCTAssertGreaterThan(mesh.count,0)
            XCTAssertLessThanOrEqual(mesh.offset+mesh.count*28,scene.buffer.length)
        }
        let stream = EstuaryCruise(scene:scene)
        XCTAssertEqual(stream.generation,.procedural)
        XCTAssertEqual(stream.statistics.bytes,0)
        print("Procedural start",seed,device.name,scene.buffer.length,"shared bytes")
        return stream
    }

    private func render(_ stream:EstuaryCruise, _ p:Point, _ velocity:Point) throws {
        let renderer = try EstuaryRenderer(scene:stream.scene)
        let device = stream.scene.buffer.device
        let queue = try XCTUnwrap(device.makeCommandQueue())
        let command = try XCTUnwrap(queue.makeCommandBuffer())
        let pass = MTLRenderPassDescriptor()
        func target(_ format: MTLPixelFormat) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:320,height:180,mipmapped:false)
            d.usage = .renderTarget
            return try XCTUnwrap(device.makeTexture(descriptor:d))
        }
        pass.colorAttachments[0].texture = try target(.bgra8Unorm)
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = try target(.depth32Float)
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        let ready = try renderer.encodeCruise(stream,command:command,target:pass,
                                               east:p.x,south:p.y,seconds:43,velocity:velocity)
        XCTAssertTrue(ready)
        command.commit()
        command.waitUntilCompleted()
        XCTAssertNil(command.error)
        XCTAssertEqual(command.status,.completed)
    }

    func testOpenOceanNeedsNoInventedTownOrLandTriangles() throws {
        let stream = try flight(230_572_107)
        let p = Point(245,-265)*CruiseColumn.width
        XCTAssertNil(stream.elevation(east:p.x,south:p.y))
        try stream.prepare(east:p.x,south:p.y)
        let tile = try XCTUnwrap(stream.visible(at:p)?.first)
        XCTAssertTrue(tile.column.procedural && tile.validation.isValid)
        XCTAssertTrue(tile.column.towns.isEmpty)
        XCTAssertNil(tile.column.airport)
        XCTAssertEqual(tile.buildings,0)
        XCTAssertEqual(tile.directory.indexCount,0)
        XCTAssertTrue(tile.directory.patches.isEmpty)
        XCTAssertTrue(tile.directory.draws.contains { $0.global && $0.mesh=="surface" })
        XCTAssertLessThan(try XCTUnwrap(stream.elevation(east:p.x,south:p.y)),Float(Alignment.sea))
        try render(stream,p,.zero)
        print("Ocean",tile.column.index,stream.statistics)
    }

    func testReturnAfterCrossingAndReversingRegeneratesIdenticalBuffers() throws {
        let stream = try flight(1_968_414_193)
        let p = Point(175,-335)*CruiseColumn.width
        let v = Point(-200,150)
        func survey(_ velocity:Point) throws -> Data {
            try stream.prepare(east:p.x,south:p.y,velocity:velocity)
            let tile = try XCTUnwrap(stream.visible(at:p)?.first)
            XCTAssertTrue(tile.column.procedural && tile.validation.isValid)
            XCTAssertEqual(tile.column.origin,p)
            XCTAssertGreaterThan(tile.buildings,0)
            XCTAssertLessThanOrEqual(stream.statistics.resident,9)
            print("Replay",tile.column.index,tile.buildings,"buildings",tile.buffer.length,"tile bytes",stream.statistics)
            return Data(bytes:tile.buffer.contents(),count:tile.buffer.length)
        }
        let first = try survey(v)
        let corner = p+Point(-0.5,0.5)*CruiseColumn.width
        try stream.prepare(east:corner.x,south:corner.y,velocity:v)
        XCTAssertEqual(stream.visible(at:corner)?.count,4)
        try render(stream,corner,v)
        let far = p+Point(-2.5,2.5)*CruiseColumn.width
        try stream.prepare(east:far.x,south:far.y,velocity:-v)
        XCTAssertNil(stream.visible(at:p))
        XCTAssertNil(stream.elevation(east:p.x,south:p.y))
        XCTAssertGreaterThanOrEqual(stream.statistics.evicted,4)
        XCTAssertLessThanOrEqual(stream.statistics.resident,9)
        XCTAssertEqual(try survey(-v),first)
    }
}
