import Foundation
import simd

/// Anchor of the mainland causeway in the airport frame, measured from
/// the public access point. The bridge crosses a separate tidal channel.
struct AirportReclamation: Equatable {
    let bridgeLength: Double
    /// Signed difference in shore proximity. Positive points to the +X end.
    let coastBias: Double
    static let level = 9.0
    static let landingRadius = 245.0
    static let shoreReach = Point(2850,2730)
    static let outerSlope = 675.0
    static let halfSize = Point(2700, 2100)

    init(bridgeLength: Double, coastBias: Double = 0) {
        self.bridgeLength = bridgeLength
        self.coastBias = min(1, max(-1, coastBias))
    }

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
                // Estimate nearshore fill cost before surveying the full offshore site.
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
                    guard cost < best else { continue }
                    // Keep the complete fill, its underwater slopes and two
                    // terrain samples inside the same streaming tile.
                    let reach = abs(lateral) * (shoreReach.x + outerSlope) + abs(out) * (shoreReach.y + outerSlope)
                    // Try a 4.2 km crossing, then reach beyond any headland.
                    // Use a closer shelf if deep water closes off the outer sites.
                    for span in [4200.0, 4800, 5400, 3800] {
                        let center = anchor + out * (halfSize.y + span)
                        guard simd_reduce_max(abs(center - base)) < 68_000,
                              simd_reduce_max(abs(center - tile) + reach) < CruiseColumn.width / 2 - 128,
                              let bias = shoreline(world, center: center, along: lateral, inland: -out)
                        else { continue }
                        best = cost
                        site = (center, atan2(out.x, -out.y), Self(bridgeLength: span, coastBias: bias))
                        break
                    }
                }
            }
        }
        return site
    }

    /// Require a marine shelf across the whole airfield and a 1.4 km
    /// channel across the entire landward edge. Isolated tidal shoals may
    /// be incorporated, but a continuous headland cannot be cut away.
    private static func shoreline(_ world: WorldGeography, center: Point,
                                  along: Point, inland: Point) -> Double? {
        let tide = Alignment.sea
        guard world.height(center) < tide - 5 else { return nil }
        var depth = 0.0, shoals = 0, difference = 0.0
        // A 250 m grid covers ±3 km along the runways and extends
        // inland from −2,850 to +3,650 m, leaving room for shore armour.
        for i in -12...12 {
            let base = center + along * (Double(i) * 250)
            var dryRun = 0
            for j in -11...15 {
                let h = world.height(base + inland * (Double(j) * 250 - 100))
                guard h < tide + 1 else { return nil }
                if h >= tide {
                    shoals += 1
                    dryRun += 1
                    guard dryRun <= 2, shoals <= 6 else { return nil }
                } else { dryRun = 0 }
                if j <= 9 { depth += max(0, tide - h) }
            }
            // Six paired soundings at the outer ends measure asymmetry of
            // the coast beyond the clear channel, independently of depth.
            if abs(i) >= 7 {
                var distance = 3850.0
                while distance < 8850 && world.height(base + inland * distance) < 0 {
                    distance += 200
                }
                difference += i < 0 ? distance : -distance
            }
        }
        guard depth / (25 * 21) <= 85 else { return nil }
        return difference / (6 * 2400)
    }
}

/// One fixed engineering surface for the close terrain, city survey and
/// all three flight pitches. Coordinates are tile-local metres.
struct AirportEarthworks {
    private let center, axis, normal: Point
    private let landing: Double
    private let shoreline: AirportShoreline

    init(center: Point, yaw: Double, project: AirportReclamation, layout: AirportPlan.CrossingLayout? = nil) {
        shoreline = AirportShoreline(project:project,layout:layout ?? project.layout)
        self.center = center
        axis = Point(cos(yaw), sin(yaw))
        normal = Point(-axis.y, axis.x)
        landing = AirportReclamation.halfSize.y + project.bridgeLength
    }

    init?(_ field: AirportPlan?) {
        guard let field, let project = field.reclamation else { return nil }
        self.init(center: field.center, yaw: field.yaw, project: project, layout: field.crossingLayout)
    }

    struct Grade {
        let bed: Double
        var pad = false
        var surface: Double? { bed < Alignment.sea ? Alignment.sea : nil }
    }

    func grade(_ p: Point, bed: Double) -> Grade? {
        let d = p - center
        guard simd_length_squared(d) < (landing+900)*(landing+900) else { return nil }
        let u = simd_dot(d, axis), z = simd_dot(d, normal), x = abs(u)
        guard x < 3600, z > -3500, z < 2800 || x < 840 else { return nil }
        let bounds = AirportReclamation.halfSize
        let edge = z < 2800 ? shoreline.signedDistance(Point(u,z)) : Double.infinity
        let level = AirportReclamation.level
        if edge <= 0 { return Grade(bed: level, pad: true) }
        let apron = hypot(x, z - landing - 45)
        if apron < 840 {
            return Grade(bed: blend(level, bed, fade(AirportReclamation.landingRadius, 840, apron)))
        }
        // Preserve the open strait around the island, even where a shoal
        // would otherwise join the apron to the mainland.
        let ring = fade(AirportReclamation.outerSlope, 345, edge)
        let channel = z > bounds.y ? fade(425, 140, x) * fade(landing - 220, landing - 580, z) : 0
        let cut = max(ring, channel)
        guard cut > 0 else { return nil }
        return Grade(bed: blend(bed, min(bed, Alignment.sea - 10), cut))
    }
}

extension AirportPlan {
    /// Keep later town landscaping off the graded mainland fork.
    func protectsLanding(_ p: Point) -> Bool {
        guard reclamation != nil else { return false }
        let middle = mainland + simd_normalize(mainland-center)*45
        let r = AirportReclamation.landingRadius
        return simd_distance_squared(p,middle) < r*r
    }

    /// Additional clearance for wall toes, the coast survey's interpolation
    /// footprint and bridge approaches. Keep the landside fork accessible.
    func reserves(_ p: Point, margin: Double) -> Bool {
        guard let project = reclamation else { return contains(p, margin: margin) }
        let q = local(p)
        let reach = AirportReclamation.shoreReach + 170 + margin
        let pad = abs(q.x) < reach.x && q.y > -reach.y && q.y < halfSize.y + 170 + margin
        let span = abs(q.x) < 45 + margin && q.y > halfSize.y &&
            q.y < halfSize.y + project.bridgeLength + min(margin, 50)
        return pad || span
    }
}
