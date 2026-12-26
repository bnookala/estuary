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
        XCTAssertGreaterThan(scene.regionalBuildingCount,10000)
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
        let coaches = dir.tracks.filter{$0.mesh=="coach" && $0.period==150}
        XCTAssertEqual(coaches.count,12)
        for bus in coaches {
            let middle = scene.sample(offset:bus.offset,count:bus.count,time:bus.period/2,period:bus.period,stride:4)
            XCTAssertGreaterThan(middle[1],20)
        }
    }
}

extension WorldTests {
    func testStreetHierarchyAndFrontage() throws {
        let scene = try make()
        var nodes = [Point:[RoadTier]]()
        for e in scene.roads {
            XCTAssertGreaterThan(simd_distance(e.a,e.b),0.1)
            nodes[e.a,default:[]].append(e.form.tier)
            nodes[e.b,default:[]].append(e.form.tier)
        }
        XCTAssertEqual(Set(scene.roads.map(\.form.tier)),Set(RoadTier.allCases))
        let skips = nodes.filter { _,ways in
            let tiers = ways.map(\.rawValue)
            return tiers.max()!-tiers.min()! > 1
        }
        XCTAssertTrue(skips.isEmpty, "\(skips.count) junctions skip tiers, including \(skips.prefix(2))")
        let port = Set(scene.directory.gates.map { Point($0[0],$0[1]) })
        XCTAssertTrue(nodes.allSatisfy { p,ways in ways.count>1 || port.contains(p) })
        XCTAssertTrue(scene.addresses.allSatisfy { $0.access.frontage })
        for use in [LandUse.industry,.office,.civic,.mixed] {
            let premises = scene.addresses.filter { $0.use==use }
            XCTAssertFalse(premises.isEmpty)
            XCTAssertTrue(premises.allSatisfy { $0.access == .collector }, "\(use) access")
        }
        XCTAssertTrue(scene.addresses.contains { $0.use == .farm && $0.site==1 })
        let homes = scene.addresses.filter { [.detached,.row,.apartment].contains($0.use) }
        for yard in scene.addresses where yard.use == .industry {
            XCTAssertFalse(homes.contains { simd_distance($0.point,yard.point)<70 })
        }
        XCTAssertTrue(scene.directory.tracks.contains { $0.mesh=="coach" && $0.period != 150 })
    }

    func testWindingNeighbourhoods() throws {
        let scene = try make()
        for i in [5,6,11] {
            let s = scene.directory.stops[i]
            var incident = [Point:Int]()
            var angles = Set<Int>()
            for e in scene.roads where e.form.tier == .local && simd_distance(e.a,s.center)<2000 {
                let delta = e.b-e.a
                angles.insert(Int((atan2(delta.y,delta.x)*18 / .pi).rounded()))
                incident[e.a,default:0] += 1
                incident[e.b,default:0] += 1
            }
            XCTAssertGreaterThan(angles.count,18,s.name)
            XCTAssertGreaterThan(incident.values.filter{$0==3}.count,2,s.name)
            XCTAssertGreaterThan(incident.values.filter{$0==3}.count,incident.values.filter{$0>=4}.count)
        }
    }

    func testPopulationChangesTheSameSite() throws {
        let baseline = try make()
        let profile = SettlementProfile(population:250000,density:.dense)
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let changed = try EstuaryScene(device:device,seed:1847,profiles:["Wheatland":profile])
        XCTAssertEqual(baseline.profiles["Wheatland"]?.scale,.town)
        XCTAssertEqual(changed.profiles["Wheatland"]?.scale,.metropolis)
        let town = baseline.addresses.filter { $0.site==1 }
        let city = changed.addresses.filter { $0.site==1 }
        XCTAssertTrue(town.allSatisfy { $0.floors<=4 })
        XCTAssertGreaterThan(city.count,2*town.count)
        XCTAssertTrue(city.contains { $0.floors>=20 })
        let center = baseline.directory.stops[1].center
        let core = town.filter { simd_distance(center,$0.point)<300 }
        let edge = town.filter { simd_distance(center,$0.point)>480 }
        XCTAssertGreaterThan(core.count,edge.count)
        XCTAssertGreaterThan(edge.count,8)
        XCTAssertTrue(edge.contains { $0.use == .detached })
        XCTAssertEqual(baseline.addresses.filter{$0.site==6}.map(\.point),changed.addresses.filter{$0.site==6}.map(\.point))
    }

    func testForestsAndWatercourses() throws {
        let scene = try make()
        XCTAssertGreaterThan(scene.forestTreeCount,300000)
        XCTAssertEqual(scene.creeks.count,12)
        for stream in scene.creeks {
            XCTAssertGreaterThan(stream.start,stream.mouth)
            var y = stream.start
            var buried = 0
            for x in stride(from:45.0,to:stream.length-45,by:18) {
                XCTAssertLessThanOrEqual(stream.level(x),y)
                y = stream.level(x)
                let p = stream.point(x)
                if Double(scene.ground(x:Float(p.x),z:Float(p.y)))>y { buried += 1 }
            }
            XCTAssertEqual(buried,0,"Creek at stop \(stream.site)")
        }
        for i in 0...420 {
            let p = scene.creekCamera(seconds:Float(i)/10).eye
            XCTAssertGreaterThan(p.y-scene.ground(x:p.x,z:p.z),25)
        }
    }
}

extension WorldTests {
    func testNoUnconnectedStreetCrossings() throws {
        try checkCrossings(make())
        try checkCrossings(make(31))
    }

    private func checkCrossings(_ scene: EstuaryScene) {
        let roads = scene.roads.sorted { min($0.a.x,$0.b.x)<min($1.a.x,$1.b.x) }
        func side(_ e: RoadEdge, _ p: Point) -> Double {
            let u = p-e.a, v = e.b-e.a
            return v.x*u.y-v.y*u.x
        }
        var crossings = [(RoadEdge,RoadEdge)]()
        for (i,e) in roads.enumerated() {
            for f in roads[(i+1)...] {
                if min(f.a.x,f.b.x)>max(e.a.x,e.b.x) { break }
                if side(e,f.a)*side(e,f.b) < -0.001 && side(f,e.a)*side(f,e.b) < -0.001 {
                    crossings.append((e,f))
                }
            }
        }
        XCTAssertTrue(crossings.isEmpty,"\(crossings.count) unsplit road crossings. \(crossings.prefix(3))")
    }
}

extension WorldTests {
    func testPortTerrainContinuesThroughSurveyBoundary() throws {
        let scene = try make()
        // An older mesh dropped ten metres inside a rectangular grass lid.
        // Follow the actual terrain on each side of all four former seams.
        for sign: Float in [-1,1] {
            for d in stride(from: Float(-250),through:100,by:10) {
                for offset: Float in [-1850,-910,910,1850] {
                    let x = scene.ground(x:sign*(3300+d),z:offset)
                    let z = scene.ground(x:offset,z:sign*(2960+d))
                    XCTAssertGreaterThan(x,-0.3)
                    XCTAssertGreaterThan(z,-0.3)
                }
            }
        }
        let fringe = scene.addresses.filter { $0.site==0 }
        XCTAssertTrue(fringe.contains { $0.use == .farm })
        XCTAssertTrue(fringe.contains { $0.use == .detached })
        XCTAssertTrue(fringe.allSatisfy { $0.access == .local && simd_length($0.point)>1300 })
        // The new land cannot close the deep shipping cut down the centre.
        for z in stride(from:-2500.0,through:2450.0,by:48) {
            let phase = scene.directory.phase
            let x = 118*sin(z/505+phase*0.31)+64*sin(z/293+phase)
            XCTAssertLessThan(scene.ground(x:Float(x),z:Float(z)),-5)
        }
    }

    func testReedbankCentresAndDryLots() throws {
        let scene = try make()
        let site = try XCTUnwrap(scene.directory.stops.first { $0.family=="lane_grid" })
        let lots = scene.addresses.filter { $0.site==site.i }
        let types = Set(lots.map(\.use))
        XCTAssertTrue(types.isSuperset(of:[.mixed,.office,.row,.detached,.apartment,.civic]))
        let tall = lots.filter { $0.floors>=10 }
        XCTAssertTrue(tall.contains { $0.point.x<site.x-200 })
        XCTAssertTrue(tall.contains { $0.point.x>site.x+200 })
        XCTAssertLessThan(tall.filter { abs($0.point.x-site.x)<145 }.count,tall.count/2)
        XCTAssertGreaterThan(lots.filter { $0.floors<=3 }.count,lots.count/3)
        for lot in lots {
            let ground = scene.ground(x:Float(lot.point.x),z:Float(lot.point.y))
            XCTAssertEqual(ground,Float(site.y),accuracy:0.02)
        }
        var pools = 0
        for x in stride(from:-1100.0,through:1100,by:48) {
            for z in stride(from:-755.0,through:755,by:48) {
                if scene.ground(x:Float(site.x+x),z:Float(site.z+z)) < -3.18 { pools += 1 }
            }
        }
        XCTAssertGreaterThan(pools,10)
    }
}

extension WorldTests {
    func testGrowthAcrossDistricts() throws {
        let scene = try make()
        for town in scene.directory.stops.dropFirst() {
            let lots = scene.addresses.filter { $0.site==town.i }
            XCTAssertGreaterThanOrEqual(Set(lots.map(\.floors)).count,3,town.name)
            XCTAssertTrue(lots.contains { $0.use == .detached },town.name)
            XCTAssertTrue(lots.contains { $0.use == .mixed },town.name)
            XCTAssertTrue(lots.contains { $0.access == .local },town.name)
        }
        for id in [2,4,7,8,9,10,12] {
            let town = scene.directory.stops[id]
            let lots = scene.addresses.filter { $0.site==id }
            let busy = lots.filter { $0.floors>=6 }
            XCTAssertGreaterThan(busy.count,12,town.name)
            XCTAssertTrue(busy.contains { $0.point.x<town.x-170 },town.name)
            XCTAssertTrue(busy.contains { $0.point.x>town.x+170 },town.name)
            XCTAssertGreaterThan(lots.filter { $0.floors<=3 }.count,lots.count/4,town.name)
        }
    }
}
