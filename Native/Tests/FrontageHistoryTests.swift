import XCTest
import simd
import Metal
@testable import EstuaryKit

final class FrontageHistoryTests: XCTestCase {
    func testSalesPreserveCornersAndSharedWidths() {
        let cuts = FrontageHistory.grants(203,margin:7,pitch:14,key:1847)
        XCTAssertEqual(cuts.first,7)
        XCTAssertEqual(cuts.last,210)
        let widths = zip(cuts,cuts.dropFirst()).map { Int((($1-$0)*100).rounded()) }
        XCTAssertGreaterThanOrEqual(widths.min() ?? 0,800)
        XCTAssertGreaterThan(widths[0],widths[1])
        XCTAssertEqual(widths[1],widths[2])
        XCTAssertGreaterThan(Set(widths).count,2)
        XCTAssertEqual(FrontageHistory.grants(9,margin:2,pitch:16,key:31),[2,11])
    }

    func testIndividualBearingsRemoveSynchronousBends() {
        // A deliberately pathological survey with all rows bent in phase.
        let n = 24, m = 12
        let old = (0...m).flatMap { j in (0...n).map { i -> Point in
            let x = Double(i)*100, y = Double(j)*100
            return Point(x+21*sin(y/70),y+23*sin(x/65))
        }}
        let result = surveyBearings(old,columns:n,rows:m,seed:1847,formal:false) { i,j in
            j==m/2 || i==n/2
        }
        var aligned = 0
        var signatures = Set<[Int]>()
        for j in 0...m {
            var bends = [Int]()
            for i in 1..<n {
                let k = j*(n+1)+i
                if i==n/2 || j==m/2 { XCTAssertEqual(result[k],old[k]) }
                if j==m/2 { continue }
                let a = simd_normalize(result[k]-result[k-1])
                let b = simd_normalize(result[k+1]-result[k])
                if simd_dot(a,b)>0.999999 { aligned += 1 } else { bends.append(i) }
            }
            signatures.insert(bends)
        }
        XCTAssertGreaterThan(aligned,m*(n-1)*2/3)
        XCTAssertGreaterThan(signatures.count,m/2)
    }

    func testPortConservationAndInfill() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        let scene = try EstuaryScene(device:device)
        let port = scene.buildingsByLot.filter { $0.lot.site==0 }
        let retained = port.filter { $0.history?.retained == true }
        let mills = retained.filter { $0.history?.mill == true }
        let infill = port.filter { $0.history?.division != nil }
        print("Port grants",port.count,"retained",retained.count,"old mills",mills.count,"joined",infill.count)
        XCTAssertGreaterThan(retained.count,port.count/10)
        XCTAssertGreaterThan(mills.count,20)
        XCTAssertGreaterThan(infill.count,100)
        XCTAssertTrue(retained.allSatisfy { $0.lot.id.count==1 })
        XCTAssertTrue(infill.allSatisfy { $0.lot.id.count==2 })
        XCTAssertTrue(infill.contains { $0.floors>=10 })
        for p in infill {
            let seam = try XCTUnwrap(p.history?.division)
            // Positive local x looks towards the start of the frontage.
            let mark = (p.lot.high + p.lot.low)*0.5-seam
            XCTAssertEqual(mark,p.lot.breaks[1],accuracy:1e-6)
        }
    }
}
