import XCTest
import simd
@testable import EstuaryKit

final class TrafficJunctionTests: XCTestCase {
    private func junction(_ widths:[Double], length:Double = 90, footway:Int? = nil,
                          origin:Point = .zero) -> TrafficJunctions {
        let ends = [Point(1,0),Point(-1,0),Point(0,1),Point(0,-1)]
        let graph = CitySurvey.Graph(segments:widths.indices.map { i in
            let end = ends[i]*length
            return .init(a:i%2 == 0 ? .zero:end,b:i%2 == 0 ? end:.zero,
                         road:i,component:0,footpath:i == footway)
        },occupied:[],components:[])
        let mouths = StreetMouths(graph,widths:widths,network:.init(regional:[]))
        return TrafficJunctions(graph:graph,widths:widths,mouths:mouths,origin:origin)
    }

    func testOpposingGreensAndProtectedWalkIntervals() throws {
        let node = junction([12.6,12.6,10,10],origin:Point(-6720,198))
        let main = try XCTUnwrap(node.approach(0,atEnd:false))
        let opposite = try XCTUnwrap(node.approach(1,atEnd:true))
        let side = try XCTUnwrap(node.approach(2,atEnd:false))
        XCTAssertEqual(main.control,.signal)
        XCTAssertEqual(main.offset,opposite.offset)
        XCTAssertEqual(abs(main.offset-side.offset),30)
        for tick in -240...240 {
            let time = Double(tick)/2-Double(main.offset)
            XCTAssertFalse(main.mayEnter(at:time) && side.mayEnter(at:time))
            if main.pedestrianWalk(at:time) { XCTAssertTrue(side.mayEnter(at:time)) }
            XCTAssertTrue(main.mayEnter(at:main.earliest(time:time)))
            XCTAssertEqual(main.phase(at:time),main.phase(at:time+60))
        }
        let zero = -Double(main.offset)
        XCTAssertTrue(main.mayEnter(at:zero+23.99))
        XCTAssertFalse(main.mayEnter(at:zero+24))
        XCTAssertEqual(main.earliest(time:zero+24),zero+60)
        XCTAssertTrue(main.pedestrianWalk(at:zero+30))
        XCTAssertFalse(main.pedestrianWalk(at:zero+44))
    }

    func testNonconflictingStopsAndPriority() throws {
        let node = junction([10,10,7.6,7.6])
        let major = try XCTUnwrap(node.approach(1,atEnd:true))
        let minor = try XCTUnwrap(node.approach(2,atEnd:false))
        XCTAssertEqual(major.control,.priority)
        XCTAssertTrue(minor.requiresFullStop)
        XCTAssertTrue(minor.crosswalk)
        for tick in 0..<120 {
            let time = Double(tick)/2
            XCTAssertFalse(major.mayEnter(at:time) && minor.mayEnter(at:time))
            XCTAssertFalse(minor.pedestrianWalk(at:time) && minor.mayEnter(at:time))
        }
        let local = junction([7.6,7.6,7.6,7.6])
        for i in 0..<4 {
            let a = try XCTUnwrap(local.approach(i,atEnd:i%2 == 1))
            XCTAssertTrue(a.requiresFullStop)
            XCTAssertFalse(a.crosswalk)
            XCTAssertEqual(a.stopLine,6.1,accuracy:0.01)
        }
    }

    func testSignsFaceBothSurveyDirectionsOnTheIncomingLeft() throws {
        let arms = junction([12.6,12.6,12.6,12.6])
        for i in 0..<4 {
            let a = try XCTUnwrap(arms.approach(i,atEnd:i%2 == 1))
            let driverLeft = Point(-a.outward.y,a.outward.x)
            XCTAssertEqual(simd_dot(a.pole-a.center,driverLeft),a.width/2+0.92,accuracy:0.001)
            XCTAssertEqual(simd_dot(a.pole-a.center,a.outward),a.stopLine-1.1,accuracy:0.001)
            XCTAssertNil(arms.approach(i,atEnd:i%2 == 0))
        }
        let tee = junction([10,10,7.6])
        let branch = try XCTUnwrap(tee.approach(2,atEnd:false))
        XCTAssertEqual(branch.control,.stop)
        XCTAssertEqual(branch.pole.y,branch.stopLine,accuracy:0.01)
    }

    func testNoSignalsOnFootwaysElbowsOrCrowdedBlocks() {
        XCTAssertNil(junction([10,10]).approach(0,atEnd:false))
        XCTAssertNil(junction([10,10,2.7],footway:2).approach(0,atEnd:false))
        XCTAssertNil(junction([10,10,10,10],length:19).approach(0,atEnd:false))
    }

    func testSignalAndVehicleMeshesHaveLitFacesAndValidBounds() {
        func slots(_ mesh:RoadMesh) -> Set<Float> {
            let v = mesh.vertices
            XCTAssertEqual(v.count%21,0)
            XCTAssertTrue(v.allSatisfy(\.isFinite))
            return Set(stride(from:6,to:v.count,by:7).map { v[$0] })
        }
        XCTAssertTrue(slots(TrafficJunctions.signalMesh()).isSuperset(of:[20,21,22,26,27,28]))
        XCTAssertTrue(slots(TrafficJunctions.stopMesh()).isSuperset(of:[0,2,10]))
        for model in TrafficVehicle.allCases {
            let near = model.geometry(), medium = model.mediumGeometry()
            XCTAssertTrue(slots(near).isSuperset(of:[23,24,25]))
            XCTAssertTrue(slots(medium).isSuperset(of:[23,24]))
            XCTAssertLessThan(medium.vertices.count,near.vertices.count/3)
            for v in [near.vertices,medium.vertices] {
                var minimum = Float.infinity
                for i in stride(from:0,to:v.count,by:7) {
                    XCTAssertLessThanOrEqual(abs(v[i]),0.501)
                    XCTAssertLessThanOrEqual(abs(v[i+2]),0.501)
                    XCTAssertLessThanOrEqual(v[i+1],1.001)
                    minimum = min(minimum,v[i+1])
                }
                XCTAssertEqual(minimum,0,accuracy:0.001)
            }
        }
        let full = Set((0..<100).map { TrafficVehicle.pick(seed:UInt32($0),heavy:true) })
        let local = Set((0..<100).map { TrafficVehicle.pick(seed:UInt32($0),heavy:false) })
        XCTAssertEqual(full,Set(TrafficVehicle.allCases))
        XCTAssertTrue(local.isDisjoint(with:[.bus,.truck,.delivery]))
    }
}
