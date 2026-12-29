import XCTest
import simd
@testable import EstuaryKit

final class AirportShorelineTests: XCTestCase {
    func testDryCapMatchesTheSurveyAndProtectsTheRunways() throws {
        for layout in AirportPlan.CrossingLayout.allCases {
            for bias in [-1.0,0,1] {
                let project = AirportReclamation(bridgeLength:4200,coastBias:bias)
                let field = AirportPlan(center:Point(1251,-450),elevation:9,yaw:1.25,seed:1847,
                                        family:.fanCore,crossing:layout,reclamation:project)
                let shore = try XCTUnwrap(field.shoreline)
                let works = try XCTUnwrap(AirportEarthworks(field))
                let model = Airfield(field)
                var area = 0.0
                for contour in shore.contours {
                    model.reclaim(contour)
                    var a = contour.last!
                    for b in contour {
                        area += (a.x*b.y-a.y*b.x)/2
                        XCTAssertTrue(field.reserves(field.world(b),margin:0))
                        a = b
                    }
                }
                var cap = 0.0
                for part in model.model.parts {
                    cap += part.width*part.depth/2
                    let normal = Point(-part.axis.y,part.axis.x)
                    let t = part.mesh == "shoreLeft" ? -1.0 : 1
                    let center = part.position + (part.axis*(part.width*t)-normal*part.depth)/6
                    XCTAssertTrue(field.contains(field.world(center)))
                }
                XCTAssertEqual(area,cap,accuracy:0.01)
                for r in field.runways {
                    for i in 0...60 {
                        let u = Double(i)/60
                        for lateral in [-90.0,0,90,193] {
                            let extensionLength = lateral > 100 ? -80.0 : 140
                            let p = r.point(r.start-extensionLength+u*(r.length+extensionLength*2),offset:lateral)
                            XCTAssertLessThan(shore.signedDistance(p),-18,"\(layout) \(p)")
                            XCTAssertTrue(works.grade(field.world(p),bed:-35)?.pad == true)
                        }
                    }
                }
                let bay: Point
                switch layout {
                case .parallel: bay = Point(0,-1615)
                case .grid: bay = Point(-570,-2200)
                case .diagonal: bay = Point(1880,-1490)
                case .offset: bay = Point(-1840,-2080)
                }
                XCTAssertGreaterThan(shore.signedDistance(bay),130)
                XCTAssertFalse(field.contains(field.world(bay)))
                XCTAssertFalse(works.grade(field.world(bay),bed:-35)?.pad ?? false)
            }
        }
    }

    func testApronsAndTerminalsStayOnLand() throws {
        for (family,bias) in [(AirportPlan.Family.terraces,0.0),(.starfish,1),(.boulevard,0.3),(.fanCore,-1),
                              (.delta,-1),(.delta,0),(.delta,0.3),(.delta,1),
                              (.orchard,-1),(.orchard,0),(.orchard,0.3),(.orchard,1)] {
            let project = AirportReclamation(bridgeLength:4200,coastBias:bias)
            let field = AirportPlan(center:.zero,elevation:9,yaw:0,seed:1847,family:family,reclamation:project)
            let shore = try XCTUnwrap(field.shoreline)
            // Isolate the airfield above the civil works, excluding the
            // actual bridge, maritime structures and perimeter armour.
            let site = Airfield(field)
            site.islandWorks(project)
            let start = site.model.parts.count
            let parts = field.model().parts.dropFirst(start)
            var failures = [String]()
            for part in parts where part.width*part.depth > 30 {
                let u = part.axis, v = Point(-u.y,u.x)
                for dx in [-0.5,0.0,0.5] {
                    for dz in [-0.5,0.5] {
                        let p = part.position + u*(part.width*dx) + v*(part.depth*dz)
                        if shore.crossings.contains(where:{ abs($0.x-p.x) < $0.width/2 && p.y >= $0.start && p.y <= $0.end }) { continue }
                        if shore.signedDistance(p) > 1 && failures.count < 8 {
                            failures.append("\(part.mesh) \(part.position) to \(p)")
                        }
                    }
                }
            }
            XCTAssertTrue(failures.isEmpty,"\(family) \(failures)")
        }
    }
}
