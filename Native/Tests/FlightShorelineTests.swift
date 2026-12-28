import XCTest
import simd
@testable import EstuaryKit

final class FlightShorelineTests: XCTestCase {
    func testDistanceTextureMatchesSurveyAcrossCoastalLayouts() {
        var layouts = Set<AirportPlan.CrossingLayout>()
        for bias in [-1.0,0,0.3,1] {
            let project = AirportReclamation(bridgeLength:1950,coastBias:bias)
            let shore = AirportShoreline(project:project,layout:project.layout)
            let map = FlightShoreline(project:project)
            layouts.insert(project.layout)
            XCTAssertEqual(map.distance.count,map.width*map.height)
            XCTAssertLessThan(map.distance.count,1024*1024)
            let first = Point(Double(map.transform.x),Double(map.transform.y))
            let pitch = 1/Double(map.transform.z)
            func sample(_ x:Int,_ y:Int) -> Double {
                Double(map.distance[y*map.width+x])*(256.0/127)
            }
            // Compare signed metric distance against the exact polygon
            // survey, allowing half a quantization step in either direction.
            for y in stride(from:0,to:map.height,by:17) {
                for x in stride(from:0,to:map.width,by:19) {
                    let p = first+Point(Double(x),Double(y))*pitch
                    let d = max(-256,min(256,shore.signedDistance(p)))
                    XCTAssertEqual(sample(x,y),d,accuracy:1.01)
                }
            }
            // The nearest sample to every tip and re-entrant quay lies
            // within a half-texel diagonal plus quantization.
            for p in shore.contours.joined() {
                let t = ((p-first)/pitch).rounded(.toNearestOrAwayFromZero)
                XCTAssertEqual(sample(Int(t.x),Int(t.y)),0,accuracy:pitch*0.71+1.01)
            }
        }
        XCTAssertEqual(layouts,Set(AirportPlan.CrossingLayout.allCases))
    }

    func testDecksDoNotFillTheTidalChannel() {
        let project = AirportReclamation(bridgeLength:1750)
        let shore = AirportShoreline(project:project,layout:.parallel)
        let map = FlightShoreline(project:project)
        XCTAssertEqual(shore.contours.count,2)
        XCTAssertEqual(map.decks.count,shore.crossings.count+1)
        XCTAssertEqual(map.decks.first,SIMD4(0,22,2100,3850))
        for (deck,span) in zip(map.decks.dropFirst(),shore.crossings) {
            XCTAssertEqual(deck,SIMD4(Float(span.x),Float(span.width/2),Float(span.start),Float(span.end)))
            let x = Int(((deck.x-map.transform.x)*map.transform.z).rounded())
            let z = Int((((deck.z+deck.w)/2-map.transform.y)*map.transform.z).rounded())
            XCTAssertGreaterThan(map.distance[z*map.width+x],0)
        }
        for span in map.decks {
            XCTAssertLessThanOrEqual(map.deckBounds.x,span.x-span.y)
            XCTAssertGreaterThanOrEqual(map.deckBounds.z,span.x+span.y)
            XCTAssertLessThanOrEqual(map.deckBounds.y,span.z)
            XCTAssertGreaterThanOrEqual(map.deckBounds.w,span.w)
        }
    }
}
