import Metal
import XCTest
@testable import EstuaryKit

final class CityDetailTests: XCTestCase {
    func testDistanceBands() throws {
        for (near,far): (Float,Float) in [(-1,1),(0,0),(0, .infinity),(.nan,1),(2,1),(1,1)] {
            XCTAssertThrowsError(try EstuaryCityDetail.adaptive(fullThrough:near,fadeBy:far)) {
                XCTAssertEqual($0 as? EstuaryCityDetail.ConfigurationError,.invalidDistanceRange)
            }
        }
        let policy = try EstuaryCityDetail.adaptive(fullThrough:300,fadeBy:2300)
        XCTAssertEqual(policy.band(level:3),SIMD2(300,800))
        XCTAssertEqual(policy.band(level:2),SIMD2(800,1300))
        XCTAssertEqual(policy.band(level:1),SIMD2(1300,1800))
        XCTAssertEqual(policy.band(level:0),SIMD2(1800,2300))
        let tight = try EstuaryCityDetail.adaptive(fullThrough:1,fadeBy:Float(1).nextUp)
        for i in 0...3 {
            let band = tight.band(level:i)
            XCTAssertLessThan(band.x,band.y)
        }
    }

    func testFineMapAdmissionUsesCameraHeightAndDistance() throws {
        let detail = try EstuaryCityDetail.adaptive(fullThrough:500,fadeBy:2500)
        XCTAssertEqual(detail.lotRadius(altitude:6096,automaticLots:false),0)
        let radius = detail.lotRadius(altitude:5000,automaticLots:false)
        XCTAssertEqual(radius,2000,accuracy:0.01)
        let plan = try FlightPlan(eye:Point(5000,0),velocity:.zero,range:85000,lotRadius:radius)
        let jobs = plan.requests()
        XCTAssertTrue(jobs.cities.count>1)
        XCTAssertEqual(jobs.cities.filter(plan.needsLots).map(\.key),[.zero])
        XCTAssertFalse(jobs.terrain.contains(where:plan.needsLots))
        let edge = try FlightPlan(eye:Point(14400,0),velocity:.zero,range:85000,lotRadius:radius)
        XCTAssertEqual(edge.requests().cities.filter(edge.needsLots).count,2)
    }

    /// Two level-three fixtures in the same 1,024 m bin, at slant ranges
    /// of 300 and 500 m. Even the shadow pass must agree on which one remains.
    func testPerObjectFadeWithinOneDraw() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        let scene = try EstuaryScene(device:device,cruiseSeed:93_180_043)
        let renderer = try EstuaryRenderer(scene:scene,cityDetail:.full)
        renderer.collectDrawStatistics = true
        let queue = try XCTUnwrap(device.makeCommandQueue())
        let pass = MTLRenderPassDescriptor()
        func texture(_ format: MTLPixelFormat) throws -> MTLTexture {
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:640,height:320,mipmapped:false)
            desc.usage = .renderTarget
            desc.storageMode = format == .depth32Float ? .private : .shared
            return try XCTUnwrap(device.makeTexture(descriptor:desc))
        }
        let color = try texture(.bgra8Unorm)
        pass.colorAttachments[0].texture = color
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = try texture(.depth32Float)
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        let camera = WorldCamera(eye:SIMD3(300,300,400),azimuth:0,tilt:.pi/2,fov:100)
        func draw(_ kit: CivicBatch) throws -> [UInt32] {
            let exhibit = try renderer.exhibit(kit,radius:1200)
            let cmd = try XCTUnwrap(queue.makeCommandBuffer())
            try renderer.encode(exhibit,command:cmd,target:pass,camera:camera)
            cmd.commit()
            cmd.waitUntilCompleted()
            XCTAssertNil(cmd.error)
            var pixels = [UInt32](repeating:0,count:640*320)
            pixels.withUnsafeMutableBytes {
                color.getBytes($0.baseAddress!,bytesPerRow:640*4,from:MTLRegionMake2D(0,0,640,320),mipmapLevel:0)
            }
            return pixels
        }
        var kit = CivicBatch()
        kit.add("block",Point(300,400),0,0,70,45,60,0xffcc88,1,3)
        let near = try draw(kit)
        kit.add("block",Point(700,400),0,0,70,45,60,0xffcc88,1,3)
        let both = try draw(kit)
        XCTAssertTrue(both != near)
        renderer.cityDetail = try .adaptive(fullThrough:350,fadeBy:750)
        XCTAssertTrue(try draw(kit) == near)
        XCTAssertEqual(renderer.lastDrawStatistics.detail.groups,1)
        XCTAssertEqual(renderer.lastDrawStatistics.detail.instances,2)
        renderer.cityDetail = try .adaptive(fullThrough:450,fadeBy:850)
        let partial = try draw(kit)
        XCTAssertTrue(partial != near && partial != both)
        renderer.cityDetail = try .adaptive(fullThrough:510,fadeBy:910)
        XCTAssertTrue(try draw(kit) == both)
    }
}
