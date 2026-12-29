import Foundation
import simd

enum LightPreset: String, CaseIterable {
    case day = "Day", dusk = "Dusk", night = "Night"

    static var initial: Self {
        let name = ProcessInfo.processInfo.environment["ESTUARY_LIGHTING"]?.lowercased()
        return allCases.first { $0.rawValue.lowercased() == name } ?? .day
    }

    var lighting: EstuaryLighting {
        switch self {
        case .day: return .daylight
        case .dusk: return .dusk
        case .night: return .night
        }
    }
}

/// Find the actual signal nearest the viewer. Use its approach orientation
/// to frame the zebra, the incoming stop line and the opposite pavement.
struct StreetView {
    let point: Point
    let camera: WorldCamera
    let phase: Float

    static func nearest(to target:Point, in tiles:[CruiseTile], skipping:Int = 0) -> Self? {
        var candidates = [(Double,Self)]()
        for tile in tiles {
            let origin = tile.column.origin
            for batch in tile.directory.draws where batch.mesh == "trafficSignal" {
                let source = tile.buffer.contents().advanced(by:batch.offset).assumingMemoryBound(to:Float.self)
                for i in 0..<batch.count {
                    let p = source.advanced(by:16*i)
                    let pole = origin + Point(Double(p[0]),Double(p[2]))
                    let outward = Point(-sin(Double(p[3])),cos(Double(p[3])))
                    let across = Point(outward.y,-outward.x)
                    let eye = pole+outward*15+across*3.4
                    let look = -outward*23+across*3.1
                    let camera = WorldCamera(eye:SIMD3(0,p[1]+5,0),azimuth:Float(atan2(look.x,-look.y)),
                                             tilt:0.155,fov:48)
                    candidates.append((simd_distance_squared(pole,target),Self(point:eye,camera:camera,phase:p[11])))
                }
            }
        }
        guard !candidates.isEmpty else { return nil }
        candidates.sort { $0.0 < $1.0 }
        return candidates[skipping % candidates.count].1
    }
}
