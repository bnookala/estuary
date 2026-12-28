import Foundation
import simd

/// Anchor of the mainland causeway in the airport frame, measured from
/// the public access point. The bridge crosses a separate tidal channel.
struct AirportReclamation: Equatable {
    let bridgeLength: Double
    static let level = 9.0
    static let halfSize = Point(2700, 2100)

    /// Trace shallow coastal shelves from the city. Test the entire island,
    /// channel and mainland abutment before displacing a dry airport bid.
    static func survey(_ world: WorldGeography, core: Point, base: Point, axis: Double,
                       budget: Double) -> (center: Point, angle: Double, project: Self)? {
        var best = budget
        var site: (Point, Double, Self)?
        let tide = Alignment.sea
        for i in 0..<24 {
            let a = axis + Double(i) * .pi / 12
            let out = Point(cos(a), sin(a))
            let lateral = Point(-out.y, out.x)
            var dry = 3750.0
            for step in 4...16 {
                let end = Double(step) * 1250
                if world.height(core + out * end) >= tide {
                    dry = end
                    continue
                }
                guard dry == end - 1250 else { continue }
                var wet = end
                for _ in 0..<5 {
                    let d = (dry + wet) * 0.5
                    if world.height(core + out * d) >= tide { dry = d } else { wet = d }
                }
                let offshore = 3550.0
                let p = core + out * (wet + offshore)
                let tile = (p / CruiseColumn.width).rounded(.toNearestOrAwayFromZero) * CruiseColumn.width
                guard wet + offshore >= 8500, simd_reduce_max(abs(p - base)) < 68_000,
                      simd_reduce_max(abs(p - tile)) < 11_500,
                      world.height(p) < tide - 5 else { continue }
                let coast = core + out * wet
                guard world.height(coast + out * 500) < tide,
                      world.height(coast + out * 1050) < tide else { continue }
                // Avoid severing headlands or building on the deep ocean floor.
                var depth = 0.0, high = -Double.infinity, count = 0
                for x in -2...2 {
                    for z in -2...2 {
                        let q = p + lateral * (Double(x) * 1395) + out * (Double(z) * 1095)
                        let h = world.height(q)
                        if h < tide { count += 1 }
                        high = max(high, h)
                        depth += max(0, tide - h) / 25
                    }
                }
                guard count >= 23, high < 12, depth <= 85 else { continue }
                for setback in [300.0, 500, 750] {
                    let anchor = coast - out * setback
                    let h = world.height(anchor)
                    guard simd_reduce_max(abs(anchor - tile)) < 13_500,
                          h > 1, h < 48, world.height(anchor - out * 300) > 2 else { continue }
                    let cost = 18 + wet / 1650 + depth / 9 + abs(h - level) / 5 + setback / 400
                    if cost < best {
                        best = cost
                        let length = offshore + setback - halfSize.y
                        site = (p, atan2(out.x, -out.y), Self(bridgeLength: length))
                    }
                }
            }
        }
        return site
    }
}

/// One fixed engineering surface for the close terrain, city survey and
/// all three flight pitches. Coordinates are tile-local metres.
struct AirportEarthworks {
    private let center, axis, normal: Point
    private let landing: Double

    init(center: Point, yaw: Double, project: AirportReclamation) {
        self.center = center
        axis = Point(cos(yaw), sin(yaw))
        normal = Point(-axis.y, axis.x)
        landing = AirportReclamation.halfSize.y + project.bridgeLength
    }

    init?(_ field: AirportPlan?) {
        guard let field, let project = field.reclamation else { return nil }
        self.init(center: field.center, yaw: field.yaw, project: project)
    }

    struct Grade {
        let bed: Double
        var pad = false
        var surface: Double? { bed < Alignment.sea ? Alignment.sea : nil }
    }

    func grade(_ p: Point, bed: Double) -> Grade? {
        let d = p - center
        guard simd_length_squared(d) < 5500 * 5500 else { return nil }
        let x = abs(simd_dot(d, axis)), z = simd_dot(d, normal)
        let bounds = AirportReclamation.halfSize
        let edge = max(x - bounds.x, abs(z) - bounds.y)
        let level = AirportReclamation.level
        // One diagonal of the 64 m terrain grid keeps every corner flat.
        // The rigid island mesh supplies the exact retaining wall in close view.
        if edge <= 92 { return Grade(bed: level, pad: true) }
        let apron = hypot(x, z - landing - 45)
        if apron < 840 {
            return Grade(bed: blend(level, bed, fade(245, 840, apron)))
        }
        // Preserve the open strait around the island, even where a shoal
        // would otherwise join the apron to the mainland.
        let ring = fade(675, 345, edge)
        let channel = z > bounds.y ? fade(425, 140, x) * fade(landing - 220, landing - 580, z) : 0
        let cut = max(ring, channel)
        guard cut > 0 else { return nil }
        return Grade(bed: blend(bed, min(bed, Alignment.sea - 10), cut))
    }
}

extension AirportPlan {
    /// Additional clearance for wall toes, the coast survey's interpolation
    /// footprint and bridge approaches. Keep the landside fork accessible.
    func reserves(_ p: Point, margin: Double) -> Bool {
        guard let project = reclamation else { return contains(p, margin: margin) }
        let q = local(p)
        let pad = abs(q.x) < halfSize.x + 170 + margin && abs(q.y) < halfSize.y + 170 + margin
        let span = abs(q.x) < 45 + margin && q.y > halfSize.y &&
            q.y < halfSize.y + project.bridgeLength + min(margin, 50)
        return pad || span
    }
}
