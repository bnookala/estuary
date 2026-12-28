import Foundation
import simd

/// One world-aligned flight surface. Generation does not retain the planner,
/// drainage survey, mesh indices or any geometry from the street-level scene.
struct FlightTerrain {
    struct Node: Equatable {
        var height: Float
        var land: SIMD4<UInt8> // Moisture, aridity, snow, bank (base uses sea coverage)
        var city: SIMD4<UInt8> // Occupancy, employment, corridor, cultivation
    }

    let nodes: [Node]
    let water: [UInt8]

    init(seed: UInt32, origin: Point, pitch: Int) {
        precondition(pitch == 128 || pitch == 256 || pitch == 512)
        let world = WorldGeography(seed: seed)
        let metro = MetroScale(seed: seed, around: origin, procedural: true)
        let basins = pitch == 512 ? nil : Hydrology(seed: seed, around: origin)
        let width = Int(CruiseColumn.width)
        let side = width / pitch + 1
        let step = basins == nil ? pitch : pitch / 2
        let samples = width / step + 1
        let towns = (metro.atlas?.towns(around: origin, basins: basins) ?? []).map { town in
            // Keep each town's influence inside its owner's square. Neighbours
            // agree at shared nodes without needing one another's town surveys.
            let offset = simd_abs(town.location - origin)
            let margin = CruiseColumn.width / 2 - max(offset.x, offset.y)
            return (town.location, min(margin, max(720, sqrt(Double(town.population)) * 18)))
        }
        func byte(_ f: Double) -> UInt8 { UInt8((255 * min(1, max(0, f))).rounded()) }
        var vertices = [Node]()
        vertices.reserveCapacity(side * side)
        // Wet samples are binary. Store them row-major with no row padding,
        // least significant bit first. 513² samples take 32,897 bytes.
        var mask = [UInt8](repeating: 0, count: basins == nil ? 0 : (samples * samples + 7) / 8)
        for y in 0..<samples {
            for x in 0..<samples {
                let p = origin + Point(Double(x * step - width / 2), Double(y * step - width / 2))
                let land = world.sample(p)
                let bed, level, bank, shore: Double
                if let basins {
                    let w = basins.sample(p, ground: land.level)
                    if w.surface != nil {
                        let i = y * samples + x
                        mask[i >> 3] |= 1 << (i & 7)
                    }
                    // The mesh is every other water sample along both axes.
                    if (x | y) & 1 != 0 { continue }
                    bed = w.bed
                    level = w.surface ?? w.bed
                    bank = w.bank
                    shore = w.bank
                } else {
                    bed = land.level
                    level = max(Alignment.sea, bed)
                    bank = 0
                    shore = bed < Alignment.sea ? 1 : 0
                }
                let m = metro.sample(p, elevation: bed)
                var density = m.density
                for (center, reach) in towns {
                    density = max(density, 0.82 * fade(reach, 0, simd_distance(p, center)))
                }
                let moisture = land.moisture + 0.16 * land.river + 0.38 * bank
                let farm = fade(0.22, 0.72, land.fertility) * (1 - max(land.river, bank))
                vertices.append(Node(height: Float(level),
                    land: SIMD4(byte(moisture), byte(land.arid), byte(land.snow), byte(shore)),
                    city: SIMD4(byte(density), byte(m.jobs), byte(m.corridor), byte(farm))))
            }
        }
        nodes = vertices
        water = mask
    }
}
