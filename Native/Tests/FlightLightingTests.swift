import Metal
import XCTest
@testable import EstuaryKit

final class FlightLightingTests: XCTestCase {
    private typealias Pixel = SIMD4<UInt8>
    private struct View {
        let scene: EstuaryScene
        let queue: MTLCommandQueue
        let pass = MTLRenderPassDescriptor()
        let color: MTLTexture

        init() throws {
            guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
            scene = try EstuaryScene(device:device,cruiseSeed:93_180_043)
            queue = try XCTUnwrap(device.makeCommandQueue())
            func texture(_ format: MTLPixelFormat) throws -> MTLTexture {
                let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:320,height:180,mipmapped:false)
                d.usage = .renderTarget
                d.storageMode = format == .depth32Float ? .private : .shared
                return try XCTUnwrap(device.makeTexture(descriptor:d))
            }
            color = try texture(.rgba8Unorm)
            pass.colorAttachments[0].texture = color
            pass.colorAttachments[0].storeAction = .store
            pass.depthAttachment.texture = try texture(.depth32Float)
        }

        func flight(_ output: EstuaryFlight.Output) throws -> EstuaryFlight {
            try EstuaryFlight(scene:scene,format:.rgba8Unorm,output:output,maximumRange:20000)
        }

        func draw(_ flight: EstuaryFlight, _ lighting: EstuaryLighting, _ camera: WorldCamera,
                  at p: Point = .zero) throws -> (pixels:[Pixel], geometry:[Int]) {
            flight.lighting = lighting
            let command = try XCTUnwrap(queue.makeCommandBuffer())
            let frame = try XCTUnwrap(flight.encode(command:command,target:pass,east:p.x,south:p.y,camera:camera))
            command.commit()
            command.waitUntilCompleted()
            XCTAssertNil(command.error)
            var pixels = [Pixel](repeating:.zero,count:color.width*color.height)
            pixels.withUnsafeMutableBytes {
                color.getBytes($0.baseAddress!,bytesPerRow:color.width*4,
                               from:MTLRegionMake2D(0,0,color.width,color.height),mipmapLevel:0)
            }
            let stats = flight.statistics
            return (pixels,[frame.terrainDraws,frame.triangles,frame.towers,
                            stats.bases,stats.surveys,stats.cities,stats.evicted,stats.bytes])
        }
    }

    func testLiveGainsKeepGeometryAndUnscaledSurfaceAlpha() throws {
        let view = try View(), camera = WorldCamera(eye:SIMD3(0,10668,0),azimuth:2.8,tilt:1.1,fov:58)
        let lit = try view.flight(.litSurface)
        try lit.prepare(east:0,south:0,camera:camera)
        let day = try view.draw(lit,.daylight,camera)
        let night = try view.draw(lit,.night,camera)
        XCTAssertEqual(day.geometry,night.geometry)
        XCTAssertTrue(day.pixels != night.pixels)
        let mask = day.pixels.map(\.w)
        XCTAssertTrue(mask.contains { $0>0 })
        XCTAssertTrue(mask == night.pixels.map(\.w))

        var dark = EstuaryLighting.night
        dark.airfields = 0
        dark.buildings = 0
        dark.streetlights = 0
        dark.windows = 0
        let base = try view.draw(lit,dark,camera)
        let channels: [WritableKeyPath<EstuaryLighting,Float>] = [\.windows,\.streetlights,\.buildings]
        for channel in channels {
            var single = dark
            single[keyPath:channel] = 1
            let frame = try view.draw(lit,single,camera)
            XCTAssertEqual(frame.geometry,day.geometry)
            XCTAssertTrue(frame.pixels != base.pixels)
            XCTAssertTrue(frame.pixels.map(\.w) == mask)
        }
        XCTAssertTrue(try view.draw(lit,.daylight,camera).pixels == day.pixels)
        let legacy = try view.flight(.surface)
        try legacy.prepare(east:0,south:0,camera:camera)
        let separate = try view.draw(legacy,.night,camera)
        XCTAssertTrue(separate.pixels == base.pixels)
        XCTAssertTrue(separate.pixels.map(\.w) == mask)
    }

    func testRunwayLightingUsesAirportTransformAndOnlyChangesRGB() throws {
        let view = try View()
        let flight = try view.flight(.litSurface)
        var directory = view.scene.directory
        let origin = Point(CruiseColumn.width,0)
        let water = Hydrology(seed:UInt32(directory.seed),around:origin)
        let tile = CruiseColumn(1,directory:&directory,procedural:true,basins:water)
        let airport = try XCTUnwrap(tile.airport)
        let runway = try XCTUnwrap(airport.runways.first)
        let p = origin+airport.world(Point(runway.x,runway.z))
        let camera = WorldCamera(eye:SIMD3(0,Float(airport.elevation)+2800,0),azimuth:Float(airport.yaw),tilt:.pi/2,fov:58)
        try flight.prepare(east:p.x,south:p.y,camera:camera)
        var unlit = EstuaryLighting.night
        unlit.airfields = 0
        let off = try view.draw(flight,unlit,camera,at:p)
        let on = try view.draw(flight,.night,camera,at:p)
        XCTAssertEqual(on.geometry,off.geometry)
        XCTAssertTrue(on.pixels.map(\.w) == off.pixels.map(\.w))
        let changed = on.pixels.indices.filter { on.pixels[$0] != off.pixels[$0] }
        // The runway is horizontal in this view. Its centre, parallel
        // taxiway and second runway must be inside the runway envelope.
        XCTAssertTrue(changed.contains { abs($0/320-90)<5 })
        XCTAssertFalse(changed.contains { abs($0/320-90)>60 })
    }
}
