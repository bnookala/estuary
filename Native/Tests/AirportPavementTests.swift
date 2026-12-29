import XCTest
import simd
@testable import EstuaryKit

final class AirportPavementTests: XCTestCase {
    func testPaintAndRaisedGrassCannotSupportAWheel() {
        var model = SiteModel(width:240,depth:100,seed:0)
        model.plate(0,0,100,28,0x626564,6,0.3)
        model.plate(0,0,180,1.55,0xffc548,6,0.39)
        model.plate(0,0,20,40,0x778752,4,0.35)
        let surface = AirportPavement(model)
        XCTAssertNil(surface.height(.zero))
        XCTAssertFalse(surface.supports(Point(61,0)))
        XCTAssertEqual(surface.height(Point(-41,10)),0.3)
    }

    func testWideAndNarrowbodyWheelsStayPavedInBothDirections() throws {
        let types = try ["b779","a20n","b779","a21n"].map { try XCTUnwrap(AirportAircraft.types[$0]) }
        for family in AirportPlan.Family.allCases {
            // Cover the independent runway stagger and length cycles on
            // compact fields and each mainland and island intersection.
            let layouts = AirportPlan.CrossingLayout.allCases
            let count = family.largeSite ? layouts.count*2:20
            for k in 0..<count {
                let layout = family.largeSite ? layouts[k/2]:nil
                let project = family.largeSite && k%2==1 ? AirportReclamation(bridgeLength:4300):nil
                let plan = AirportPlan(center:.zero,elevation:0,yaw:0,seed:UInt32(family.largeSite ? 1847+k:k),
                                       family:family,crossing:layout,reclamation:project)
                let site = Airfield(plan).assemble()
                let pavement = try XCTUnwrap(site.network.pavement)
                let field = "\(family) seed \(plan.seed)"
                // Include unused lanes and empty stands. This test must
                // catch a missing surface even when dispatch rejects it.
                func survey(_ a:Point,_ b:Point,_ halfTrack:Double,_ id:String) {
                    let u = simd_normalize(b-a)
                    let v = Point(-u.y,u.x)*halfTrack
                    let n = max(1,Int(ceil(simd_distance(a,b)/2)))
                    for i in 0...n {
                        let p = a+(b-a)*(Double(i)/Double(n))
                        if !pavement.supports(p) || !pavement.supports(p-v) || !pavement.supports(p+v) {
                            return XCTFail("\(field) missing pavement on \(id) near \(p)")
                        }
                    }
                }
                for lane in site.network.lanes {
                    survey(lane.a,lane.b,lane.width>=36 ? 5.485:3.795,lane.name)
                }
                for (i,stand) in site.network.stands.enumerated() {
                    survey(stand.nose,stand.entry,stand.isHeavy ? 5.485:3.795,"stand \(i)")
                }
                for reverse in [false,true] {
                    let traffic = AirportTraffic(plan:plan,network:site.network,model:site.model,
                                                 reverse:reverse,manifest:types)
                    let label = "\(field), reverse \(reverse)"
                    XCTAssertEqual(traffic.flights.count,types.count,label)
                    for flight in traffic.flights {
                        try check(flight,pavement,label)
                    }
                }
            }
        }
    }

    func testRegionalWindowSeatDepartureQueue() throws {
        // Physical field reached by the seed-1847 Cruise flight.
        let plan = AirportPlan(center:Point(2614.4157,-30845.2100),elevation:95.54009477,
                               yaw:54.19949 * .pi/180,seed:1_220_086_886,family:.regional)
        let site = Airfield(plan).assemble()
        let manifest = try ["a20n","b789","b779","a21n"].map { try XCTUnwrap(AirportAircraft.types[$0]) }
        let traffic = AirportTraffic(plan:plan,network:site.network,model:site.model,manifest:manifest)
        let flight = try XCTUnwrap(traffic.flights.first { $0.plane.id=="b789" })
        XCTAssertTrue(flight.frames.contains { $0.phase == .queue })
        try check(flight,AirportPavement(site.model),"regional B789")
    }

    private func check(_ flight:AirportTraffic.Flight,_ pavement:AirportPavement,_ label:String) throws {
        let plane = flight.plane
        // Nose-relative wheel pair centres from the indexed Window Seat
        // meshes. Check the outer axles too: on a curve the front and back
        // wheels of a six-wheel truck follow different paths.
        let axles:[Double]
        switch plane.id {
        case "b779": axles = [36.76712,plane.mainGear,39.6932]
        case "b789": axles = [30.48435,31.99565]
        default: axles = [plane.mainGear]
        }
        var gear = [Point(plane.reference-plane.noseGear,0)]
        for axle in axles {
            gear.append(Point(plane.reference-axle,-plane.halfTrack))
            gear.append(Point(plane.reference-axle, plane.halfTrack))
        }
        let ground = flight.frames.drop { $0.phase == .final }.prefix { $0.phase != .climb }
        var previous = try XCTUnwrap(ground.first,label)
        for frame in ground {
            let travel = simd_distance(previous.point,frame.point)
            let turn = simd_distance(previous.forward,frame.forward)
            if travel<1e-6 && turn<1e-6 && frame.phase != .landing { continue }
            // Sample between half-second poses. Include the longer path
            // traced by the nose when the main gear rounds a fillet.
            let stride = turn>1e-6 ? 1.0:4
            let steps = max(1,Int(ceil((travel+turn*plane.wheelbase)/stride)))
            for i in 1...steps {
                let t = Double(i)/Double(steps)
                let p = previous.point+(frame.point-previous.point)*t
                let u = simd_normalize(previous.forward+(frame.forward-previous.forward)*t)
                let v = Point(-u.y,u.x)
                for local in gear {
                    let wheel = p+u*local.x+v*local.y
                    if !pavement.supports(wheel) {
                        return XCTFail("\(label), stand \(flight.stand), \(frame.phase) wheel \(local) off pavement at \(wheel)")
                    }
                }
            }
            previous = frame
        }
    }
}
