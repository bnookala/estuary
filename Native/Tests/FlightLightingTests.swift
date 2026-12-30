import Metal
import simd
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

    func testRunwayUniformsCoverAllHeadingsAndIslandLayouts() {
        XCTAssertEqual(MemoryLayout<FlightCity.Airfield>.stride,8*MemoryLayout<SIMD4<Float>>.stride)
        XCTAssertEqual(FlightCity.Airfield().turf.bounds,.zero)
        func check(_ field: AirportPlan) {
            let lights = FlightCity.Airfield(field)
            XCTAssertEqual(lights.turf.frame,AirportTurf(field).frame)
            XCTAssertEqual(lights.turf.bounds,AirportTurf(field).bounds)
            let strips = field.runways
            for i in 0..<4 {
                guard i<strips.count else {
                    XCTAssertEqual(lights.halfWidth[i],0)
                    continue
                }
                let r = strips[i]
                let center = Point(Double(lights.x[i]),Double(lights.z[i]))
                let direction = Point(Double(lights.axisX[i]),Double(lights.axisZ[i]))
                let delta = direction*Double(lights.halfLength[i])
                XCTAssertEqual(Double(lights.halfWidth[i]),r.width/2,accuracy:0.001)
                XCTAssertLessThan(simd_distance(center-delta,field.world(r.point(r.start))),0.002)
                XCTAssertLessThan(simd_distance(center+delta,field.world(r.point(r.end))),0.002)
            }
        }
        for family in AirportPlan.Family.allCases {
            check(AirportPlan(center:Point(9120,-5450),elevation:18,yaw:0.73,seed:116,family:family))
        }
        for bias in [-1.0,0,0.3,1] {
            let project = AirportReclamation(bridgeLength:1950,coastBias:bias)
            check(AirportPlan(center:Point(1040,2340),elevation:8,yaw:-0.92,seed:117,
                              family:.fanCore,crossing:project.layout,reclamation:project))
        }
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
        let camera = WorldCamera(eye:SIMD3(0,Float(airport.elevation)+900,0),
                                 azimuth:Float(airport.yaw+runway.angle),tilt:.pi/2,fov:42)
        try flight.prepare(east:p.x,south:p.y,camera:camera)
        var unlit = EstuaryLighting.night
        unlit.airfields = 0
        let off = try view.draw(flight,unlit,camera,at:p)
        let on = try view.draw(flight,.night,camera,at:p)
        XCTAssertEqual(on.geometry,off.geometry)
        XCTAssertTrue(on.pixels.map(\.w) == off.pixels.map(\.w))
        let changed = on.pixels.indices.filter { on.pixels[$0] != off.pixels[$0] }
        // Frame the middle of the outer primary. Its parallel taxiway
        // lies below the centre line, leaving the upper shoulder dark.
        XCTAssertTrue(changed.contains { abs($0/320-90)<5 })
        XCTAssertTrue(changed.contains { $0/320>112 })
        XCTAssertFalse(changed.contains { $0/320<45 })
    }
}
