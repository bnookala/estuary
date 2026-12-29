import Foundation
import simd
import XCTest
@testable import EstuaryKit

final class StreetLightingTests: XCTestCase {
    private func strip(_ length: Double = 34) -> StreetLighting.Strip {
        .init(center:Point(5,-7),axis:Point(0.8,0.6),level:43,rise:1.3,bank:-0.52,
              length:length+1.3,width:17.2)
    }

    func testLampSideAndPaintSurvivePackingOnBothApproaches() throws {
        let roads = [Point(105,0),Point(-105,0),Point(0,105),Point(0,-105)]
        let graph = CitySurvey.Graph(segments:roads.enumerated().map {
            .init(a:.zero,b:$0.element,road:$0.offset,component:0,footpath:false)
        },occupied:[],components:[])
        let widths = roads.map { _ in 12.6 }
        let mouths = StreetMouths(graph,widths:widths,network:.init(regional:[]))
        let junctions = TrafficJunctions(graph:graph,widths:widths,mouths:mouths,origin:.zero)
        let arm = try XCTUnwrap(junctions.approach(0,atEnd:false))
        let raw = mouths.cut(.zero,toward:roads[0],width:widths[0]).packed()
        let paint = StreetLighting.paint(raw,for:arm)
        XCTAssertEqual(Int(paint),Int(raw) | StreetLighting.stop | StreetLighting.crosswalk | StreetLighting.downlight)
        // The shader places the zebra 2.85...6.15 m past the curb
        // return. Leave a 1.25 m gap to the incoming car's stop line.
        let curb = Double(max(Int(paint)&255,(Int(paint)>>8)&255))/8
        XCTAssertEqual(arm.stopLine-(curb+6.15),1.25,accuracy:0.063)
        var batch = CivicBatch()
        for index in 1...2 {
            var cuts = SIMD2(repeating:paint)
            strip().light(index:index,marked:true,cuts:&cuts,in:&batch)
            XCTAssertEqual(Int(cuts[index-1]),Int(paint) | StreetLighting.lamp)
            XCTAssertEqual(cuts[2-index],paint)
        }
    }

    func testKeepPolesOutOfJunctionsAndTapers() {
        var batch = CivicBatch()
        for (length,cut) in [(15.0,Float(0)),(32,StreetMouths.Cut(positive:12).packed()),
                             (34,StreetMouths.Cut(taper:1.5).packed())] {
            var cuts = SIMD2<Float>(0,cut)
            strip(length).light(index:1,marked:true,cuts:&cuts,in:&batch)
            XCTAssertEqual(cuts,SIMD2<Float>(0,cut))
        }
    }

    func testFixturesFollowPavementAndShareTheSignalClock() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Assets/Port.esk")
        var (directory,_) = try Directory.cruiseAssets(url:url,seed:495_112_982)
        let road = strip()
        var batch = CivicBatch(), bytes = Data()
        var cuts = SIMD2<Float>.zero
        road.light(index:1,marked:true,cuts:&cuts,in:&batch)
        // Sample enough deterministic poles to include both occupied and
        // empty crossings, keeping the same phase and approach geometry.
        for i in 0..<32 {
            let arm = TrafficApproach(center:road.center+road.axis*Double(i),outward:road.axis,
                width:12.6,stopLine:11.7,control:.signal,crosswalk:true,offset:17,openSeconds:24)
            road.install(arm,in:&batch)
        }
        batch.write(to:&bytes,directory:&directory)
        for name in ["streetLamp","pedestrian"] {
            XCTAssertNotNil(directory.meshes[name])
            let draw = try XCTUnwrap(directory.draws.first { $0.mesh==name })
            XCTAssertEqual(draw.level,name=="streetLamp" ? 2:3)
            XCTAssertTrue((1..<32).contains(draw.count))
            bytes.withUnsafeBytes { raw in
                let data = raw.baseAddress!.advanced(by:draw.offset).assumingMemoryBound(to:Float.self)
                for i in 0..<draw.count {
                    let instance = data.advanced(by:16*i)
                    let p = Point(Double(instance[0]),Double(instance[2]))
                    XCTAssertEqual(Double(instance[1]),road.height(p),accuracy:0.00001)
                    if name=="pedestrian" {
                        XCTAssertEqual(instance[11],17)
                        XCTAssertEqual(instance[12],Float(road.width-1.5),accuracy:0.001)
                        XCTAssertEqual(instance[15],Float(road.bank*(road.width-1.5)/road.width),accuracy:0.001)
                    } else {
                        let boom = Point(cos(Double(instance[3])),sin(Double(instance[3])))
                        XCTAssertGreaterThan(simd_dot(boom,road.center-p),0)
                    }
                }
            }
        }
    }
}
