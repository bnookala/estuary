import XCTest
import simd
@testable import EstuaryKit

final class RailTerminusTests: XCTestCase {
    func testRailwayKitsReplayAndFit() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        let (assets,_) = try Directory.cruiseAssets(url:url,seed:1847)
        for type in RailTerminus.allCases {
            for seed:UInt32 in [0,1,1847,.max] {
                let model = type.model(seed:seed)
                XCTAssertEqual(model.parts,type.model(seed:seed).parts)
                for p in model.parts {
                    let far = simd_abs(p.position)+p.extent
                    guard assets.meshes[p.mesh] != nil, p.y.isFinite, p.rise.isFinite,
                          [p.width,p.height,p.depth].allSatisfy({ $0>0 && $0.isFinite }),
                          far.x<=model.width/2+1e-6,far.y<=model.depth/2+1e-6 else {
                        XCTFail("Invalid part in \(type) seed \(seed) — \(p)")
                        return
                    }
                }
            }
        }
    }

    func testApproachContinuity() {
        for type in RailTerminus.allCases {
            let site = type.model(seed:1847)
            let paths = site.parts.filter { $0.kind==7 }
            // Each chord overlaps its neighbour by up to 24 cm. Only
            // the buffered ends and the main lines may terminate here.
            func endpoint(_ p:SiteModel.Part,_ side:Double) -> Point {
                p.position + Point(-p.axis.y,p.axis.x)*(side*p.depth/2)
            }
            let head = paths.map { endpoint($0,-1).y }.min()!
            for p in paths {
                let a = endpoint(p,-1), b = endpoint(p,1)
                XCTAssertGreaterThan(b.y,a.y)
                if a.y>head+0.01 {
                    XCTAssertTrue(paths.contains { simd_distance(endpoint($0,1),a)<0.25 })
                }
                if b.y<site.depth/2-0.01 {
                    XCTAssertTrue(paths.contains { simd_distance(endpoint($0,-1),b)<0.25 })
                }
            }
        }
    }

    func testIslandsAndTrainClearance() {
        let plans:[(RailTerminus,Int,Double,Int,Int)] = [
            (.local,1,110,1,4),(.city,2,180,2,15),(.grand,4,270,5,53)
        ]
        for (type,count,length,trains,cars) in plans {
            let site = type.model(seed:1847)
            let platforms = site.parts.filter { $0.mesh=="block" && $0.depth==length && $0.width==9.4 }
            XCTAssertEqual(platforms.count,count)
            let tracks = site.parts.filter { $0.kind==7 && $0.depth==length+6 }
            XCTAssertEqual(tracks.count,2*count)
            let exits = site.parts.filter { $0.kind==7 && abs($0.position.y+$0.extent.y-site.depth/2)<0.01 }
            XCTAssertEqual(exits.count,count)
            let parked = site.parts.filter { $0.mesh=="railcar" }
            XCTAssertEqual(parked.count,cars)
            XCTAssertEqual(Set(parked.map { $0.position.x }).count,trains)
            for track in tracks {
                let x = track.position.x
                let head = track.position.y-track.depth/2
                XCTAssertEqual(platforms.filter { abs($0.position.x-x)==6.5 }.count,1)
                let buffers = site.parts.filter { $0.mesh=="block" && $0.position==Point(x,head+1.5) }
                XCTAssertEqual(buffers.count,2)
                var end = head+2.35
                for car in parked.filter({ $0.position.x==x }).sorted(by:{ $0.position.y<$1.position.y }) {
                    XCTAssertGreaterThan(car.position.y-car.depth/2,end)
                    end = car.position.y+car.depth/2
                    XCTAssertLessThan(end,head+length)
                    for part in site.parts where part.mesh=="block" && part.y<4.2 {
                        let gap = simd_abs(part.position-car.position)-part.extent-car.extent
                        XCTAssertGreaterThan(max(gap.x,gap.y),0.05,"\(type) body clearance — \(part)")
                    }
                }
            }
        }
    }
}
