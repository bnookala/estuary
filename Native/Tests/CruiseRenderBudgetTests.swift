import Metal
import XCTest
@testable import EstuaryKit

final class CruiseRenderBudgetTests: XCTestCase {
    func testShadowFade() {
        XCTAssertEqual(EstuaryRenderer.cruiseShadowStrength(altitude:3200),1)
        XCTAssertEqual(EstuaryRenderer.cruiseShadowStrength(altitude:4500),1)
        XCTAssertEqual(EstuaryRenderer.cruiseShadowStrength(altitude:5250),0.5)
        XCTAssertEqual(EstuaryRenderer.cruiseShadowStrength(altitude:6000),0)
        XCTAssertEqual(EstuaryRenderer.cruiseShadowStrength(altitude:10668),0)
    }

    func testHighStartDescentAndClimb() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        // Open ocean exercises the global sea batch even at high altitude.
        let scene = try EstuaryScene(device:device,cruiseSeed:230_572_107)
        let stream = EstuaryCruise(scene:scene)
        let point = Point(245,-265)*CruiseColumn.width
        try stream.prepare(east:point.x,south:point.y)
        let renderer = try EstuaryRenderer(scene:scene)
        renderer.collectDrawStatistics = true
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
        var commands = [MTLCommandBuffer]()
        for altitude: Float in [10668,3200,5250,6400] {
            let cmd = try XCTUnwrap(queue.makeCommandBuffer())
            let view = EstuaryCruise.camera(heading:0,altitude:altitude)
            XCTAssertTrue(try renderer.encodeCruise(stream,command:cmd,target:pass,east:point.x,south:point.y,
                                                     seconds:0,velocity:.zero,camera:view))
            let stats = renderer.lastDrawStatistics
            XCTAssertGreaterThan(stats.global.instances,0)
            if altitude >= 6000 {
                XCTAssertEqual(stats.shadowBytes,0)
                XCTAssertEqual(stats.shadows.groups,0)
            } else {
                XCTAssertGreaterThan(stats.shadowBytes,0)
            }
            cmd.commit()
            commands.append(cmd)
        }
        // Drop the stream while submitted frames still own their resources.
        let held = stream.statistics.resident
        XCTAssertGreaterThan(held,0)
        stream.suspend()
        XCTAssertEqual(stream.statistics.bytes,0)
        XCTAssertEqual(stream.statistics.evicted,held)
        for cmd in commands {
            cmd.waitUntilCompleted()
            XCTAssertNil(cmd.error)
            XCTAssertEqual(cmd.status,.completed)
        }
    }
}
