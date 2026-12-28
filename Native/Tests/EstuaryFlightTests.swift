import Metal
import XCTest
@testable import EstuaryKit

final class EstuaryFlightTests: XCTestCase {
    func testAdmissionGuardAtSeamsCornersAndTurns() throws {
        let velocity = Point(251,-29)
        let start = try FlightPlan(eye:.zero,velocity:velocity,range:150000)
        XCTAssertEqual(Set(start.requests().cities.map(\.key)), [.zero,RegionIndex(1,0)])
        let corner = try FlightPlan(eye:Point(repeating:16384),velocity:velocity,range:150000)
        XCTAssertEqual(corner.requests().cities.count,4)
        for i in -16...16 {
            for j in -16...16 {
                let eye = Point(Double(i),Double(j))*1024+Point(511,-511)
                let plan = try FlightPlan(eye:eye,velocity:i<0 ? velocity : -velocity,range:150000)
                let (jobs,cities) = plan.requests()
                let admitted = Set(cities.map(\.key))
                XCTAssertLessThanOrEqual(cities.count,4)
                XCTAssertEqual(cities.count,admitted.count)
                XCTAssertLessThanOrEqual(jobs.filter { $0.pitch == 512 }.count,105)
                XCTAssertLessThanOrEqual(jobs.filter { $0.pitch != 512 }.count,41)
                for job in jobs where job.pitch == 512 && EstuaryCruise.distance(job.key,eye) < 15400 {
                    XCTAssertTrue(admitted.contains(job.key))
                }
            }
        }
    }

    func testInvalidInputs() {
        for point in [Point(.nan,0),Point(0,.infinity),Point(0,1.1e12)] {
            XCTAssertThrowsError(try FlightPlan(eye:point,velocity:.zero,range:92000))
            XCTAssertThrowsError(try FlightPlan(eye:.zero,velocity:point,range:92000))
        }
        XCTAssertThrowsError(try FlightPlan(eye:.zero,velocity:.zero,range:150001))
    }

    func testNewRequestSupersedesColdQueueAndReplayIsStable() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        let scene = try EstuaryScene(device:device,cruiseSeed:93_180_043)
        let queue = try XCTUnwrap(device.makeCommandQueue())
        let flight = try EstuaryFlight(scene:scene,output:.surface,maximumRange:20000)
        let camera = WorldCamera(eye:SIMD3(0,10668,0),azimuth:2.8,tilt:1.1,fov:58)
        func texture(_ format: MTLPixelFormat) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:320,height:180,mipmapped:false)
            d.usage = .renderTarget
            d.storageMode = format == .depth32Float ? .private : .shared
            return try XCTUnwrap(device.makeTexture(descriptor:d))
        }
        let pass = MTLRenderPassDescriptor()
        let color = try texture(.bgra8Unorm)
        pass.colorAttachments[0].texture = color
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = try texture(.depth32Float)
        pass.depthAttachment.clearDepth = 1
        func frame(_ renderer: EstuaryFlight, at camera: WorldCamera, extraMiB: Int = 0) throws -> [UInt32] {
            try renderer.prepare(east:0,south:0,camera:camera)
            let command = try XCTUnwrap(queue.makeCommandBuffer())
            let result = try XCTUnwrap(renderer.encode(command:command,target:pass,east:0,south:0,camera:camera))
            XCTAssertEqual(pass.depthAttachment.clearDepth,1)
            XCTAssertEqual(result.depthScale,5)
            XCTAssertEqual(result.fadeEnd,20000)
            XCTAssertGreaterThan(result.triangles,0)
            XCTAssertGreaterThan(result.towers,0)
            XCTAssertEqual(renderer.statistics.cities,1)
            XCTAssertLessThan(renderer.statistics.bytes,(24+extraMiB)*1024*1024)
            command.commit()
            command.waitUntilCompleted()
            XCTAssertNil(command.error)
            var data = [UInt32](repeating:0,count:320*180)
            data.withUnsafeMutableBytes {
                color.getBytes($0.baseAddress!,bytesPerRow:320*4,from:MTLRegionMake2D(0,0,320,180),mipmapLevel:0)
            }
            XCTAssertTrue(data.contains { $0 != 0 })
            return data
        }
        let first = try frame(flight,at:camera)
        // At this resolution individual roofs have already tapered to zero.
        let lots = try EstuaryFlight(scene:scene,output:.surface,maximumRange:20000,foregroundLots:true)
        XCTAssertTrue(try frame(lots,at:camera,extraMiB:5) == first)
        XCTAssertGreaterThan(lots.statistics.bytes,flight.statistics.bytes)
        let zoom = WorldCamera(eye:SIMD3(0,6096,0),azimuth:2.8,tilt:1.1,fov:14)
        XCTAssertTrue(try frame(lots,at:zoom,extraMiB:5) != frame(flight,at:zoom))
        let resident = flight.statistics
        flight.cityDetail = .full
        let full = try frame(flight,at:camera,extraMiB:5)
        XCTAssertTrue(full != first)
        XCTAssertEqual(flight.statistics.bases,resident.bases)
        XCTAssertEqual(flight.statistics.surveys,resident.surveys)
        XCTAssertEqual(flight.statistics.evicted,resident.evicted)
        XCTAssertGreaterThan(flight.statistics.bytes,resident.bytes)
        flight.cityDetail = try .adaptive(fullThrough:25000,fadeBy:28000)
        XCTAssertTrue(try frame(flight,at:camera,extraMiB:5) == full)
        flight.cityDetail = try .adaptive(fullThrough:100,fadeBy:2000)
        XCTAssertTrue(try frame(flight,at:camera) == first)
        XCTAssertEqual(flight.statistics.bytes,resident.bytes)
        flight.cityDetail = .full
        XCTAssertTrue(try frame(flight,at:camera,extraMiB:5) == full)
        flight.cityDetail = .automatic
        XCTAssertTrue(try frame(flight,at:camera) == first)
        XCTAssertEqual(flight.statistics.bytes,resident.bytes)
        XCTAssertEqual(flight.statistics.evicted,resident.evicted)
        lots.suspend()
        XCTAssertLessThan(lots.statistics.bytes,256*1024)
        for i in 1...6 {
            try flight.prefetch(east:Double(i)*131072,south:500000,camera:camera)
        }
        XCTAssertGreaterThan(flight.statistics.evicted,0)
        XCTAssertTrue(try frame(flight,at:camera) == first)
        flight.suspend()
        XCTAssertEqual(flight.statistics.bases,0)
        XCTAssertEqual(flight.statistics.cities,0)
        XCTAssertEqual(flight.statistics.surveys,0)
        XCTAssertLessThan(flight.statistics.bytes,256*1024)
    }
}
