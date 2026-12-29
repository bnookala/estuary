import XCTest
import simd
@testable import EstuaryKit

final class RoadTrafficTests: XCTestCase {
    private func crossing(_ width:Double, perpendicular:Double = 10, origin:Point = .zero) -> (RoadTraffic,TrafficJunctions) {
        let ends = [Point(-250,0),Point(250,0),Point(0,-250),Point(0,250),Point(225,225)]
        let graph = CitySurvey.Graph(segments:ends.enumerated().map { i,p in
            .init(a:i%2 == 0 ? p:.zero,b:i%2 == 0 ? .zero:p,road:i,component:0,footpath:i==4)
        },occupied:[],components:[])
        let widths = [width,width,perpendicular,perpendicular,2.7]
        let mouths = StreetMouths(graph,widths:widths,network:StreetNetworkMap(regional:[]))
        let rules = TrafficJunctions(graph:graph,widths:widths,mouths:mouths,origin:origin)
        let traffic = RoadTraffic(graph:graph,widths:widths,junctions:rules,origin:origin) {
            12+$1.x*0.02
        }
        return (traffic,rules)
    }

    func testBumperCrossesOnlyOnPermittedPhaseAndStopHasDwell() throws {
        for width in [7.6,10,12.6] {
            let (traffic,junctions) = crossing(width)
            let approach = try XCTUnwrap(junctions.approach(0,atEnd:true))
            XCTAssertEqual(approach.control,width<9.5 ? .stop:.signal)
            var passes = 0, stopped = 0
            var previous = [UInt32:Double]()
            for i in -1200...2400 {
                let time = Double(i)*0.05
                traffic.sample(seconds:time,eye:.zero,range:500) { pose in
                    let p = pose.point
                    // Footways cannot carry traffic, even on an otherwise
                    // viable chord through the centre of the junction.
                    XCTAssertTrue(abs(p.x)<6 || abs(p.y)<6)
                    guard abs(pose.yaw + .pi/2)<0.01 else { return }
                    XCTAssertLessThan(p.y,0)
                    XCTAssertGreaterThan(p.y,-width/2)
                    XCTAssertEqual(pose.level,12+p.x*0.02,accuracy:0.001)
                    XCTAssertEqual(pose.rise,pose.vehicle.length*0.02,accuracy:0.001)
                    let nose = p.x+pose.vehicle.length/2+approach.stopLine
                    guard abs(nose)<2 else { return }
                    if abs(nose+0.85)<0.005 && pose.braking { stopped += 1 }
                    if let before = previous[pose.seed], before<0 && nose>=0 {
                        XCTAssertTrue(approach.mayEnter(at:time))
                        XCTAssertFalse(approach.pedestrianWalk(at:time))
                        passes += 1
                    }
                    previous[pose.seed] = nose
                }
            }
            XCTAssertGreaterThan(passes,0)
            if approach.requiresFullStop { XCTAssertGreaterThan(stopped,25) }
        }
    }

    func testRearBumperClearsBeforeConflictingTrafficAndWalkers() throws {
        var truck = false
        for (width,other) in [(15.0,15.0),(10,7.6),(7.2,7.2)] {
            for seed in 0..<12 {
                let (traffic,junctions) = crossing(width,perpendicular:other,origin:Point(Double(seed)*123,10))
                let arms = try (0..<4).map { try XCTUnwrap(junctions.approach($0,atEnd:$0%2 == 0)) }
                for tick in 0..<1200 {
                    let time = Double(tick)/10
                    var occupants = [(point:Point,half:Point)]()
                    traffic.sample(seconds:time,eye:.zero,range:45) { car in
                        let horizontal = abs(sin(car.yaw))>0.5
                        let direction = Point(-sin(car.yaw),cos(car.yaw))
                        let index = horizontal ? (direction.x>0 ? 0:1) : (direction.y>0 ? 2:3)
                        let arm = arms[index]
                        let along = simd_dot(car.point,direction)
                        let halfLength = car.vehicle.length/2
                        if along+halfLength > -arm.stopLine && along-halfLength < arms[index^1].stopLine {
                            if car.vehicle == .truck { truck = true }
                            XCTAssertFalse(arm.pedestrianWalk(at:time))
                            XCTAssertLessThan(arm.phase(at:time),arm.openSeconds+6)
                        }
                        let half = horizontal ? Point(halfLength,car.vehicle.width/2) :
                            Point(car.vehicle.width/2,halfLength)
                        for other in occupants {
                            let gap = simd_abs(car.point-other.point) - half - other.half
                            XCTAssertGreaterThan(max(gap.x,gap.y),0)
                        }
                        occupants.append((car.point,half))
                    }
                }
            }
        }
        XCTAssertTrue(truck)
    }

    func testPlaybackIsSeekableAndFilteredBySlantRangeAndDensity() {
        let (traffic,_) = crossing(12.6)
        func sample(_ seconds:Double, altitude:Float = 12, density:Double = 1) -> [Point] {
            var positions = [Point]()
            traffic.sample(seconds:seconds,eye:SIMD3(0,altitude,0),range:280,density:density) {
                positions.append($0.point)
            }
            return positions
        }
        let positions = sample(5)
        XCTAssertFalse(positions.isEmpty)
        XCTAssertNotEqual(sample(18),positions)
        XCTAssertEqual(sample(-115),positions)
        XCTAssertEqual(sample(120_005),positions)
        XCTAssertTrue(sample(5,altitude:900).isEmpty)
        XCTAssertTrue(sample(5,density:0).isEmpty)
        XCTAssertTrue(Set(sample(5,density:0.5)).isSubset(of:Set(positions)))
        XCTAssertLessThan(traffic.storageBytes,4096)
    }

    func testTileClipBankAndTaper() {
        let edge = CruiseColumn.width/2
        let a = Point(edge-1400,0), b = Point(edge-600,0), c = Point(edge+300,0)
        let graph = CitySurvey.Graph(segments:[
            .init(a:a,b:b,road:0,component:0,footpath:false),
            .init(a:c,b:b,road:1,component:0,footpath:false),
            .init(a:c,b:c+Point(0,1200),road:2,component:0,footpath:false)
        ],occupied:[],components:[])
        let widths = [12.6,7.2,10]
        let mouths = StreetMouths(graph,widths:widths,network:StreetNetworkMap(regional:[]))
        let rules = TrafficJunctions(graph:graph,widths:widths,mouths:mouths,origin:.zero)
        var grades = RoadTraffic.Grades(graph)
        var traffic = RoadTraffic(graph:graph,widths:widths,junctions:rules,origin:.zero) {
            XCTAssertNotEqual($0,2)
            return grades.request($0,$1)
        }
        let eye = SIMD3<Float>(Float(b.x),20,0)
        traffic.sample(seconds:12,eye:eye,range:2000) { _ in
            XCTFail("A vehicle cannot appear without its street surface")
        }
        for i in 0...1 {
            let e = graph.segments[i], center = (e.a+e.b)*0.5
            let length = simd_distance(e.a,e.b)+1.3
            let axis = simd_normalize(e.b-e.a)
            let strip = StreetLighting.Strip(center:center,axis:axis,level:20+(center.x-b.x)*0.02,
                rise:length*axis.x*0.02,bank:widths[i]*axis.x*0.03,length:length,width:widths[i])
            grades.fit(strip,segment:i,to:&traffic)
        }
        var colors = Set<UInt32>()
        var west = false, east = false
        for time in 0...120 {
            var positions = [TrafficPose]()
            traffic.sample(seconds:Double(time),eye:eye,range:2000) { car in
                let p = car.point
                XCTAssertLessThan(p.x+car.vehicle.length/2,edge)
                XCTAssertGreaterThan(p.x,a.x)
                XCTAssertEqual(abs(p.y),1.75,accuracy:0.001)
                XCTAssertEqual(car.level,20+(p.x-b.x)*0.02-p.y*0.03,accuracy:0.001)
                if p.x<b.x { west = true } else { east = true }
                for other in positions where other.point.y == p.y {
                    XCTAssertGreaterThan(abs(other.point.x-p.x),car.vehicle.length+7)
                    XCTAssertNotEqual(other.seed,car.seed)
                }
                positions.append(car)
                colors.insert(car.seed)
            }
        }
        XCTAssertTrue(west && east)
        XCTAssertGreaterThan(colors.count,4)
    }
}
