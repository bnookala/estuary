import XCTest
import simd
@testable import EstuaryKit

final class AirportMotionTests: XCTestCase {
    func testBrakeForBendAndCreepIntoGate() throws {
        let jet=try XCTUnwrap(AirportAircraft.types["a20n"])
        let path=try XCTUnwrap(AirportPath([.zero,Point(300,0),Point(300,360)],radius:jet.turnRadius))
        var frames=path.drive(.taxiIn,ground:0.5,plane:jet,start:8)
        frames.append(path.pose(path.length,.parked,0.5,jet))
        var bend=[Double](), dock=[Double](), straight=[Double]()
        for (a,b) in zip(frames,frames.dropFirst()) {
            let speed=2*simd_distance(a.point,b.point)
            if (0.3...1.2).contains(a.yaw) { bend.append(speed) }
            if a.point.y>352 { dock.append(speed) }
            if (110...180).contains(a.point.y) { straight.append(speed) }
        }
        XCTAssertLessThan(try XCTUnwrap(bend.max()),4.1)
        XCTAssertLessThan(try XCTUnwrap(dock.max()),1.5)
        XCTAssertGreaterThan(try XCTUnwrap(straight.min()),7.8)
        XCTAssertEqual(frames.last!.point,Point(300,360)+Point(0,jet.mainGear-jet.reference))
    }

    func testStartsStopsAndOdometerBetweenReservations() throws {
        let base=try XCTUnwrap(EstuaryAirport.example(seed:1847,family:"piers"))
        let bank=try XCTUnwrap(base.scheduled(aircraft:["a20n","b789"],reverse:false))
        for f in bank.flights {
            for name in ["pushback","taxiOut","advance","lineUp"] {
                let start=try XCTUnwrap(f.time(name))
                let begin=try XCTUnwrap(f.sample(at:start))
                XCTAssertEqual(begin.speed,0,accuracy:1e-5)
                XCTAssertLessThan(f.sample(at:start+1)!.speed,0.22)
                XCTAssertGreaterThan(f.sample(at:start+4)!.speed,0.5)
                let sign=name=="pushback" ? -1.0:1.0
                for i in 1..<300 {
                    let t=start+Double(i)/30
                    let a=f.sample(at:t-0.0001)!,b=f.sample(at:t+0.0001)!
                    let current=f.sample(at:t)!
                    XCTAssertEqual((b.wheelDistance-a.wheelDistance)*sign/0.0002,current.speed,accuracy:0.001)
                    XCTAssertEqual(simd_distance(a.point,b.point)/0.0002,current.speed,accuracy:0.01)
                    XCTAssertEqual(a.speed,b.speed,accuracy:0.001)
                }
            }
            for name in ["queue","holdShort","parked"] {
                let end=try XCTUnwrap(f.time(name))
                XCTAssertEqual(f.sample(at:end)!.speed,0)
                XCTAssertLessThan(f.sample(at:end-0.05)!.speed,0.05)
                XCTAssertEqual(f.sample(at:end+1)!.point,f.sample(at:end)!.point)
            }
        }
    }
}
