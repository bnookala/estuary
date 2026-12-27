import Foundation
import simd

/// Use the fitted network statistics as priors. The local terrain envelope,
/// fixed station exits and the inter-city gates still constrain each survey.
struct StreetPattern {
    let site, reference: String
    let spacing, bend, retain, turn, elongation, squareCorner, offset: Double
    init(
        _ site: String, _ reference: String, _ spacing: Double, _ bend: Double, _ retain: Double,
        _ turn: Double, _ elongation: Double, _ squareCorner: Double, _ offset: Double
    ) {
        self.site = site
        self.reference = reference
        self.spacing = spacing
        self.bend = bend
        self.retain = retain
        self.turn = turn
        self.elongation = elongation
        self.squareCorner = squareCorner
        self.offset = offset
    }
    static func choose(_ site: Directory.Stop, _ seed: UInt32) -> StreetPattern {
        let options = fitted.filter { $0.site == site.name }
        guard !options.isEmpty else { return .init(site.name, "Pasture", 1, 0.94, -0.09, 0.09, 1, 0.23, 0.24) }
        return options[Int((seed &* 2_654_435_761) ^ UInt32(site.i * 7177)) % options.count]
    }
    // Preserve the existing regional connections at the four gates.
    func gateOffset(_ base: Point, _ v: Point, _ phase: Double, _ half: Point, _ family: String) -> Point {
        let x = base.x
        let z = base.y
        if family == "station_chain" && z == 0 { return base }
        let zone = fade(-half.x * 0.48, half.x * 0.55, x)
        let theta = turn * (zone - 0.34)
        let xShift = 24 * sin(x / 177 + phase) + 14 * sin(x / 81 - 0.8 * phase)
        let zShift = 18 * sin(z / 167 - phase) + 9 * cos(z / 87 + phase)
        let rim = max(abs(x / half.x), abs(z / half.y))
        let gain = (0.71 + 0.25 * bend) * fade(1.24, 0.64, rim)
        let hinge = family == "station_chain" ? fade(0, 260, abs(z)) : 1
        let move = Point(xShift + theta * z, zShift - theta * x * 0.59)
        let result = base + (v - base) * min(1.05, 0.36 + 0.62 * bend) + move * (gain * hinge)
        return result
    }
}
// Let two older subdivisions meet at offset T junctions. The higher
// tier street stays in place and one local approach is realigned.
func staggered(_ input: [RoadEdge], _ fraction: Double, _ center: Point, _ seed: UInt32) -> [RoadEdge] {
    if fraction <= 0 { return input }
    var adj = [Point: [Int]]()
    var order = [Point]()
    for (i, e) in input.enumerated() {
        for p in [e.a, e.b] {
            if adj[p] == nil { order.append(p) }
            adj[p, default: []].append(i)
        }
    }
    var out = input
    var locked = Set<Int>()
    func other(_ e: RoadEdge, _ p: Point) -> Point { e.a == p ? e.b : e.a }
    for p in order {
        let incident = adj[p]!
        if incident.count != 4 { continue }
        let q = p - center
        // A deterministic district preference. The junction identity
        // breaks ties without consuming the mesh generator's RNG.
        let key = planKey(q,seed)
        let block = Point(floor(q.x/325),floor(q.y/270))
        let rank = (0.78*Double(key) + 0.22*Double(planKey(block,seed))) / 4_294_967_296
        if rank >= fraction { continue }
        let aims = incident.map { other(input[$0], p) - p }
        var choice: (Int, Int, Double)?
        for i in 0..<4 where input[incident[i]].form.tier == .local && !locked.contains(incident[i]) {
            let leg = aims[i]
            if simd_length(leg) < 40 { continue }
            for j in 0..<4 where i != j && !locked.contains(incident[j]) {
                let spine = aims[j]
                let dir = simd_normalize(spine)
                if simd_length(spine) < 63 || input[incident[j]].form.tier.rawValue > 1 { continue }
                if !aims.contains(where: { simd_dot(simd_normalize($0), dir) < -0.88 }) { continue }
                let angle = simd_dot(simd_normalize(leg), dir)
                if abs(angle) > 0.38 { continue }
                let score = Double(input[incident[j]].form.tier.rawValue) + angle + 0.15 * dir.x + 0.09 * dir.y
                if choice == nil || score > choice!.2 { choice = (i, j, score) }
            }
        }
        guard let (i, j, _) = choice else { continue }
        let a = incident[i]
        let b = incident[j]
        let x = other(input[a], p)
        let y = other(input[b], p)
        let separation = 22 + Double((key >> 7) % 23)
        let u = p + simd_normalize(y - p) * min(separation, 0.4 * simd_distance(y, p), 0.46 * simd_distance(x, p))
        if simd_distance(u, p) < 21 { continue }
        out[a] = RoadEdge(a: x, b: u, form: input[a].form)
        out[b] = RoadEdge(a: p, b: u, form: input[b].form)
        out.append(RoadEdge(a: u, b: y, form: input[b].form))
        locked.insert(a)
        locked.insert(b)
    }
    return out
}

// Check unsplit crossings on generated candidates, using a sweep on x.
func validGeometry(_ edges: [RoadEdge], site: Directory.Stop) -> Bool {
    let sorted = edges.sorted { min($0.a.x, $0.b.x) < min($1.a.x, $1.b.x) }
    func side(_ e: RoadEdge, _ p: Point) -> Double {
        let u = e.b - e.a
        let v = p - e.a
        return u.x * v.y - u.y * v.x
    }
    for (i, e) in sorted.enumerated() {
        let d = simd_distance(e.a, e.b)
        if d < 0.1 || abs(site.elevation(e.a) - site.elevation(e.b)) > Alignment.road.grade * d + 1e-6 { return false }
        for f in sorted[(i + 1)...] {
            if min(f.a.x, f.b.x) > max(e.a.x, e.b.x) { break }
            if side(e, f.a) * side(e, f.b) < -1e-6 && side(f, e.a) * side(f, e.b) < -1e-6 { return false }
        }
    }
    return true
}

/// Lay out each street between its own bearings, instead of displacing an
/// entire row of intersections by the same curve. Corners keep the bearing
/// of a crossing street until that street reaches its own surveyed bend.
/// Alternating projections find a single point shared by both road axes.
func surveyBearings(_ targets: [Point], columns n: Int, rows m: Int,
                    seed: UInt32, formal: Bool, fixed: (Int,Int) -> Bool) -> [Point] {
    var points = targets
    var spans = [(start:Int, end:Int, step:Int, axis:Int)]()
    for axis in [0,1] {
        let stride = axis == 0 ? 1 : n+1
        let lines = axis == 0 ? m : n
        let length = axis == 0 ? n : m
        for line in 0...lines {
            let origin = axis == 0 ? line*(n+1) : line
            var start = 0
            while start<length {
                let mark = Point(Double(line),Double(start))
                let key = planKey(mark,seed ^ (axis == 1 ? 0xa347d982:0))
                var end = min(length,start + (formal ? 5:3) + Int(key % 5))
                if end==length-1 { end = length }
                for k in start+1...end {
                    let node = origin + k*stride
                    if fixed(node%(n+1),node/(n+1)) { end = k; break }
                }
                if end>start+1 {
                    spans.append((origin+start*stride,origin+end*stride,stride,axis))
                }
                start = end
            }
        }
    }
    for _ in 0..<8 {
        for (start,end,step,axis) in spans {
            let a = points[start], v = points[end]-a
            guard v[axis]>1 else { continue }
            for k in stride(from:start+step,to:end,by:step) {
                let t = min(1,max(0,(points[k][axis]-a[axis])/v[axis]))
                points[k][1-axis] = a[1-axis] + t*v[1-axis]
            }
        }
    }
    return points
}
