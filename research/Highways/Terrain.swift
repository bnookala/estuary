// Standalone study exporter. Only terrain and water enter the downstream planner.
import Foundation
import simd
#if TERRAIN_MODULE
@testable import EstuaryKit
#endif

@main
enum TerrainExport {
    private static let columns = 168, rows = 112, pitch = 250.0

    struct Survey: Encodable {
        let seed: UInt32
        let east, south: Double
        var height = [Double]()
        var marine = [UInt8]()
        var appeal = [Double]()
    }

    private static func fail(_ reason: String) -> Never {
        FileHandle.standardError.write(Data((reason + "\n").utf8))
        exit(1)
    }

    private static func survey(seed: UInt32, center: Point) -> Survey {
        let world = WorldGeography(seed: seed)
        var basins = [RegionIndex: Hydrology]()
        var output = Survey(seed: seed, east: center.x, south: center.y)
        let middle = Point(Double(columns - 1), Double(rows - 1)) * 0.5
        // Row zero faces north. Each sample belongs to its own Cruise tile.
        // Use predevelopment drainage with no airport fill or town embankments.
        for y in 0..<rows {
            for x in 0..<columns {
                let p = center + (Point(Double(x), Double(y)) - middle) * pitch
                let tile = EstuaryCruise.index(p)
                if basins[tile] == nil { basins[tile] = Hydrology(seed: seed, around: p) }
                let land = world.sample(p)
                let water = basins[tile]!.sample(p, ground: land.level)
                let wet = water.surface != nil
                // Dry height above sea, or negative depth below local water for
                // a wet sample. This also marks lakes and streams above sea level.
                let z = water.bed - (water.surface ?? Alignment.sea)
                guard z.isFinite, land.suitability.isFinite else { fail("Invalid survey at \(p)") }
                let rounded = (z * 100).rounded() / 100
                output.height.append(wet ? min(-0.01, rounded) : max(0.01, rounded))
                output.marine.append(wet && (water.kind == .ocean || water.kind == .estuary) ? 1 : 0)
                let appeal = (min(1, max(0, land.suitability)) * 10000).rounded() / 10000
                output.appeal.append(wet ? 0 : appeal)
            }
        }
        return output
    }

    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        let usage = "Usage: research/Highways/terrain.sh SEED [EAST_METRES SOUTH_METRES]"
        guard args.count == 1 || args.count == 3, let seed = UInt32(args[0]) else { fail(usage) }
        let center: Point
        if args.count == 3 {
            guard let east = Double(args[1]), let south = Double(args[2]),
                  east.isFinite, south.isFinite, abs(east) <= 1e12 - Double(columns) * pitch / 2,
                  abs(south) <= 1e12 - Double(rows) * pitch / 2 else { fail(usage) }
            center = Point(east, south)
        } else {
            // Select a reproducible survey window only. No settlement, town
            // template, transport network or other plan is exported.
            center = SettlementAtlas(seed: seed, around: .zero).center
        }
        let output = survey(seed: seed, center: center)
        let file = ".native/highways/terrain-\(seed).json"
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        do {
            try encoder.encode(output).write(to: URL(fileURLWithPath: file), options: .atomic)
            print(file)
        } catch {
            fail("Cannot write \(file): \(error)")
        }
    }
}
