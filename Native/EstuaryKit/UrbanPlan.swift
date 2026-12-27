import Foundation
import simd

/// The port's public streets and reserved uses come from the original asset.
/// Its ordinary property lines, access and buildings are generated in Swift.
struct PortPlan: Decodable {
    struct Street: Decodable {
        let a, b: Point
        let kind: String
        var edge: RoadEdge {
            RoadEdge(a: a, b: b, form: kind == "county" ? .farm : kind == "local" ? .street : .avenue)
        }
    }
    struct Block: Decodable {
        let roads: [Int]
        let zone, period: String
        let power: Double
    }
    let version: Int
    let seed: UInt32
    let hubs: [Point]
    let roads: [Street]
    let blocks: [Block]
}

// Stable spatial identities. Never use Swift's process-randomized Hasher to
// choose properties, and never take a layout draw to vary a mesh material.
func planKey(_ p: Point, _ seed: UInt32) -> UInt32 {
    var x = seed ^ (UInt32(truncatingIfNeeded: Int64((p.x * 100).rounded())) &* 0x9e37_79b1)
    x ^= UInt32(truncatingIfNeeded: Int64((p.y * 100).rounded())) &* 0x85eb_ca77
    x = (x ^ (x >> 16)) &* 0x7feb_352d
    x = (x ^ (x >> 15)) &* 0x846c_a68b
    return x ^ (x >> 16)
}

struct StreetFace {
    let sides: [RoadEdge]
    let indices: [Int]
    var center: Point { sides.reduce(.zero) { $0 + $1.a } / Double(sides.count) }
    var area: Double { sides.reduce(0) { $0 + ($1.a.x * $1.b.y - $1.b.x * $1.a.y) * 0.5 } }
}

/// Walk each directed edge exactly once. Keeping the road index on both
/// halves also lets the asset name a block without guessing its centroid.
struct StreetNetwork {
    let edges: [RoadEdge]
    private var outgoing = [Point: [Int]]()
    private var travel = [Point: Double]()
    private func start(_ i: Int) -> Point { i % 2 == 0 ? edges[i / 2].a : edges[i / 2].b }
    private func heading(_ i: Int) -> Double {
        let v = start(i ^ 1) - start(i)
        return atan2(v.y, v.x)
    }

    init(_ roads: [RoadEdge], hubs: [Point]) {
        edges = roads
        var nodes = [Point]()
        for i in 0..<(2 * edges.count) {
            let p = start(i)
            if outgoing[p] == nil { nodes.append(p) }
            outgoing[p, default: []].append(i)
        }
        for p in nodes {
            let ring = outgoing[p]!.sorted { heading($0) < heading($1) }
            outgoing[p] = ring
        }
        // Multi-source label correction on the actual network. A nearby
        // opposite bank is reachable only via an actual crossing.
        var queue = [Point]()
        for hub in hubs {
            if let p = nodes.min(by: { simd_distance_squared($0, hub) < simd_distance_squared($1, hub) }) {
                travel[p] = 0
                queue.append(p)
            }
        }
        var cursor = 0
        while cursor < queue.count {
            let p = queue[cursor]
            cursor += 1
            for i in outgoing[p]! {
                let q = start(i ^ 1)
                let t = travel[p]! + simd_distance(p, q)
                if t < (travel[q] ?? .infinity) {
                    travel[q] = t
                    queue.append(q)
                }
            }
        }
    }

    func distance(to p: Point, along e: RoadEdge) -> Double {
        min(
            (travel[e.a] ?? .infinity) + simd_distance(p, e.a),
            (travel[e.b] ?? .infinity) + simd_distance(p, e.b))
    }

    func faces(includeExterior: Bool = false) -> [StreetFace] {
        var used = [Bool](repeating: false, count: edges.count * 2)
        var result = [StreetFace]()
        for first in used.indices where !used[first] {
            var i = first
            var sides = [RoadEdge]()
            var ids = [Int]()
            repeat {
                used[i] = true
                let a = start(i)
                let b = start(i ^ 1)
                sides.append(RoadEdge(a: a, b: b, form: edges[i / 2].form))
                ids.append(i / 2)
                let ring = outgoing[b]!
                let j = ring.firstIndex(of: i ^ 1)!
                i = ring[(j + ring.count - 1) % ring.count]
            } while !used[i]
            let face = StreetFace(sides: sides, indices: ids)
            if i == first && sides.count >= 3 && (face.area > 75 || (includeExterior && face.area < -75)) {
                result.append(face)
            }
        }
        return result
    }
}

/// A fee-simple strip with its original frontage breaks, including those
/// that survive inside a later joined property. Relative to the surveyed
/// street, x is along the kerb and y points into the block.
struct Parcel {
    let id: PlanID
    var site: Int { id.site }
    let edge: RoadEdge
    let breaks: [Double]
    let front, rear, travel: Double
    let key: UInt32
    var axis: Point { simd_normalize(edge.b - edge.a) }
    var inward: Point { Point(-axis.y, axis.x) }
    var low: Double { breaks.first! }
    var high: Double { breaks.last! }
    var width: Double { high - low }
    var depth: Double { rear - front }
    var door: Point { edge.a + axis * ((low + high) * 0.5) }
    var corners: [Point] {
        let a = edge.a + axis * low
        let b = edge.a + axis * high
        return [a + inward * front, b + inward * front, b + inward * rear, a + inward * rear]
    }
}

/// Intersect the entire frontage strip with the first blocking segment,
/// including its road reservation. This works on concave walks and on
/// curves with short chords. A sliver stays open instead of receiving a
/// building whose centre fits but whose ends cross a street.
struct Frontage {
    let edge: RoadEdge
    let axis, normal: Point
    let length: Double
    init(_ e: RoadEdge) {
        edge = e
        length = simd_distance(e.a, e.b)
        axis = (e.b - e.a) / length
        normal = Point(-axis.y, axis.x)
    }
    func local(_ p: Point) -> Point {
        Point(simd_dot(p - edge.a, axis), simd_dot(p - edge.a, normal))
    }
    func available(
        _ left: Double, _ right: Double, _ limit: Double,
        _ face: StreetFace, _ claimed: [[Point]]
    ) -> Double {
        var end = limit
        func clip(_ a: Point, _ b: Point, _ reserve: Double) {
            let u = local(a)
            let v = local(b)
            let lo = left - reserve
            let hi = right + reserve
            if max(u.x, v.x) < lo || min(u.x, v.x) > hi || max(u.y, v.y) < 0 { return }
            let delta = v - u
            var l = 0.0
            var h = 1.0
            if abs(delta.x) > 0.00001 {
                let i = (lo - u.x) / delta.x
                let j = (hi - u.x) / delta.x
                l = max(0, min(i, j))
                h = min(1, max(i, j))
            }
            let a = u.y + delta.y * l
            let b = u.y + delta.y * h
            if max(a, b) > 0.001 { end = min(end, min(a, b) - reserve) }
        }
        for e in face.sides where e.a != edge.a || e.b != edge.b {
            clip(e.a, e.b, e.form.width * 0.5 + 2.25)
        }
        for q in claimed {
            for i in q.indices { clip(q[i], q[(i + 1) % q.count], 0.05) }
        }
        return end
    }
}

/// Logical address in a particular survey. Directed junctions distinguish
/// opposite sides of the same street. Use integer centimetres relative to
/// the town, so floating-origin shifts, mesh order and LoD are immaterial.
struct PlanID: Hashable {
    let version: UInt8 = 2
    let owner: UInt32
    let site: Int
    let street: SIMD4<Int32>
    let first, count: Int

    init(_ seed: UInt32, _ town: Directory.Stop, _ edge: RoadEdge, _ start: Int, _ span: Int) {
        owner = seed
        site = town.i
        func cm(_ p: Point) -> SIMD2<Int32> {
            let q = (p - town.center) * 100
            return SIMD2(Int32(q.x.rounded()), Int32(q.y.rounded()))
        }
        street = SIMD4(lowHalf: cm(edge.a), highHalf: cm(edge.b))
        first = start
        count = span
    }
    private init(_ original: PlanID, _ slot: Int) {
        owner = original.owner
        site = original.site
        street = original.street
        first = slot
        count = 1
    }
    var parents: [PlanID] {
        count > 1 ? (first..<(first + count)).map { PlanID(self, $0) } : []
    }
}

struct BuildingPlan {
    let lot: Parcel
    let fabric: Fabric
    let style: String
    let width, depth, setback, demand: Double
    var floors: Int
    var party = 0
    var history: FrontageHistory?
    var area: Double { width * depth }
    var front: Point { lot.door + lot.inward * (lot.front + setback) }
    var center: Point { front + lot.inward * (depth / 2) }

    mutating func addStationFloors(_ reach:Double,limit:Int) {
        guard reach>0, history?.retained != true, history?.mill != true,
              !["industry","school","gable","hip"].contains(style) else { return }
        let extra = Double(2+lot.key%4)*reach
        floors = min(limit,floors+Int(extra.rounded()))
    }

    /// Keep the inherited low-rise stock. Allocate additional floors by
    /// reachable demand, within a fixed floor-area allowance per land use.
    /// These are artistic density controls for the compressed flight scene.
    static func allocate(_ plans: inout [BuildingPlan], _ profile: SettlementProfile) {
        let groups = Dictionary(grouping: plans.indices) { i in
            switch plans[i].style {
            case "school", "industry": return 0
            case "shop", "office": return 1
            default: return 2
            }
        }
        for (kind, indices) in groups where kind != 0 {
            let base = indices.reduce(0.0) { $0 + plans[$1].area }
            let allowance = (kind == 1 ? 0.42 : 0.21) + pow(profile.intensity, 2) * (kind == 1 ? 4.8 : 2.65)
            var remaining = base * allowance
            let ranked = indices.sorted { plans[$0].demand > plans[$1].demand }
            for i in ranked where plans[i].floors > 3 {
                let area = plans[i].area
                let extra = min(plans[i].floors - 3, Int(remaining / area))
                plans[i].floors = 3 + extra
                remaining = max(0, remaining - area * Double(extra))
            }
        }
    }
}

/// A surveyor repeated the same frontage module for several titles. Wider
/// corner grants and a second sale along the same street break up the run.
/// Only the surplus over the minimum buildable width gets apportioned.
struct FrontageHistory {
    let run: UInt32
    let retained: Bool
    let mill: Bool
    let division: Double?
    var course: Int { 2 + Int((run >> 10) % 3) }
    var setback: Double { Double((run >> 5) % 12) * 0.12 }
    var finish: Int { Int(run % 4) }
    var roof: Int { Int((run >> 8) % 4) }

    static func grants(_ span: Double, margin: Double, pitch: Double, key: UInt32) -> [Double] {
        let count = max(1, min(Int(span / 8), Int((span / pitch).rounded())))
        var weights = [Double]()
        for i in 0..<count {
            let run = batch(i, key)
            let ordinary = 0.7 + Double(run % 80) * 0.01
            let corner = i == 0 || i == count-1
            weights.append(ordinary * (corner ? 1.38 : 1))
        }
        let unit = (span - Double(count) * 8) / weights.reduce(0,+)
        var x = margin
        var cuts = [x]
        for weight in weights.dropLast() {
            x += 8 + weight * unit
            cuts.append(x)
        }
        return cuts + [margin + span]
    }

    private static func batch(_ i: Int, _ key: UInt32) -> UInt32 {
        let length = 2 + Int(key % 4)
        return planKey(Point(Double(i / length), 1), key)
    }

    init(_ lot: Parcel, street: UInt32, fabric: Fabric, zone: String?) {
        run = Self.batch(lot.id.first, street)
        mill = zone == "mills"
        division = lot.breaks.count == 3 ? (lot.high + lot.low) / 2 - lot.breaks[1] : nil
        // Some individual properties are rebuilt, even on protected streets.
        let protected = zone == "market" || fabric == .market
        let share = protected ? 82 : zone == "centre" ? 25 : fabric == .extensionStreet ? 38 : 12
        retained = division == nil && (mill || Int((lot.key >> 10) % 100) < share)
    }
}
