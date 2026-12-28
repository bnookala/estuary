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
    /// Local island centre and offset to the mainland. Zero means natural coastline.
    let island: SIMD4<Float>
    /// Only the always resident parent carries the sub-grid coastline.
    let shoreline: FlightShoreline?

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
        let works: AirportEarthworks?
        if let project = metro.atlas?.reclamation, !towns.isEmpty,
           EstuaryCruise.index(metro.airport) == EstuaryCruise.index(origin) {
            works = AirportEarthworks(center: metro.airport - origin, yaw: metro.airportAngle, project: project)
            shoreline = pitch == 512 ? FlightShoreline(project:project) : nil
            let reach = AirportReclamation.halfSize.y + project.bridgeLength
            let center = metro.airport - origin
            island = SIMD4<Float>(Float(center.x), Float(center.y),
                                  Float(-sin(metro.airportAngle) * reach), Float(cos(metro.airportAngle) * reach))
        } else {
            works = nil
            island = .zero
            shoreline = nil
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
                let grade: AirportEarthworks.Grade?
                if let basins {
                    let w = basins.sample(p, ground: land.level)
                    grade = works?.grade(p - origin, bed: w.bed)
                    let surface = grade == nil ? w.surface : grade?.surface
                    if surface != nil {
                        let i = y * samples + x
                        mask[i >> 3] |= 1 << (i & 7)
                    }
                    // The mesh is every other water sample along both axes.
                    if (x | y) & 1 != 0 { continue }
                    bed = grade?.bed ?? w.bed
                    level = surface ?? bed
                    bank = grade == nil ? w.bank : 0
                    shore = bank
                } else {
                    grade = works?.grade(p - origin, bed: land.level)
                    bed = grade?.bed ?? land.level
                    level = max(Alignment.sea, bed)
                    bank = 0
                    shore = bed < Alignment.sea ? 1 : 0
                }
                if grade?.pad == true {
                    vertices.append(Node(height: Float(level),
                        land: SIMD4(byte(land.moisture), 0, 0, 0), city: .zero))
                    continue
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

/// An 8 m distance field for one reclaimed site. A single filtered read
/// replaces polygon traversal in the fragment shader. Reserve one byte per
/// sample and retain distances only inside the 256 m dredged fringe.
struct FlightShoreline {
    let width, height: Int
    let distance: [Int8]
    let transform: SIMD4<Float> // first sample x,z, inverse pitch, deck count
    let decks: [SIMD4<Float>] // centre x, half width, start z, end z
    let deckBounds: SIMD4<Float> // min x,z and max x,z

    /// Scan through integer texel centres. Pair intersections using
    /// half-open edges so a shared vertex is counted only once.
    static func scan(_ polygon: [Point], fill: (Int,Double,Double) -> Void) {
        guard let anchor = polygon.last else { return }
        let first = polygon.reduce(anchor,simd_min)
        let last = polygon.reduce(anchor,simd_max)
        var cuts = [Double]()
        for y in Int(ceil(first.y))..<Int(ceil(last.y)) {
            let z = Double(y)
            cuts.removeAll(keepingCapacity:true)
            var a = anchor
            for b in polygon {
                if (a.y>z) != (b.y>z) {
                    cuts.append(a.x+(z-a.y)*(b.x-a.x)/(b.y-a.y))
                }
                a = b
            }
            cuts.sort()
            for i in stride(from:1,to:cuts.count,by:2) { fill(y,cuts[i-1],cuts[i]) }
        }
    }

    init(project: AirportReclamation) {
        let shore = AirportShoreline(project:project,layout:project.layout)
        let start = AirportReclamation.halfSize.y
        decks = [SIMD4(0,22,Float(start),Float(start+project.bridgeLength))] +
            shore.crossings.map { SIMD4(Float($0.x),Float($0.width/2),Float($0.start),Float($0.end)) }
        var lo = SIMD2<Float>(repeating:.infinity), hi = -lo
        for deck in decks {
            lo = simd_min(lo,SIMD2(deck.x-deck.y,deck.z))
            hi = simd_max(hi,SIMD2(deck.x+deck.y,deck.w))
        }
        deckBounds = SIMD4(lo.x,lo.y,hi.x,hi.y)
        let pitch = 8.0, radius = 32.0
        let points = shore.contours.flatMap { $0 }
        let first = (points.reduce(points[0],simd_min) / pitch).rounded(.down) - radius
        let last = (points.reduce(points[0],simd_max) / pitch).rounded(.up) + radius
        width = Int(last.x-first.x)+1
        height = Int(last.y-first.y)+1
        transform = SIMD4(Float(first.x*pitch),Float(first.y*pitch),Float(1/pitch),Float(decks.count))

        // Rasterize in texel coordinates. Compute the sign by sorted scanline
        // cuts through all the disjoint contours. Only visit the neighbourhood
        // of each segment when measuring distance to the retaining wall.
        var nearest = [Double](repeating:radius*radius,count:width*height)
        let polygons = shore.contours.map { polygon in polygon.map { $0 / pitch - first } }
        for polygon in polygons {
            var a = polygon.last!
            for b in polygon {
                let v = b-a, length = simd_length_squared(v)
                defer { a = b }
                guard length > 0 else { continue }
                let lo = simd_min(a,b)-radius, hi = simd_max(a,b)+radius
                for y in Int(lo.y)...Int(hi.y) {
                    let z = Double(y)
                    for x in Int(lo.x)...Int(hi.x) {
                        let d = Point(Double(x),z)-a
                        let t = max(0,min(1,simd_dot(d,v)/length))
                        let i = y*width+x
                        nearest[i] = min(nearest[i],simd_length_squared(d-v*t))
                    }
                }
            }
        }
        var pixels = nearest.map { Int8((sqrt($0) * (127/radius)).rounded()) }
        let columns = width
        for polygon in polygons {
            Self.scan(polygon) { row, left, right in
                let offset = row*columns
                for x in Int(ceil(left))..<Int(ceil(right)) {
                    pixels[offset+x] = -pixels[offset+x]
                }
            }
        }
        distance = pixels
    }
}
