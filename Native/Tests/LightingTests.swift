import Foundation
import Metal
import simd
import XCTest
@testable import EstuaryKit

final class LightingTests: XCTestCase {
    func testPresetAndHostInputs() {
        let day = EstuaryLighting.daylight
        let night = EstuaryLighting.night
        XCTAssertEqual(day.blended(with:night,fraction:-1),day)
        XCTAssertEqual(day.blended(with:night,fraction:1),night)
        let half = day.blended(with:night,fraction:0.5)
        XCTAssertEqual(half.windows,0.5)
        XCTAssertEqual(half.signals,1)
        XCTAssertEqual(half.brakeLights,1)
        XCTAssertEqual(MemoryLayout<EstuaryLighting.Uniforms>.stride,112)
        var host = day
        host.direction = SIMD3(0,10,0)
        XCTAssertEqual(host.uniforms.direction,SIMD4(0,1,0,0))
        host.direction = SIMD3(0,-1,0)
        XCTAssertEqual(host.uniforms.direct,.zero)
        host.direction = .zero
        host.streetlights = .infinity
        host.windows = -1
        host.vehicles = .nan
        host.brakeLights = 0
        XCTAssertEqual(host.uniforms.emit,SIMD4(0,0,0,1))
        XCTAssertEqual(host.uniforms.accent.w,0)
        XCTAssertEqual(host.uniforms.direction,day.uniforms.direction)
    }

    func testChangingChannelsDoesNotRebuildFacadesOrLightBlankWalls() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        let scene = try EstuaryScene(device:device,cruiseSeed:93_180_043)
        let renderer = try EstuaryRenderer(scene:scene)
        renderer.collectDrawStatistics = true
        let style = FacadeStyle.make(use:.shop,neighborhood:.downtown,seed:1847)
        var kit = CivicBatch()
        for x in [-8.0,8.0] {
            kit.add("block",Point(x,0),0,0,14,13,5,0xc3a586,1,
                    trim:style.encoded(positiveZ:true,solid:x>0))
        }
        let exhibit = try renderer.exhibit(kit,radius:36)
        let queue = try XCTUnwrap(device.makeCommandQueue())
        let pass = MTLRenderPassDescriptor()
        let w = 512, h = 256
        func target(_ format:MTLPixelFormat) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:w,height:h,mipmapped:false)
            d.usage = .renderTarget
            d.storageMode = format == .depth32Float ? .private:.shared
            return try XCTUnwrap(device.makeTexture(descriptor:d))
        }
        let color = try target(.bgra8Unorm)
        pass.colorAttachments[0].texture = color
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = try target(.depth32Float)
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        func draw(_ light:EstuaryLighting) throws -> [UInt32] {
            renderer.lighting = light
            let cmd = try XCTUnwrap(queue.makeCommandBuffer())
            let camera = WorldCamera(eye:SIMD3(0,6.5,22),azimuth:0,tilt:0,fov:46)
            try renderer.encode(exhibit,command:cmd,target:pass,camera:camera)
            cmd.commit()
            cmd.waitUntilCompleted()
            XCTAssertNil(cmd.error)
            XCTAssertEqual(renderer.lastDrawStatistics.colour.instances,2)
            var pixels = [UInt32](repeating:0,count:w*h)
            pixels.withUnsafeMutableBytes {
                color.getBytes($0.baseAddress!,bytesPerRow:w*4,from:MTLRegionMake2D(0,0,w,h),mipmapLevel:0)
            }
            return pixels
        }
        var dark = EstuaryLighting.night
        dark.windows = 0
        dark.buildings = 0
        dark.direct = .zero
        let off = try draw(dark)
        XCTAssertEqual(renderer.lastDrawStatistics.shadowBytes,0)
        var windows = dark
        windows.windows = 1
        let on = try draw(windows)
        XCTAssertGreaterThan(on.indices.filter { off[$0] != on[$0] }.count,1000)
        XCTAssertFalse(on.indices.contains { $0%w>w/2 && off[$0] != on[$0] })
        var entrance = dark
        entrance.buildings = 1
        let door = try draw(entrance)
        XCTAssertTrue(door != on && door != off)
        XCTAssertTrue(try draw(.daylight) != on)
        XCTAssertGreaterThan(renderer.lastDrawStatistics.shadowBytes,0)
        XCTAssertTrue(try draw(windows) == on)
    }
}
