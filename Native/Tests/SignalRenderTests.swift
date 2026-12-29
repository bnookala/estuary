import Metal
import simd
import XCTest
@testable import EstuaryKit

final class SignalRenderTests: XCTestCase {
    func testSignalAndCrossingFollowTheMotionClock() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        let folder = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets")
        let approach = TrafficApproach(center:.zero,outward:Point(0,1),width:12.6,
            stopLine:11.7,control:.signal,crosswalk:true,offset:17,openSeconds:24)
        var kit = CivicBatch()
        approach.install(in:&kit,base:0)
        let scene = try EstuaryScene(device:device,cruiseAssets:folder.appendingPathComponent("Port.esk"),
                                     seed:1847,models:kit)
        let renderer = try EstuaryRenderer(scene:scene,shader:folder.appendingPathComponent("World.metal"))
        let queue = try XCTUnwrap(device.makeCommandQueue())
        let pass = MTLRenderPassDescriptor()
        let size = 256
        func texture(_ format:MTLPixelFormat) throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:size,
                                                                       height:size,mipmapped:false)
            descriptor.usage = .renderTarget
            descriptor.storageMode = format == .depth32Float ? .private:.shared
            return try XCTUnwrap(device.makeTexture(descriptor:descriptor))
        }
        let color = try texture(.bgra8Unorm)
        pass.colorAttachments[0].texture = color
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = try texture(.depth32Float)
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1

        // Frame two metres at the lens plane, one metre at the side panel.
        // Sample each symbol at its centre, away from silhouettes and visors.
        let p = SIMD3(Float(approach.pole.x),0,Float(approach.pole.y))
        let fov = Float(360 / Double.pi * atan(0.25))
        let front = WorldCamera(eye:p+SIMD3(0,3.29,4.321),azimuth:0,tilt:0,fov:fov)
        let side = WorldCamera(eye:p+SIMD3(2.291,2.10,0),azimuth:-.pi/2,tilt:0,fov:fov)
        func render(_ camera: WorldCamera, seconds:Double) throws {
            let command = try XCTUnwrap(queue.makeCommandBuffer())
            try renderer.encode(command:command,target:pass,camera:camera,seconds:Float(seconds))
            command.commit()
            command.waitUntilCompleted()
            XCTAssertNil(command.error)
            XCTAssertEqual(command.status,.completed)
        }
        func rgb(_ x:Int,_ y:Int) -> SIMD3<Int> {
            var bgra = SIMD4<UInt8>.zero
            color.getBytes(&bgra,bytesPerRow:4,from:MTLRegionMake2D(x,y,1,1),mipmapLevel:0)
            return SIMD3(Int(bgra.z),Int(bgra.y),Int(bgra.x))
        }
        for phase in [0.0,23.95,24,26.95,27,59.95,60] {
            let seconds = phase-Double(approach.offset)
            try render(front,seconds:seconds)
            let red = rgb(128,78), amber = rgb(128,128), green = rgb(128,178)
            XCTAssertEqual(green.y > 180,approach.mayEnter(at:seconds))
            XCTAssertEqual(amber.x > 180 && amber.y > 90,phase >= 24 && phase < 27)
            XCTAssertEqual(red.x > 180,phase >= 27 && phase < 60)
            XCTAssertLessThan(red.y,80)
            XCTAssertLessThan(green.x,80)
        }
        for phase in [29.95,30,43.95,44] {
            let seconds = phase-Double(approach.offset)
            try render(side,seconds:seconds)
            let walk = approach.pedestrianWalk(at:seconds)
            XCTAssertEqual(rgb(108,128).y > 180,walk)
            XCTAssertEqual(rgb(147,148).x > 180,!walk)
        }
        // Independent renderer control must work on the very same instances.
        renderer.lighting.signals = 0
        try render(front,seconds:0)
        XCTAssertLessThan(rgb(128,178).y,80)
    }
}
