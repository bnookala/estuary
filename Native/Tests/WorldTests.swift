import simd
import XCTest
import Metal
@testable import EstuaryKit

final class WorldTests: XCTestCase {
    private func make(_ seed: UInt32 = 1847) throws -> EstuaryScene {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires a Metal device") }
        return try EstuaryScene(device:device, seed:seed)
    }

    func testWorldRoute() throws {
        let scene = try make()
        XCTAssertEqual(scene.duration,364)
        XCTAssertEqual(scene.destinations.count,13)
        let towns = scene.directory.stops.dropFirst()
        XCTAssertEqual(Set(towns.map(\.geo)).count,12)
        XCTAssertEqual(Set(towns.map(\.family)).count,12)
        XCTAssertGreaterThan(scene.regionalBuildingCount,13000)
        XCTAssertGreaterThan(scene.regionalStreetCount,3400)
        XCTAssertNil(scene.overlook(at:-1))
        for stop in scene.directory.stops {
            let camera = scene.camera(seconds:Float(stop.i*28))
            XCTAssertEqual(camera.eye.x,Float(stop.x),accuracy:0.1)
            XCTAssertEqual(camera.eye.z,Float(stop.z),accuracy:0.1)
        }
        var last = scene.camera(seconds:0).eye
        for i in 1...3640 {
            let camera = scene.camera(seconds:Float(i)*0.1)
            let p = camera.eye
            XCTAssertLessThan(simd_distance(p,last),91)
            XCTAssertGreaterThan(p.y-scene.ground(x:p.x,z:p.z),275)
            last = p
        }
        XCTAssertEqual(last,scene.camera(seconds:0).eye)
        _ = try EstuaryRenderer(scene:scene)
    }

    func testSeedReplayAndFerryChannel() throws {
        func sample(_ seed: UInt32) throws -> [Float] {
            let scene = try make(seed)
            for x in -94...94 {
                for z in [-6,0,6] {
                    XCTAssertLessThan(scene.ground(x:1470+Float(x),z:15800+Float(z)),-4.68)
                }
            }
            return [scene.ground(x:-2300,z:-15890),scene.ground(x:15000,z:3600),
                    Float(scene.regionalBuildingCount),Float(scene.regionalStreetCount)]
        }
        let one = try sample(31)
        XCTAssertEqual(one,try sample(31))
        XCTAssertNotEqual(one,try sample(.max))
    }

    func testVesselsAndDeckTraffic() throws {
        let scene = try make()
        let dir = scene.directory
        let tug = try XCTUnwrap(dir.tracks.first(where:{$0.mesh=="tug"}))
        let position = scene.sample(offset:tug.offset,count:tug.count,time:dir.crossingTime,period:tug.period,stride:4)
        XCTAssertEqual(position[1],-3.18,accuracy:0.01)
        XCTAssertEqual(position[2],dir.channel[2]-68,accuracy:0.1)
        XCTAssertLessThan(abs(position[0]-(dir.channel[0]-63)),40)
        let coaches = dir.tracks.filter{$0.mesh=="coach"}
        XCTAssertEqual(coaches.count,12)
        for bus in coaches {
            let middle = scene.sample(offset:bus.offset,count:bus.count,time:bus.period/2,period:bus.period,stride:4)
            XCTAssertGreaterThan(middle[1],20)
        }
    }
}
