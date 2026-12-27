import Metal
import simd
import XCTest
@testable import EstuaryKit

final class RegionalRailTests:XCTestCase {
    private func inspect(_ d:Directory,_ buffer:MTLBuffer) throws {
        let rail = try XCTUnwrap(d.regionalRail)
        XCTAssertEqual(rail.links.count+1,rail.stops.count)
        var peak = 0.0, count = 0
        for draw in d.draws where draw.mesh=="surface" {
            let f = buffer.contents().advanced(by:draw.offset).assumingMemoryBound(to:Float.self)
            for k in stride(from:0,to:draw.count*16,by:16) where f[k+7]==7 {
                peak = max(peak,Double(abs(f[k+14])/f[k+6]))
                count += 1
            }
        }
        XCTAssertGreaterThan(count,500)
        XCTAssertLessThanOrEqual(peak,Alignment.railway.grade)
        var km = 0.0
        for (i,link) in rail.links.enumerated() {
            let samples = link.route.samples
            let a = rail.stops[i], b = rail.stops[i+1]
            XCTAssertEqual(samples.first?.point,a.at(a.half))
            XCTAssertEqual(samples.last?.point,b.at(-b.half))
            XCTAssertEqual(try XCTUnwrap(samples.first?.level),a.level,accuracy:1e-6)
            XCTAssertEqual(try XCTUnwrap(samples.last?.level),b.level,accuracy:1e-6)
            for (u,v) in zip(samples,samples.dropFirst()) {
                let grade = abs(v.level-u.level)/simd_distance(v.point,u.point)
                XCTAssertLessThanOrEqual(grade,0.03)
                if v.water { XCTAssertGreaterThanOrEqual(min(u.level,v.level),Alignment.deck-1e-6) }
            }
            km += (link.route.length+a.half+b.half)/1000
        }
        print("Regional",rail.stops.map(\.name),km,"km",count,"surfaces",peak,"peak",
              rail.approaches.count,"entrances",rail.shops.count,"frontages")
    }

    func testHarborFreightAndIntercity() throws {
        let scene = try EstuaryScene(device:XCTUnwrap(MTLCreateSystemDefaultDevice()))
        let d = scene.directory
        try inspect(d,scene.buffer)
        let rail = try XCTUnwrap(d.regionalRail)
        XCTAssertGreaterThanOrEqual(rail.stops.filter(\.passenger).count,2)
        XCTAssertGreaterThanOrEqual(rail.stops.filter(\.freight).count,2)
        XCTAssertTrue(rail.stops.contains { $0.name=="Belrive" && $0.freight })
        let merge = try XCTUnwrap(rail.dock.last)
        XCTAssertTrue(rail.inherited.contains { simd_distance($0,merge.p+Point(RegionalRail.gaugeOffset,0))<0.001 })
        XCTAssertEqual(d.tracks.filter { $0.mesh=="express" }.count,7)
        XCTAssertEqual(d.tracks.filter { $0.mesh=="flatcar" }.count,9)
        let t = try XCTUnwrap(d.tracks.first { $0.mesh=="diesel" })
        let f = scene.buffer.contents().advanced(by:t.offset).assumingMemoryBound(to:SIMD4<Float>.self)
        let path = (0..<t.count).map { Point(Double(f[$0].x),Double(f[$0].z)) }
        XCTAssertTrue(path.contains { simd_distance($0,Point(288,630))<46 })
        for s in rail.stops where s.freight {
            XCTAssertTrue(path.contains { simd_distance($0,s.at(0,25.32))<90 })
        }
        for i in path.indices {
            XCTAssertLessThanOrEqual(simd_distance(path[i],path[(i+1)%t.count]),19.01)
        }
        XCTAssertGreaterThan(rail.shops.count,0)
        XCTAssertFalse(rail.approaches.isEmpty)
        for lane in rail.approaches {
            for (a,b) in zip(lane.route.samples,lane.route.samples.dropFirst()) {
                XCTAssertLessThanOrEqual(abs(b.level-a.level)/simd_distance(a.point,b.point),0.07)
            }
        }
    }

    func testCruiseWorkingHarbor() throws {
        let scene = try EstuaryScene(device:XCTUnwrap(MTLCreateSystemDefaultDevice()))
        let tile = try CruiseTile(-5,scene:scene)
        try inspect(tile.directory,tile.buffer)
        let line = try XCTUnwrap(tile.directory.regionalRail)
        let port = try XCTUnwrap(line.stops.first { $0.wharf != nil })
        let reach = try XCTUnwrap(port.wharf)
        XCTAssertTrue(port.freight)
        XCTAssertFalse(port.passenger)
        XCTAssertTrue(line.links.contains { $0.to.p==port.p })
        XCTAssertTrue(line.links.contains { $0.from.p==port.p })
        XCTAssertTrue(tile.directory.draws.contains { $0.mesh=="coaster" })
        let map = Landscape(directory:tile.directory,cruise:tile.column)
        for z in [-75.0,0,75] { XCTAssertLessThan(map.ground(port.at(z,reach)),Alignment.sea-3) }
        for link in line.links {
            XCTAssertFalse(link.route.samples.contains { map.airport?.contains($0.point)==true })
        }
    }

    func testJoinedServiceAndWalkingDistance() throws {
        let scene = try EstuaryScene(device:XCTUnwrap(MTLCreateSystemDefaultDevice()))
        let left = try CruiseTile(0,scene:scene), right = try CruiseTile(1,scene:scene)
        let west = try XCTUnwrap(left.directory.regionalRail), east = try XCTUnwrap(right.directory.regionalRail)
        try inspect(left.directory,left.buffer)
        try inspect(right.directory,right.buffer)
        let a = try XCTUnwrap(west.stops.last), b = try XCTUnwrap(east.stops.first)
        XCTAssertEqual(a.p+left.column.origin,b.p+right.column.origin)
        XCTAssertEqual(a.level,b.level)
        XCTAssertEqual(a.axis,b.axis)
        let station = try XCTUnwrap(west.stops.first { $0.name=="Union" })
        XCTAssertEqual(west.access.strength(station.p),1)
        XCTAssertGreaterThan(west.access.strength(station.p+Point(320,0)),west.access.strength(station.p+Point(650,0)))
        let yard = try XCTUnwrap(west.stops.first { $0.role == .yard })
        XCTAssertEqual(west.access.strength(yard.p),0)
        for mesh in ["express","flatcar"] {
            let l = left.directory.tracks.filter { $0.mesh==mesh }, r = right.directory.tracks.filter { $0.mesh==mesh }
            let first = try XCTUnwrap(l.dropFirst(l.count/2).first)
            let second = try XCTUnwrap(r.dropFirst(r.count/2).first)
            XCTAssertEqual(first.period,second.period)
            let x = left.buffer.contents().advanced(by:first.offset).assumingMemoryBound(to:SIMD4<Float>.self)
            let y = right.buffer.contents().advanced(by:second.offset).assumingMemoryBound(to:SIMD4<Float>.self)
            let before = x[first.count-1], after = y[0]
            XCTAssertEqual(before.z,after.z,accuracy:0.01)
            XCTAssertEqual(before.w,after.w,accuracy:0.01)
            XCTAssertLessThan(abs(after.y-before.y),0.75)
            let distance = Double(after.x-before.x)+CruiseColumn.width
            XCTAssertTrue((14...23).contains(distance))
        }
    }
}
