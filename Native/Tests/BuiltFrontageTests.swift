import XCTest
import simd
@testable import EstuaryKit

final class BuiltFrontageTests:XCTestCase {
    private func hotel(_ axis:Point, town:Int? = nil, collector:Bool = true) -> FacilitySite {
        let pad = PublicSpace(center:Point(-126,125),axis:axis,width:86,depth:64,datum:22,
                              gradeX:0,gradeZ:0,use:.garden,seed:24,town:town,snowy:false,arid:false,exits:[])
        return FacilitySite(pad:pad,use:.hotel,facing:-1,entrance:pad.point(0,-44),
                            collector:collector,lowRise:true)
    }

    func testFrontDoorOutweighsDistantHousesAndOneTallBuilding() {
        for i in 0..<8 {
            let a = Double(i) * .pi / 4
            for withTower in [true,false] {
                var site = hotel(Point(cos(a),sin(a)))
                var street = BuiltFrontage([site])
                for n in -2...2 {
                    street.record(site.pad.point(14*Double(n),-69),floors:4,home:false)
                    street.record(site.pad.point(14*Double(n),101),floors:2,home:true)
                }
                if withTower {
                    street.record(site.pad.point(54,0),floors:40,home:false)
                }
                site.adapt(to:street)
                XCTAssertEqual(site.streetFloors,4)
                XCTAssertTrue((4...5).contains(site.hotelFloors ?? 0))
                XCTAssertFalse(site.lowRise)
            }
        }
    }

    func testReversedObservationsAndUnrelatedTownCannotChangeInn() {
        for reverse in [true,false] {
            var site = hotel(Point(1,0),town:7)
            var street = BuiltFrontage([site])
            for n in 0..<12 {
                let i = reverse ? 11-n:n
                let p = site.pad.point(Double(i)*7-39,-63)
                street.record(p,floors:10,home:false,town:4)
                street.record(p,floors:i==0 ? 12:2,home:i != 0,town:7)
                street.record(site.pad.point(Double(i)*6,-150),floors:9,home:false,town:7)
            }
            site.adapt(to:street)
            XCTAssertEqual(street.sample(site)?.count,12)
            XCTAssertEqual(site.streetFloors,2)
            XCTAssertNil(site.hotelFloors)
            XCTAssertTrue(site.lowRise)
        }
    }

    func testTownShopStreetAndSparseFallback() {
        var site = hotel(Point(1,0),town:2)
        var street = BuiltFrontage([site])
        for n in 0..<3 {
            street.record(site.pad.point(Double(n)*14,-62),floors:3,home:false,town:2)
        }
        site.adapt(to:street)
        XCTAssertEqual(site.streetFloors,0)
        XCTAssertTrue(site.lowRise)
        street.record(site.pad.point(-17,-62),floors:3,home:false,town:2)
        site.adapt(to:street)
        XCTAssertEqual(site.hotelFloors,4)
    }

    func testCornerParcelChecksTheFullRotatedFootprint() {
        let circle = BoulevardCircle(center:.zero,radius:17.5,ring:[])
        let axis = simd_normalize(Point(1,-1))
        XCTAssertFalse(circle.clears(Point(39,0),axis:axis,width:40,depth:22))
        XCTAssertTrue(circle.clears(Point(58,0),axis:axis,width:40,depth:22))
    }

    func testWalksReachTheTrimmedFootwayButDoNotJumpAcrossTheStreet() {
        let site = hotel(Point(1,0))
        var park = site.pad
        park.exits = [50,50,40,40]
        let path = PublicSpace.Edge(a:park.point(56,-12),b:park.point(56,12),margin:1.35)
        let beyond = PublicSpace.Edge(a:park.point(-73,-9),b:park.point(-73,9),margin:1.35)
        let trimmed = PublicSpace.Edge(a:park.point(1,44),b:park.point(11,44),margin:1.35)
        park.connectWalks([path,beyond,trimmed])
        XCTAssertEqual(park.exits,[55.4,50,40,40])
    }

    func testTallStreetsSupportARoomTowerEvenOnACourtyardPlot() {
        let hotel = SiteModel.hotel(width:100,depth:84,seed:10,streetFloors:10)
        let height = hotel.parts.map { $0.y+$0.height }.max() ?? 0
        XCTAssertGreaterThan(height,33)
        XCTAssertLessThan(height,50)
    }
}
