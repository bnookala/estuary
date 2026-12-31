// Research only. Compile alongside the kit as in tools/sweep-worlds.sh.
import Foundation
import simd

/// Two adjacent planning regions. Each graph edge is a pair of equal
/// border promises, not a drivable or access-controlled route.
struct PassSurvey {
    var eligible = 0, linked = 0, borders = 0, open = 0, isolated = 0
    var empty = 0, towns = 0, airports = 0, airportLinks = 0
    let east = RegionIndex(1, 0), south = RegionIndex(0, 1)

    mutating func inspect(_ seed: UInt32) {
        let a = SettlementAtlas(seed: seed, around: .zero)
        let b = SettlementAtlas(seed: seed, around: Point(MetroScale.span, 0))
        guard min(a.urbanWeight, b.urbanWeight) >= 0.4 else { return }
        eligible += 1
        var graph = [RegionIndex: [RegionIndex]]()
        var passes = [RegionIndex: WatershedRoutes]()
        func origin(_ k: RegionIndex) -> Point { Point(k) * CruiseColumn.width }
        for y in -2...2 {
            for x in -2...7 {
                let k = RegionIndex(x, y)
                let p = origin(k)
                let atlas = x < 3 ? a : b
                let routes = WatershedRoutes(seed: seed, tile: p, atlas: atlas)
                passes[k] = routes
                if atlas.towns(around: p).isEmpty { empty += 1 } else { towns += 1 }
                for d in [east, south] {
                    let other = k &- d
                    guard let neighbour = passes[other] else { continue }
                    borders += 1
                    let u = (d == east ? routes.west : routes.north).map { $0 + p }
                    let v = (d == east ? neighbour.east : neighbour.south).map { $0 + origin(other) }
                    precondition(u == v, "Mismatched border at \(seed) \(k)")
                    if u == nil { continue }
                    open += 1
                    graph[k, default: []].append(other)
                    graph[other, default: []].append(k)
                }
            }
        }
        func connected(_ start: RegionIndex, _ end: RegionIndex) -> Bool {
            var seen = Set<RegionIndex>()
            var pending = [start]
            while let k = pending.popLast() {
                if k == end { return true }
                if seen.insert(k).inserted { pending += graph[k] ?? [] }
            }
            return false
        }
        let x = EstuaryCruise.index(a.center)
        let y = EstuaryCruise.index(b.center)
        let path = connected(x, y)
        if path { linked += 1 }
        if graph[x] == nil || graph[y] == nil { isolated += 1 }
        for atlas in [a, b] where atlas.hasAirport {
            let k = EstuaryCruise.index(atlas.center)
            let f = EstuaryCruise.index(atlas.airport)
            if k == f { continue }
            airports += 1
            if connected(k, f) { airportLinks += 1 }
        }
        print("seed \(seed) • core tiles \(x.x),\(x.y) and \(y.x),\(y.y) • linked \(path)")
    }

    func report() {
        precondition(borders == 85 * eligible && empty + towns == 50 * eligible)
        print("Core pairs \(linked)/\(eligible) connected, \(isolated) with an isolated endpoint")
        print("Airport bids on another tile \(airportLinks)/\(airports) connected to core tile")
        print("Borders \(open)/\(borders) open • tiles \(empty) empty, \(towns) with towns")
    }
}

@main
enum HighwayStudy {
    static func main() throws {
        var survey = PassSurvey()
        for seed: UInt32 in 1...256 { survey.inspect(seed) }
        survey.report()
        var plot = CrossingPlot()
        for seed: UInt32 in [262, 129, 15, 123, 216] {
            fflush(stdout)
            try autoreleasepool { try inspectCity(seed: seed, plot: &plot) }
        }
        try plot.save()
    }
}

/// Parallel 8 km transects through a detailed CPU bake. Count projected
/// intersections only. No junctions or road geometry are added.
func inspectCity(seed: UInt32, plot: inout CrossingPlot) throws {
    let atlas = SettlementAtlas(seed: seed, around: .zero)
    let k = EstuaryCruise.index(atlas.center)
    let url = URL(fileURLWithPath: "Native/Assets/Port.esk")
    let (assets, _) = try Directory.cruiseAssets(url: url, seed: seed)
    let bake = try CruiseBake(k.x, row: k.y, directory: assets)
    let tile = bake.column
    let center = atlas.center - tile.origin
    guard let streets = bake.directory.streetNetwork else { throw WorldError.invalidScene }
    precondition(bake.validation.isValid && tile.metro.urbanWeight == 1)
    precondition(max(abs(center.x), abs(center.y)) + 4200 < CruiseColumn.width / 2)
    print("City \(seed), \(tile.metro.reference) • tile \(k.x),\(k.y) • core \(center)")
    print(
        "\(bake.buildings) buildings, \(streets.edges.count) edges, \(bake.repairs.count) repairs • warnings \(bake.validation.warnings)"
    )
    plot.start(tile.metro.reference, seed: seed)
    for dy in [-3000.0, 0, 3000] {
        var hits = Set<Int>()
        for edge in streets.edges {
            let a = edge.a - center
            let b = edge.b - center
            guard min(a.y, b.y) <= dy, dy < max(a.y, b.y) else { continue }
            let x = a.x + (b.x - a.x) * ((dy - a.y) / (b.y - a.y))
            if abs(x) <= 4000 { hits.insert(Int((100 * x).rounded())) }
        }
        let xs = hits.sorted()
        let short = zip(xs, xs.dropFirst()).filter { $1 - $0 < 40000 }.count
        plot.add(dy, xs, short: short)
        print(
            "Offset \(Int(dy)) m • \(hits.count) street crossings, \(short) consecutive gaps under 400 m"
        )
    }
}

/// Each vertical mark represents an intersection in plan at its measured
/// position. The narrowest separations can merge visually at small sizes.
struct CrossingPlot {
    var rows = [String]()
    var y = 89
    var gaps = 0, close = 0, crossings = 0

    mutating func start(_ name: String, seed: UInt32) {
        rows.append(
            """
            <path d="M26 \(y-18)h1068" stroke="#d1d9d6"/>
            <text x="30" y="\(y+21)" font-weight="bold">\(name)</text>
            <text x="30" y="\(y+43)" class="small">Seed \(seed)</text>
            """)
    }

    mutating func add(_ dy: Double, _ xs: [Int], short: Int) {
        gaps += max(0, xs.count - 1)
        close += short
        crossings += xs.count
        let label = dy < 0 ? "3 km N" : dy > 0 ? "3 km S" : "Core"
        let color = dy == 0 ? "#b34324" : "#096d70"
        let ticks = xs.map { x -> String in
            let at = Int((Double(x) / 100.0 + 4000).rounded()) + 2640
            return "M\(at) 0v140"
        }.joined()
        rows.append(
            """
            <text x="240" y="\(y+5)" class="small" text-anchor="end">\(label)</text>
            <path d="M264 \(y)h800" stroke="#ced7d2"/>
            <path d="\(ticks)" transform="translate(0 \(y-7)) scale(.1)" stroke="\(color)" stroke-width="16"/>
            <text x="1094" y="\(y+5)" text-anchor="end">\(xs.count)</text>
            """)
        y += dy > 0 ? 49 : 22
    }

    func save() throws {
        print("\(crossings) intersections • \(close)/\(gaps) consecutive gaps under 400 m")
        let svg = """
            <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1120 \(y+15)" width="1120" height="\(y+15)">
            <title>Projected street crossings on 8 km east–west lines in fictional cities</title>
            <desc>Each mark is a road centreline crossing. Red rows pass through the regional job centre. Totals appear on the right.</desc>
            <rect width="1120" height="\(y+15)" fill="#f7f8f4"/>
            <style>text{font-size:15px;font-family:Helvetica,Arial,sans-serif;fill:#1a3536}.small{font-size:13px;fill:#456461}.head{font-size:21px;font-weight:bold}</style>
            <text x="30" y="34" class="head">How many streets would a highway cross?</text>
            <text x="30" y="57" class="small">EstuaryKit · Five city surveys</text>
            <text x="264" y="57" class="small">4 km west</text>
            <text x="664" y="57" class="small" text-anchor="middle">East–west midpoint</text>
            <text x="1064" y="57" class="small" text-anchor="end">4 km east</text>
            <path d="M664 73V\(y-34)" stroke="#afbbb5" stroke-dasharray="3 3"/>
            \(rows.joined(separator:"\n"))
            <text x="30" y="\(y-6)" class="small">Each mark is a road centreline crossing in plan. Rows show parallel lines through the job centre and 3 km north and south of it. Numbers at right count crossings.</text>
            </svg>
            """
        try svg.write(toFile: ".native/highways/Crossings.svg", atomically: true, encoding: .utf8)
    }
}
