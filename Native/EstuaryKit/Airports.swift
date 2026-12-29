import Foundation
import simd

/// A serviced site in metres. The host grades the field and connects
/// the public entrance. Every strip, vehicle and gate shares this transform.
struct AirportPlan {
    enum Family: Int, CaseIterable {
        case piers, satellites, crescent, regional, rotunda, courtyard, necklace
        case radialCore, fanCore, midfieldCore, boulevard, delta, orchard, starfish, terraces
        var hasCore: Bool { self == .radialCore || self == .fanCore || self == .midfieldCore || self == .boulevard || self == .terraces }
        var isBranch: Bool { self == .delta || self == .orchard || self == .starfish }
        var largeSite: Bool { isRing || hasCore || isBranch }
        var isRing: Bool { self == .rotunda || self == .courtyard || self == .necklace }
    }
    let center: Point
    let elevation, yaw: Double
    /// East-positive declination in radians. On the fictional map the
    /// north axis is magnetic north unless the host specifies otherwise.
    let magneticVariation: Double
    let seed: UInt32
    let family: Family
    let crossing: CrossingLayout?
    let reclamation: AirportReclamation?
    let shoreline: AirportShoreline?
    let halfSize: Point
    private let axis, normal: Point

    init(center: Point, elevation: Double, yaw: Double, seed: UInt32, family: Family? = nil, crossing: CrossingLayout? = nil, reclamation: AirportReclamation? = nil, magneticVariation: Double = 0) {
        self.center = center
        self.elevation = elevation
        self.yaw = yaw
        self.magneticVariation = magneticVariation
        self.seed = seed
        self.family = family ?? Family.allCases[Int(seed % UInt32(Family.allCases.count))]
        self.crossing = self.family.largeSite ? crossing : nil
        self.reclamation = reclamation
        shoreline = reclamation.map { AirportShoreline(project:$0,layout:crossing ?? $0.layout) }
        // Keep the runway setback when the third parallel moves north
        // to make room for a second lane between satellite halls.
        halfSize = self.family.largeSite ? Point(2700,2100) : Point(2350,self.family == .satellites ? 1276:1190)
        axis = Point(cos(yaw), sin(yaw))
        normal = Point(-axis.y, axis.x)
    }

    var mainland: Point { world(Point(0,halfSize.y+(reclamation?.bridgeLength ?? 0))) }
    var access: Point { world(Point(0, halfSize.y)) }
    func world(_ p: Point) -> Point { center + axis * p.x + normal * p.y }
    func local(_ p: Point) -> Point { Point(simd_dot(p - center, axis), simd_dot(p - center, normal)) }
    func contains(_ p: Point, margin: Double = 0) -> Bool {
        let q = local(p)
        if let shoreline {
            let bound = AirportReclamation.shoreReach + max(0,margin)
            if abs(q.x) > bound.x || abs(q.y) > bound.y { return false }
            return shoreline.signedDistance(q) <= margin
        }
        return abs(q.x) <= halfSize.x + margin && abs(q.y) <= halfSize.y + margin
    }

    /// The reference viewer uses the same static assembly as the flight.
    func model() -> SiteModel { Airfield(self).assemble().model }

    static func installMeshes(to bytes: inout Data, directory d: inout Directory) {
        installSignMeshes(to:&bytes,directory:&d)
        installShoreMeshes(to:&bytes,directory:&d)
        installRingMeshes(to:&bytes,directory:&d)
        installCrescent(to:&bytes,directory:&d)
        installCoreMeshes(to:&bytes,directory:&d)
        installTerraceMeshes(to:&bytes,directory:&d)
        installBranchMeshes(to:&bytes,directory:&d)
        guard d.meshes["airliner"] == nil else { return }
        let mesh = Airframe.build()
        d.meshes["airliner"] = .init(offset: bytes.store(mesh), count: mesh.count / 7)
    }
    func emit(to bytes: inout Data, directory d: inout Directory, hostAirportTraffic: Bool = false) {
        Airfield(self).build(to: &bytes, directory: &d, hostAirportTraffic: hostAirportTraffic)
    }
}

/// Original 38 m transport. The nose points along +x. Slot zero accepts a
/// livery per instance. White aluminium, dark glass and tyres use shared kit
/// colours. Explicit normals keep all aircraft in a single instanced mesh.
private enum Airframe {
    typealias V = SIMD3<Float>
    static func build() -> [Float] {
        var data = [Float]()
        func tri(_ a: V, _ b: V, _ c: V, _ color: Float, _ outward: V) {
            let raw = simd_cross(b - a, c - a)
            guard simd_length_squared(raw) > 0.0000001 else { return }
            let n = simd_normalize(raw) * (simd_dot(raw, outward) < 0 ? -1 : 1)
            for p in [a, b, c] {
                data.append(contentsOf: [p.x, p.y, p.z, n.x, n.y, n.z, color])
            }
        }
        func quad(_ a: V, _ b: V, _ c: V, _ d: V, _ color: Float, _ outward: V) {
            tri(a, b, c, color, outward)
            tri(a, c, d, color, outward)
        }
        func tube(_ stations: [(Float, Float, Float)], _ z: Float, _ count: Int, _ color: Float, _ body: Bool = false) {
            for (k, pair) in zip(stations, stations.dropFirst()).enumerated() {
                let (a, b) = pair
                for j in 0..<count {
                    let u = 2 * Float.pi * Float(j) / Float(count)
                    let v = 2 * Float.pi * Float(j + 1) / Float(count)
                    func point(_ s: (Float, Float, Float), _ t: Float) -> V {
                        V(s.0, s.1 + cos(t) * s.2, z + sin(t) * s.2)
                    }
                    let sign: Float = b.2 < a.2 ? 1 : -1
                    let n = V(b.0 == a.0 ? sign : 0, cos((u + v) / 2), sin((u + v) / 2))
                    let shade: Float =
                        body
                        ? (k < 2 ? 0 : k == 6 && [1, 2, 13, 14].contains(j) ? 11 : color)
                        : (k == 0 || k == stations.count - 2 ? 1 : color)
                    quad(point(a, u), point(a, v), point(b, v), point(b, u), shade, n)
                }
            }
        }
        tube(
            [
                (-19, 4.95, 0.05), (-17, 4.8, 0.63), (-12, 4.27, 1.64), (-8, 4.05, 1.96),
                (10, 4.05, 1.96), (14, 4.05, 1.90), (15.6, 3.94, 1.66), (17.4, 3.61, 1.03),
                (18.4, 3.51, 0.55), (18.85, 3.47, 0.03),
            ], 0, 16, 2, true)
        for s: Float in [-1, 1] {
            func wing(_ a: V, _ b: V, _ c: V, _ d: V, _ h: Float, _ color: Float) {
                let up = V(0, h, 0)
                quad(a + up, b + up, c + up, d + up, color, up)
                quad(a, b, c, d, color, -up)
                quad(a, a + up, b + up, b, color, V(1, 0, 0))
                quad(c, c + up, d + up, d, 10, V(-1, 0, 0))
            }
            wing(V(4, 2.34, s), V(-4.2, 3.56, s * 17.65), V(-5.75, 3.56, s * 17.65), V(-4.4, 2.34, s), 0.32, 2)
            wing(
                V(-11.6, 4.55, s * 0.45), V(-16.3, 5.3, s * 6.82), V(-18.1, 5.3, s * 6.82), V(-15.8, 4.55, s * 0.45),
                0.24, 2)
            quad(
                V(-4.2, 3.56, s * 17.65), V(-4.9, 5.44, s * 17.98), V(-5.97, 5.44, s * 17.98),
                V(-5.75, 3.56, s * 17.65), 0, V(0, 0, s))
            quad(
                V(-10.8, 5.35, s * 0.23), V(-16.1, 11.77, s * 0.09), V(-18.5, 11.77, s * 0.09),
                V(-17.3, 5.16, s * 0.23), 0, V(0, 0, s))
            quad(
                V(-13.7, 8.72, s * 0.24), V(-14.9, 10.16, s * 0.24), V(-18.22, 10.16, s * 0.24), V(-18, 8.72, s * 0.24),
                2, V(0, 0, s))
            tube(
                [(-0.9, 2, 0), (-0.9, 2, 0.71), (0.33, 2, 1.08), (2.86, 2, 1.15), (3.34, 2, 1.03), (3.34, 2, 0)],
                s * 5.8, 10, 0)
            for k in -11...14 {
                let p = V(Float(k) * 0.89, 4.28, s * 1.97)
                let dx = V(0.43, 0, 0)
                let dy = V(0, 0.46, 0)
                quad(p, p + dx, p + dx + dy, p + dy, 3, V(0, 0, s))
            }
            for x: Float in [-1.9, 13.1] {
                let p = V(x, 0, s * (x > 0 ? 0.25 : 2.69))
                let dx = V(0.56, 0, 0)
                let dy = V(0, 2.83, 0)
                quad(p, p + dx, p + dx + dy, p + dy, 1, V(0, 0, s))
                let dz = V(0, 0, 0.5)
                quad(p, p + dz, p + dz + dy, p + dy, 1, V(1, 0, 0))
            }
        }
        return data
    }
}

final class Airfield {
    let plan: AirportPlan
    private var state: UInt32
    var model: SiteModel
    let layout: AirportPlan.Layout
    // Solid fixtures use their own mesh. Directional runway and taxiway
    // lenses retain the separate optical modes in AirportLights.swift.
    private let airfieldLight = 71
    let white = 0xf2f1e3, yellow = 0xffc548, asphalt = 0x44494a, slab = 0x999993
    let glass = 0x417887, metal = 0xbfc7c9, roof = 0xe0e2dc
    let liveries = [0x164458, 0xa13736, 0x2864ae, 0xcf6724, 0x2e9692, 0x723774, 0x326183]

    init(_ plan: AirportPlan) {
        self.plan = plan
        layout = plan.layout
        model = SiteModel(width:plan.halfSize.x*2,depth:plan.halfSize.y*2,seed:plan.seed)
        state = plan.seed ^ 0x2eb3_bd4f
    }
    func bits(_ n: Int) -> Int {
        state = state &* 1_664_525 &+ 1_013_904_223
        return Int((state >> 8) % UInt32(n))
    }
    func part(
        _ mesh: String, _ p: Point, _ y: Double, _ w: Double, _ h: Double, _ d: Double,
        _ tint: Int, _ angle: Double = 0, _ kind: Int = 0, _ level: Int = 0
    ) {
        model.part(mesh,p.x,p.y,y,w,h,d,tint,kind,level,angle)
    }
    func pad(
        _ p: Point, _ w: Double, _ d: Double, _ tint: Int, _ y: Double,
        _ angle: Double = 0, _ kind: Int = 6, _ level: Int = 0
    ) {
        part("surface", p, y, w, 1, d, tint, angle, kind, level)
    }
    func box(
        _ p: Point, _ y: Double, _ w: Double, _ h: Double, _ d: Double, _ tint: Int,
        _ angle: Double = 0, _ kind: Int = 0, _ level: Int = 0
    ) {
        part("block", p, y, w, h, d, tint, angle, kind, level)
    }
    func line(_ a: Point, _ b: Point, _ width: Double, _ tint: Int, _ y: Double, _ level: Int = 0,
              oneWay:Bool = false) {
        let v = b - a
        let mid = (a+b)/2
        model.part("surface",mid.x,mid.y,y,simd_length(v)+0.1,1,width,tint,6,level,atan2(v.y,v.x),oneWay:oneWay)
    }
    func pavement(_ path: [Point], _ width: Double = 25, _ y: Double = 0.3, _ tint: Int = 0x626564,
                  oneWay:Bool = false) {
        for (a, b) in zip(path, path.dropFirst()) {
            // Overlap a short chord at every bend. A cylinder here would
            // stretch its cap normals into dark triangles at cruise altitude.
            let v = simd_normalize(b - a) * 2
            line(a - v, b + v, width + 6, 0x898984, y - 0.05)
            line(a - v, b + v, width, tint, y)
            line(a, b, 1.55, yellow, y + 0.09, oneWay:oneWay)
        }
    }
    func arc(_ a: Point, _ b: Point, _ c: Point, _ steps: Int = 10) -> [Point] {
        (0...steps).map { i in
            let t = Double(i) / Double(steps)
            let u = 1 - t
            return a * (u * u) + b * (2 * u * t) + c * (t * t)
        }
    }

    private func runways() {
        let strips = plan.runways
        for strip in strips {
            // Work in station coordinates. Rotate the entire assembly,
            // including signage, lights and exits, about its own centre.
            let first = model.parts.count
            let x = strip.x
            let z = strip.z
            let length = strip.length
            let width = strip.width
            let taxi = strip.taxi
            // Split grading shoulders, pavement, worn touchdown strips and
            // markings into separate layers. Taxi links stop at the runway.
            let start = strip.start + 80
            let end = strip.end - 80
            pad(Point(x, z), length + 280, width + 114, 0x93925c, 0.14, 0, 4)
            pad(Point(x, z), length + 222, width + 24, 0x707070, 0.21)
            let taxiways = model.parts.count
            // End the parallel at the tangent of each threshold curve.
            // A staggered short runway may also need to reach the north–
            // south collector before it turns onto the runway.
            let turn = 46.0
            let collector = plan.family == .regional ? 1010.0:1225
            let firstTangent = plan.family.largeSite ? start+turn:min(start+turn,-collector)
            let lastTangent = plan.family.largeSite ? end-turn:max(end-turn,collector)
            if (plan.family.largeSite || plan.family == .piers) && !strip.isCrosswind && strip.suffix == "R" {
                // Opposite the eastbound apron collector. Leave both ends
                // reversible for runway changes and threshold access.
                let west = Point(AirportShoreline.taxiways[0],taxi)
                let east = Point(AirportShoreline.taxiways[2],taxi)
                pavement([Point(firstTangent,taxi),west])
                pavement([east,west],oneWay:true)
                pavement([east,Point(lastTangent,taxi)])
            } else {
                pavement([Point(firstTangent,taxi),Point(lastTangent,taxi)])
            }
            // Short yellow dashes distinguish the paved taxiway shoulders
            // from the white strip edges, including on the third runway.
            for sign in [-1.0,1] {
                let edge = taxi + sign * 11.5
                for x0 in stride(from:firstTangent+12,to:lastTangent-26,by:60) {
                    line(Point(x0,edge),Point(x0+26,edge),0.65,0xe4bb62,0.38,1)
                }
            }
            let ports = strip.exits - 1
            for i in 0...ports {
                let f = Double(i) / Double(ports)
                let u = blend(start, end, f)
                // The straight spans the 75 m stop bar and the main axle
                // of a waiting widebody. Start the circular bend at 127 m.
                let tangent = taxi-turn
                pavement([Point(u,z), Point(u,tangent)])
                for sign in [-1.0, 1] where (sign > 0 || i > 0) && (sign < 0 || i < ports) {
                    let curve = (0...12).map { step -> Point in
                        let angle = Double(step)*Double.pi/24
                        return Point(u+sign*turn*(1-cos(angle)),tangent+turn*sin(angle))
                    }
                    pavement(curve)
                    // Flare the inside edge for a 43 m line-up turn. This
                    // is paved shoulder, with no second routable centreline.
                    let lip = Point(u+sign*22,z+width/2-4)
                    let join = Point(u,z+52)
                    line(lip,join,25,0x898984,0.25)
                    line(lip,join,20,0x626564,0.30)
                }
                if strip.rapidExits > 0 && (i == ports/2 || i == ports/2 + 1) {
                    let dir = i == ports/2 ? 1.0 : -1.0
                    let a = Point(u - dir * 323, z)
                    pavement([a] + arc(Point(u - dir * 86, taxi - 18), Point(u - dir * 53, taxi), Point(u, taxi)))
                }
            }
            let markings = model.parts.count
            pad(Point(x, z), length, width, asphalt, 0.48)
            for side in [-1.0, 1] {
                pad(Point(x, z + side * (width / 2 - 1.45)), length, 1.66, white, 0.56)
            }
            for j in stride(from: strip.start + 175, to: strip.end - 175, by: 60) {
                pad(Point(j, z), 29, 1.72, white, 0.57)
            }
            for s in [-1.0, 1] {
                let threshold = x - s * length / 2
                for side in [-1.0, 1] {
                    for i in 0..<6 {
                        pad(
                            Point(threshold + s * 30, z + side * width * (0.069 + 0.066 * Double(i))), 40,
                            width * 0.037, white, 0.57)
                    }
                    for i in 1...4 {
                        let d = Double(i) * 151
                        let y = z + side * width * 0.258
                        pad(Point(threshold + s * d, y), i == 2 ? 52 : 24, i == 2 ? 6.5 : 3.3, white, 0.57)
                    }
                    pad(Point(threshold + s * 389, z + side * 4.9), 624, 3.8, 0x383e3f, 0.51)
                    for i in 0..<4 {
                        pad(
                            Point(threshold - s * (18 + Double(i) * 23), z + side * width * 0.17), width * 0.4, 1.9,
                            yellow, 0.41, -s * side * 0.78)
                    }
                }
                paintRunway(strip,reverse:s<0)
            }
            if plan.family.largeSite {
                model.placeRunway(strip, from:first, taxiways:taxiways, markings:markings, strips:strips)
            }
        }
        if plan.family.largeSite {
            let links = model.parts.count
            crossingTaxiways(strips)
            model.trimTaxiways(from:links, strips:strips)
            return
        }
        let last = strips.last!
        for i in [-1.0, 1] {
            let u = i * (plan.family == .regional ? 1010 : 1225)
            let feeder = i > 0 ? 36.0 : 25
            if strips.count > 1 {
                pavement([Point(u, strips[0].taxi), Point(u, last.taxi)], feeder)
            } else {
                pavement([Point(u, last.taxi), Point(u, -251)], feeder)
            }
            let junction = strips.count == 1 ? -251:last.taxi
            pavement([Point(i * 1225, 116), Point(i * 1225, junction)], feeder,oneWay:i>0)
            // Curved lead-ins between the runway parallels and the two
            // freight spines. Round the entrance to each passenger apron.
            let axes = strips.count == 1 ? [last.taxi, junction] : strips.map(\.taxi)
            for (j,z) in axes.enumerated() {
                let x = strips.count == 1 && j == 0 ? u : i * 1225
                pavement(arc(Point(x-i*79,z),Point(x,z),Point(x,z+67)), feeder)
                if j > 0 { pavement(arc(Point(x-i*79,z),Point(x,z),Point(x,z-67)), feeder) }
                let regional = plan.family == .regional
                // Keep the direct bend when there is room. An unnecessary
                // S-curve diverts traffic from the opposite concourse
                // before it is aligned with the runway hold.
                let limit = regional && i > 0 ? 145.0 : plan.family == .piers ? 110 : 124
                if j < strips.count && (regional || i > 0) &&
                    (1..<limit).contains(i < 0 ? x-(strips[j].start+80) : strips[j].end-80-x) {
                    // Staggered short runways can leave less than a full
                    // turn between the feeder and the threshold fillet.
                    heavyThresholdLink(Point(x,z+104),strips[j])
                }
                if i > 0 && j < strips.count && strips[j].end-x >= 204 {
                    pavement(arc(Point(x+78,z),Point(x,z),Point(x,z+78)),feeder)
                    if j > 0 { pavement(arc(Point(x+78,z),Point(x,z),Point(x,z-78)),feeder) }
                }
                if i > 0 && j > 0 && plan.family == .regional {
                    // The regional strip ends before the cargo spine. Swing
                    // through the 215 m dogleg on the runway side.
                    pavement(arc(Point(u+78,z),Point(u,z),Point(u,z-78)),feeder)
                }
            }
            let neck = i * (plan.family == .regional ? 402.0:922.0)
            for side in [-1.0,1] {
                pavement(arc(Point(neck+side*61,junction),Point(neck,junction),Point(neck,junction+58)))
            }
        }
        if strips.count == 1 {
            let end = plan.family == .regional ? 402.0:680
            pavement([Point(-1225,-251),Point(-end,-251)])
            pavement([Point(end,-251),Point(-end,-251)],36,oneWay:true)
            pavement([Point(end,-251),Point(1225,-251)])
            for u in (plan.family == .regional ? [0.0] : [-680.0, 0, 680]) { pavement([Point(u, last.taxi), Point(u, -251)]) }
            for s in [-1.0, 1] {
                pad(Point(s * 340, -462), 615, 342, 0x75854d, 0.12, 0, 4)
            }
        }
    }

    func mark(_ value: String, at p: Point, angle: Double, level: Double = 0.58) {
        let glyph: [Character: String] = [
            "0": "abcdef", "1": "bc", "2": "abdeg", "3": "abcdg",
            "4": "bcfg", "5": "acdfg", "6": "acdefg", "7": "abc", "8": "abcdefg", "9": "abcdfg", "L": "def",
            "R": "abefgh", "C": "adef",
        ]
        func point(_ x: Double, _ z: Double) -> Point {
            p + Point(cos(angle) * x - sin(angle) * z, sin(angle) * x + cos(angle) * z)
        }
        for (k, c) in value.enumerated() {
            let x = (Double(k) - Double(value.count - 1) / 2) * 14
            let corners = [
                point(x - 4.4, -13), point(x + 4.4, -13), point(x + 4.4, 0),
                point(x + 4.4, 13), point(x - 4.4, 13), point(x - 4.4, 0),
            ]
            for (i, ch) in "abcdef".enumerated() where glyph[c]!.contains(ch) {
                line(corners[i], corners[(i + 1) % 6], 2.75, white, level)
            }
            if glyph[c]!.contains("g") { line(corners[2], corners[5], 2.75, white, level) }
            if c == "R" { line(point(x - 2, 0), corners[3], 2.75, white, level) }
        }
    }

    func plane(_ p: Point, _ heading: Double, _ scale: Double) {
        part("airliner", p, 0.28, scale, scale, scale, liveries[bits(liveries.count)], heading)
    }

    // A gate is generated outwards from an exposed wall. Its bridge and
    // lead-in stripe use the same parked nose and fuselage dimensions.
    func gate(_ wall: Point, _ direction: Point, _ scale: Double, _ laneDistance: Double,
              heavy: Bool = false, satellite: Bool = false) {
        let tangent = Point(-direction.y, direction.x)
        let angle = atan2(direction.y, direction.x)
        let nose = wall + direction * (heavy ? 20:16)
        // Keep all widebody docks available for scheduled turns.
        if !heavy && bits(100) < 73 {
            let size = min(1.04,max(0.95,scale))
            plane(nose + direction * (18.85 * size), angle + .pi, size)
        }
        // Nose-relative L1 sill targets and service clearances are fixed by
        // the stand class, independently of the display aircraft's size.
        let dock = nose + direction * (heavy ? 6.76:5.04) + tangent * (heavy ? 2.88:1.92)
        let foot = wall + tangent * 10
        let delta = dock - foot
        let arm = model.parts.count
        box((foot + dock) / 2, heavy ? 4.93:3.345, simd_length(delta), 3.25, 3.45, metal, atan2(delta.y, delta.x))
        part("drum", dock, 0.28, 4.6, heavy ? 8.3:7.26, 4.6, 0x9caaaf)
        model.apronActors(from:arm)
        box(foot, 0.28, 5.4, heavy ? 8.5:7.25, 5.4, white)
        box(foot + direction*2.68, heavy ? 8.05:6.8, 0.44, 0.53, 3.85, 0xffedce, angle, airfieldLight, 1)
        line(nose, wall + direction * laneDistance, satellite ? 1.31 : heavy ? 1.32:1.3, yellow, 0.31)
        let bar = tangent * (heavy ? 7.0:4)
        line(nose - bar, nose + bar, 1.2, white, 0.32)
        for s in [-1.0, 1] {
            let q = nose + tangent * (plan.bayWidth(heavy:heavy,satellite:satellite) * s/2)
            line(q, q + direction * (heavy ? 81:48), 0.68, 0xb95035, 0.30, 1)
        }
        let equipment = model.parts.count
        let van = nose - tangent * (heavy ? 16:11)
        part("van", van, 0.26, 2.8, 2.9, 6, white, angle + 0.22, 0, 1)
        for j in 0..<(bits(4) + 1) {
            box(van - tangent * 5 + direction * Double(j * 3), 0.25, 2.25, 1.25, 1.73, 0xddc699, angle, 0, 1)
        }
        model.apronActors(from:equipment)
    }

    func hall(_ p: Point, _ width: Double, _ depth: Double, _ height: Double, _ yaw: Double = 0) {
        box(p, 0.2, width, height, depth, glass, yaw, 40)
        for j in [0.0, 0.47, 0.94] {
            box(p, 0.2 + j * height, width + 2.4, 1.4, depth + 2.4, metal, yaw)
        }
        box(p, height, width + 4, 1.2, depth + 4, roof, yaw)
        let along = Point(cos(yaw), sin(yaw))
        let bays = max(1, Int(width / 36))
        let length = width / Double(bays)
        for j in 0..<bays {
            let q = p + along * ((Double(j) - Double(bays - 1) / 2) * length)
            part("barrel", q, height + 1.1, length - 0.8, 3.9, depth * 0.91, roof, yaw)
            box(q, height + 4.6, length * 0.73, 1.1, depth * 0.18, glass, yaw)
        }
    }

    /// Lower galleries span the spaces between separately roofed halls.
    /// Keep the full width on the street face for the pedestrian bridges.
    func ticketHalls() {
        for (previous,next) in zip(layout.terminals,layout.terminals.dropFirst()) {
            let w = next.left - previous.right
            let x = (next.left + previous.right)/2
            hall(Point(x,449),w,35,12)
            pad(Point(x,400),w,60,0x839553,0.26,0,4)
            for i in -1...1 {
                part("elm",Point(x+Double(i)*14,404),0.3,10,11,10,0x55703b)
            }
        }
        for (index,t) in layout.terminals.enumerated() {
            let span = t.width
            checkInRoof(t,number:index+1)
            // Separated canopies identify the door groups from the kerb.
            let bays = max(2,Int(span / 85))
            let pitch = span / Double(bays)
            for j in 0..<bays {
                // Shorten the last bay under the lower regional bridge.
                let inset = plan.family == .regional && j == bays-1 ? 28.0 : 0
                let x = t.left + (Double(j) + 0.5) * pitch - inset/2
                let cover = pitch - inset - 5
                box(Point(x,468),0.24,pitch*0.47,6,4.4,0x22546a,0,40)
                box(Point(x,476),7,cover,1,24,metal)
                part("barrel",Point(x,476),8,cover,2.8,24,white)
                box(Point(x,488),7,cover,1.35,0.6,t.accent)
                for side in [-1.0,1] {
                    box(Point(x+side*(pitch/2-6-inset/2),481),0,1.4,7.1,1.4,metal,0,0,1)
                }
            }
        }
    }

    private func terminals() {
        if plan.family.isRing { ringTerminals(); return }
        if plan.family.isBranch { branchTerminals(); return }
        let terminal = plan.family
        let small = terminal == .regional
        let xSpan = small ? 450.0 : 970
        let join = terminal == .satellites ? 94.0 : 0.0
        pad(Point(0, 151 - join/2), 2 * xSpan, 590 + join, slab, 0.18)
        // Subtle variations in paving and repaired squares reduce the
        // apparent scale of the apron without adding texture assets.
        let count = Int(xSpan / 42)
        for j in -count...count {
            let x = Double(j) * 42
            line(Point(x, -140), Point(x, 443), 0.4, 0x727977, 0.205, 1)
            let row = (j * j + Int(plan.seed % 13)) % 13
            if j < count { pad(Point(x + 21, Double(row) * 42 - 119), 42, 42, j % 2 == 0 ? 0xa1a19b : 0x92938e, 0.19) }
        }
        for j in 0...13 {
            let v = Double(j) * 42 - 140
            line(Point(-xSpan, v), Point(xSpan, v), 0.4, 0x727977, 0.205, 1)
        }
        let width = layout.frontage
        let cross = small ? -43.0 : terminal == .satellites ? plan.runways.last!.taxi : -150
        let junction = plan.runways.count == 1 ? -251:plan.runways.last!.taxi
        pad(Point(0, 475), width, 20, 0x9b9d9c, 0.22)
        ticketHalls()
        switch terminal {
        case .rotunda,.courtyard,.necklace,.radialCore,.fanCore,.midfieldCore,.boulevard,.terraces,.delta,.orchard,.starfish: return
        case .piers, .regional:
            // Each inner court has a lane for each face and a crossover
            // behind the last stands. Leave the outside rows on their
            // existing lanes beside the remote apron.
            let inset = 50.0
            for (i,pier) in layout.piers.enumerated() {
                let x = pier.x, z = pier.tip
                finger(pier,local:small)
                for s in [-1.0, 1] {
                    let neighbor = i + (s < 0 ? -1 : 1)
                    let inner = layout.piers.indices.contains(neighbor)
                    let lane = inner ? (x + layout.piers[neighbor].x)/2 - s*inset : s*(small ? 331 : 722)
                    let end = inner ? 309.0 : AirportPlan.Pier.outerEnd
                    pavement([Point(lane,junction),Point(lane,cross)])
                    let south = Point(lane,end), north = Point(lane,cross)
                    let directed = inner
                    if directed && s < 0 {
                        line(south,north,1.5,yellow,0.39,oneWay:true)
                    } else {
                        line(north,south,1.5,yellow,0.39,oneWay:directed)
                    }
                    if inner && s > 0 {
                        // One continuous U with 28 m turns, tangent to the
                        // two gate rows. No separate sign in a lead-in.
                        let turn = [1.0,-1].flatMap { side in
                            (0...10).map { step -> Point in
                                let angle=Double(step)*Double.pi/20
                                let t=side>0 ? angle:Double.pi/2-angle
                                return Point(lane+inset-side*(inset-28+28*cos(t)),end+28*sin(t))
                            }
                        }
                        for (a,b) in zip(turn,turn.dropFirst()) {
                            line(a,b,1.5,yellow,0.39,oneWay:directed)
                        }
                    }
                    // Keep opposing turn fillets separate at the entrance.
                    let cut = inner ? 44.0 : 58.0
                    for side in [-1.0,1] {
                        // A fillet turning against the apron flow can reverse
                        // the short shared tangent at the edge of the crossing.
                        if directed && side*s>0 { continue }
                        var path = arc(Point(lane+side*cut,cross),Point(lane,cross),Point(lane,cross+cut))
                        if directed && s<0 { path.reverse() }
                        for (a,b) in zip(path,path.dropFirst()) { line(a,b,1.5,yellow,0.39,oneWay:directed) }
                    }
                    for k in 0..<pier.sideGates {
                        gate(
                            Point(x + s * 24, pier.sideGate(k)), Point(s, 0),
                            k == 0 && !small ? 1.41 : 0.96, abs(lane-x)-24)
                    }
                }
                gate(Point(x, z), Point(0, -1), small ? 0.85 : 1.36, z - cross, heavy:abs(x)<200)
            }
        case .satellites:
            // A below-apron people mover lets traffic circulate on both
            // faces, with daylight headhouses at its endpoints.
            for s in [-1.0, 1] {
                let x = s * 443
                hall(Point(x, -78), Double(layout.satelliteBays) * 68 + 10, 61, 16)
                hall(Point(x, -78), 100, 80, 22)
                for side in [-1.0, 1] {
                    let last = layout.satelliteBays / 2
                    for j in -last...last {
                        let offset = Double(j) * 68
                        let wall = Point(x + offset, -78 + side * (j == 0 ? 40 : 30.5))
                        gate(wall, Point(0, side), j % 2 == 0 ? 1.48 : 1, abs((side < 0 ? cross : 88) - wall.y))
                    }
                }
                hall(Point(s * 508, 325), 144, 97, 13)
            }
            // The middle terminal has its own contiguous domestic apron.
            let last = layout.centralGates / 2
            for j in -last...last {
                gate(Point(Double(j) * 66, 369.5), Point(0,-1), 1.02, 179.5, heavy:abs(j)==last)
            }
        case .crescent:
            crescentWing(junction:junction)
        }
        // Separate taxi lanes at the edge of the gate apron.
        for s in [-1.0, 1] {
            let x = xSpan - 48
            pavement([Point(s * x, junction), Point(s * x, 207), Point(s * 1225, 207)])
            pavement([Point(s * 1225, 207), Point(s * 1225, 109)], s > 0 ? 36:25,oneWay:s>0)
        }
        let z = cross
        if terminal == .piers || terminal == .regional {
            // The far parallel returns west. Preserve reversible access
            // to the cargo and passenger aprons beyond the outer piers.
            let end = small ? 331.0:722
            pavement([Point(-xSpan+48,z),Point(-end,z)])
            pavement([Point(-end,z),Point(end,z)],36,oneWay:true)
            pavement([Point(end,z),Point(xSpan-48,z)])
        }
        switch terminal {
        case .rotunda,.courtyard,.necklace,.radialCore,.fanCore,.midfieldCore,.boulevard,.terraces,.delta,.orchard,.starfish: return
        case .piers, .regional:
            if !small {
                // Remote positions outside the two outer piers. Preserve
                // the link to freight at z = 207 and a bus lane behind them.
                for s in [-1.0, 1] {
                    for j in 0..<4 {
                        let v = -37 + Double(j) * 68
                        line(Point(s * 722, v), Point(s * 860, v), 1.15, yellow, 0.31)
                        line(Point(s * 860, v - 6), Point(s * 860, v + 6), 1.2, white, 0.32)
                        if bits(100) < 52 { plane(Point(s * (860-18.85*1.02), v), s > 0 ? 0 : .pi, 1.02) }
                        part("van", Point(s * 875, v - 14), 0.26, 2.7, 2.9, 6, white, 0, 0, 1)
                    }
                    line(Point(s * 892, -100), Point(s * 892, 172), 8, 0x777a7b, 0.23)
                }
            }
        case .satellites:
            // Pair the central passage and each outside route. Crossovers
            // abreast of the halls keep changes of lane clear of pushbacks.
            for s in [-1.0,1] {
                let mid=s*68
                let a=Point(mid,z), b=Point(mid,190)
                pavement(s>0 ? [a,b]:[b,a],oneWay:true)
                let top=Point(s*812,z), bottom=Point(s*812,190)
                pavement(s>0 ? [bottom,top]:[top,bottom],oneWay:true)
                line(Point(s*812,-78),Point(s*922,-78),1.5,yellow,0.39)
            }
            line(Point(-68,-78),Point(68,-78),1.5,yellow,0.39)
            // Eastbound past the gate faces. Keep the ends reversible
            // so that either freight apron can reach the outer bypass.
            for z in [88.0,190] {
                pavement([Point(-922,z),Point(-812,z)])
                let x = z == 190 ? 812.0:-812
                pavement([Point(-x,z),Point(x,z)],36,oneWay:true)
                pavement([Point(812,z),Point(922,z)])
            }
        case .crescent: break
        }
    }

    private func serviceAreas() {
        // Face the doors to airside, keep the tank farm and truck yards on
        // the service road. An independent maintenance apron allows wide bays.
        for side in [-1.0, 1] {
            if plan.family.largeSite && side < 0 { continue }
            let bays = side > 0 ? layout.cargoSheds : layout.hangars
            let x = 1580 * side
            pad(Point(x, 367), 800, 540, slab, 0.18)
            pavement([Point(1225 * side, 207), Point(1880 * side, 207)])
            line(Point(x, 625), Point(x, 771), 14, asphalt, 0.27)
            line(Point(side * 1206, 619), Point(side * 1930, 619), 14, asphalt, 0.25)
            for j in 0..<6 {
                if j == 0 || (side > 0 && !plan.family.largeSite && j <= 2) { continue }
                let p = Point(side * (1227 + Double(j) * 145), 119)
                box(p, 0, 1.8, 23, 1.8, metal, 0, 0, 1)
                box(p, 23, 8, 1.5, 2, white, 0, airfieldLight, 1)
            }
            for j in 0..<bays {
                let u = side * (1315 + Double(j) * 174)
                let cargo = side > 0
                let h = cargo ? 14.0 : 25
                box(Point(u, 498), 0, 154, h, 109, metal, 0, 13)
                if cargo {
                    for k in -2...2 {
                        part("sawtooth", Point(u + Double(k) * 30, 498), h, 30, 4, 110, roof)
                        for z in [573.0, 594] {
                            let p = Point(u + Double(k) * 29, z)
                            part("container", p, 0.2, 12, 3.2, 2.5, liveries[bits(7)], 0, 0, 1)
                        }
                    }
                } else {
                    part("barrel", Point(u, 498), h, 155, 10, 110, roof)
                    box(Point(u, 443), 0, 114, 22, 2, 0x353d46)
                    for s in [-1.0, 1] { box(Point(u + 56 * s, 442), 0, 24, 23, 2, 0x818e99) }
                }
                for j in -3...3 {
                    let p = Point(u + Double(j) * 19, 553)
                    box(p, 0, 9, 7, 1, 0x525c61, 0, 0, 1)
                    if cargo { box(Point(p.x, 443), 0, 8, 8, 1, 0x626975, 0, 0, 1) }
                }
                box(Point(u, 438), h - 2, 154, 2, 13, cargo ? 0x447389 : 0x983d2d)
                line(Point(u, 207), Point(u, 402), 1.6, yellow, 0.39)
                if bits(100) < 66 {
                    let scale = cargo ? 1.55 : 1.13
                    plane(Point(u, 402-18.85*scale), Double.pi / 2, scale)
                }
                for s in [-1.0, 1] {
                    for i in 0..<(bits(4) + 1) {
                        part("van", Point(u + s * 54, 334 + 9 * Double(i)), 0.22, 3, 3, 7, white, 0, 0, 1)
                    }
                    line(Point(u + 70 * s, 250), Point(u + 70 * s, 437), 1.4, white, 0.28)
                }
            }
        }
        if plan.family.largeSite { eastMaintenance() }
        else { westMaintenance() }
        line(Point(1930, 618), Point(1930, 940), 13, asphalt, 0.26)
        line(Point(1930, 940), Point(1310, 940), 14, asphalt, 0.26)
        for i in 0..<layout.warehouses {
            let p = Point(1310 + Double(i) * 130, 1036)
            box(p, 0, 118, 9, 105, metal, 0, 13)
            box(p, 9, 118, 1.2, 105, roof)
            part("roofplant", p, 10.1, 21, 2.4, 18, metal, 0, 0, 1)
            line(p, p - Point(0, 99), 12, asphalt, 0.23)
        }
    }

    private func westMaintenance() {
        pad(Point(-1730, 947), 460, 278, 0x81827e, 0.16)
        line(Point(-1730, 767), Point(-1730, 959), 14, asphalt, 0.26)
        for i in 0..<4 {
            for j in 0..<2 {
                let p = Point(-1880 + Double(i) * 98, 881 + Double(j) * 110)
                let w = Double(50 + bits(19))
                part("drum", p, 0, w, 17, w, 0x9aa9b5)
                part("drum", p, 16.8, w + 1, 2, w + 1, white)
                part("drum", p, 18.8, w - 8, 1, w - 8, metal)
            }
        }
        // Emergency response garage with bays opening onto the west apron.
        let fire = Point(-2134, 379)
        pad(fire, 274, 256, slab, 0.19)
        line(Point(-2060, 284), Point(-1970, 284), 17, asphalt, 0.26)
        box(fire, 0, 142, 12, 68, 0xbd5641, 0, 13)
        box(fire, 12, 144, 1.2, 70, roof)
        for j in 0..<5 {
            let p = Point(fire.x + Double(j - 2) * 22, fire.y - 35)
            box(p, 0, 15, 9, 1, metal)
            if j % 2 == 0 { part("coach", p - Point(0, 19), 0.2, 3, 3.1, 10, 0xd8cf33) }
        }
    }

    private func tower() {
        let p = Point(plan.family.largeSite ? 1074:1050, 462)
        line(p, Point(1050, 770), 13, asphalt, 0.23)
        box(p, 0, 88, 10, 67, metal, 0, 19)
        let h = plan.family == .regional ? 40.0 : 64
        for (y, w, t, c) in [
            (9.0, 14.0, h - 9, metal), (h - 5, 18, 4, white), (h - 1, 21, 4, metal),
            (h + 3, 29, 2, roof), (h + 5, 28, 7, 0x1f4859), (h + 12, 32, 2.2, white),
            (h + 14.2, 14, 3, metal), (h + 17.2, 1.2, 10, white),
        ] {
            part("drum", p, y, w, t, w, c)
        }
        part("drum", p, h + 27, 1.7, 1, 1.7, 0xe03e28, 0, airfieldLight)
        box(p + Point(0, 6), 9, 3, h - 12, 3, 0x346475)
        let radar = Point(2128, 330)
        part("drum", radar, 0, 19, 30, 19, white)
        part("drum", radar, 30, 25, 2, 25, metal)
        box(radar, 32, 7, 6, 7, white)
        box(radar, 38, 32, 7, 3, 0xb5583b, 0.6)
        line(radar, Point(1970, 330), 11, asphalt, 0.23)
    }

    func circuit(_ left: Double, _ right: Double, _ top: Double, _ bottom: Double, _ r: Double) -> [Point] {
        var path = arc(Point(right - r, top), Point(right, top), Point(right, top + r))
        path += arc(Point(right, bottom - r), Point(right, bottom), Point(right - r, bottom))
        path += arc(Point(left + r, bottom), Point(left, bottom), Point(left, bottom - r))
        path += arc(Point(left, top + r), Point(left, top), Point(left + r, top))
        path.append(path[0])
        return path
    }

    // The passenger forecourt, tower access and fuel yard stay landside.
    // The patrol road turns inward at the cargo gates, clear of the runways.
    private func airsideBoundary() {
        func fence(_ a: Point, _ b: Point) {
            let v = b - a
            let angle = atan2(v.y, v.x)
            let count = Int(ceil(simd_length(v) / 42))
            let step = v / Double(count)
            for i in 0..<count {
                let p = a + step * Double(i)
                box(p + step / 2, 0, simd_length(step), 2.2, 0.16, 0x606862, angle, 0, 1)
                box(p, 0, 0.38, 2.6, 0.38, metal, 0, 0, 1)
            }
        }
        if plan.family.largeSite {
            ringBoundary(fence)
            return
        }
        // The satellite field extends north to clear the third parallel.
        // Keep the patrol road and fence at their original edge setbacks.
        let north = -plan.halfSize.y + 30
        let patrol = north + 50
        fence(Point(-2330, north), Point(2330, north))
        let edge = layout.frontage / 2
        for s in [-1.0, 1] {
            func q(_ x: Double, _ z: Double) -> Point { Point(s * x, z) }
            fence(q(2330, north), q(2330, 670))
            let outerGate = s > 0 ? 1599.0 : 1590
            fence(q(2330, 670), q(s > 0 ? 1949 : outerGate, 670))
            if s > 0 { fence(q(1920, 670), q(outerGate, 670)) }
            fence(q(s > 0 ? 1570 : 1561, 670), q(1140, 670))
            fence(q(1140, 670), q(1140, 411))
            fence(q(1140, 411), q(985, 411))
            fence(q(985, 411), q(985, 450))
            fence(q(985, 450), q(edge, 450))
            let path = [q(0, patrol), q(2220, patrol), q(2298, patrol+78),
                        q(2298, 563), q(2242, 619), q(1930, 619)]
            for (a, b) in zip(path, path.dropFirst()) {
                let v = simd_normalize(b - a) * 2
                line(a - v, b + v, 13, 0x95958c, 0.18)
                line(a - v, b + v, 8, asphalt, 0.22)
            }
            // Remote hardstands share the freight link, leaving a grass
            // break between the smaller regional hall and its cargo ramp.
            let start = plan.family == .regional ? 815.0 : 970
            let w = 1180 - start
            pad(q(start + w / 2, 148), w, 480, 0x959892, 0.17)
            let n = Int(w / 82)
            for j in 0..<n {
                let x = start + (Double(j) + 0.5) * w / Double(n)
                line(q(x, 207), q(x, 46), 1.5, yellow, 0.41)
                line(q(x - 9, 46), q(x + 9, 46), 1.6, white, 0.42)
                line(q(x - 38, -36), q(x - 38, 168), 1.1, white, 0.25)
                if (Int(plan.seed % 3) + j + (s > 0 ? 1 : 0)) % 3 != 0 {
                    let color = liveries[(Int(plan.seed) + j) % liveries.count]
                    part("airliner", q(x, 46+18.85*1.14), 0.28, 1.14, 1.14, 1.14, color, -.pi / 2)
                }
                pad(q(x, 317), 76, 103, 0x858987, 0.22)
                for k in 0..<5 {
                    let u = x - 28 + Double(k) * 14
                    line(q(u, 286), q(u, 346), 0.8, white, 0.27, 1)
                    part("van", q(u + 6, 331), 0.28, 3, 3, 7, white, 0, 0, 1)
                }
            }
            line(q(start + 12, 284), q(1208, 284), 9, asphalt, 0.24)
            line(q(start + 12, 284), q(start + 12, 332), 9, asphalt, 0.24)
        }
    }

    private func publicRoads() -> [Point] {
        let star = plan.family == .starfish
        for s in [-1.0, 1] {
            let u = s * 12
            line(Point(u, 633), Point(u, 1145), 18, asphalt, 0.24)
            let roadEnd = plan.family.largeSite ? 1189 : plan.halfSize.y - 1
            line(Point(u, 1143), Point(s * 6, roadEnd), 17, asphalt, 0.24)
            for lane in [-3.0, 3] {
                for j in 0..<37 {
                    let z = 640 + Double(j) * 13
                    if abs(z - 770) > 14 {
                        line(Point(u + lane, z), Point(u + lane, z + 6), 0.45, white, 0.29, 1)
                    }
                }
            }
            let ramp = arc(Point(u, 635), Point(u, 598), Point(s * 47, 598))
            for (a, b) in zip(ramp, ramp.dropFirst()) {
                let v = simd_normalize(b - a)
                line(a - v, b + v, 18, asphalt, 0.24)
                line(a, b, 0.56, white, 0.29, 1)
            }
            for i in -3...3 where plan.family.isBranch && !star {
                pad(Point(s * 196 + Double(i) * 1.8, 508), 0.91, 45, white, 0.32, 0, 6, 1)
            }
            for j in 0..<10 {
                let v = Double(j) * 34 + 834
                part("elm", Point(49 * s, v), 0, 12, 12 + Double(j % 3), 12, 0x476737, 0, 0, 1)
                if j % 3 == 0 {
                    box(Point(24 * s, v), 0, 0.8, 10, 0.8, metal, 0, 0, 1)
                    box(Point(21 * s, v), 9.8, 7, 0.6, 0.8, metal, 0, 0, 1)
                    box(Point(18 * s, v), 9.5, 1.8, 0.32, 0.85, 0xffca85, 0, airfieldLight, 1)
                }
            }
            // Overhead entrance boards.
            box(Point(s * 23, 1105), 0, 1, 7, 1, metal)
            box(Point(s * 13, 1105), 7, 21, 4, 1, 0x226477)
            for k in -1...1 {
                box(Point(s * 13, 1105.6), 8.8 + Double(k) * 0.9, 8 - Double(k), 0.32, 0.2, white, 0, 0, 1)
            }
        }
        if plan.family.branchExtension > 0 {
            // The outer bends back to the freight gates are in site coordinates.
            line(Point(-950, 770), Point(950, 770), 18, asphalt, 0.24)
        } else {
            line(Point(plan.family.largeSite ? -905 : -1730, 770), Point(1930, 770), 18, asphalt, 0.24)
        }
        // Offset the vehicle loop four metres into the inner lane.
        if star { return starDrive(inset:4) }
        if plan.family.isBranch { return branchDrive() }
        return passengerDrive()
    }

    // Freight vans stay behind the cargo warehouses. On the other side
    // of the buildings, apron vehicles have a separate marked route with
    // no overlap with aircraft stands or the passenger pick-up lane.
    private func serviceRoads() -> (aprons:[[Point]],trucks:[Point]) {
        var aprons = [[Point]]()
        let trucks = circuit(1580, 1930, 619, 770, 18)
        for (a, b) in zip(trucks, trucks.dropFirst()) {
            line(a, b, 12, asphalt, 0.27)
        }
        for u in [ -1580.0, 1580, 1930] where u > 0 || !plan.family.largeSite {
            let p = Point(u + 12, 670)
            box(p, 0, 7, 4.5, 11, glass)
            box(p, 4.5, 9, 0.7, 13, metal)
            box(Point(u - 8, 670), 0, 1, 5, 1, metal)
            box(Point(u, 670), 5, 19, 1.1, 2, white)
        }
        for side in [-1.0, 1] {
            if plan.family.largeSite && side < 0 { continue }
            let left = side > 0 ? 1206.0 : -1954
            let right = side > 0 ? 1954.0 : -1206
            let route = circuit(left, right, 284, 419, 23)
            for (a, b) in zip(route, route.dropFirst()) {
                let v = simd_normalize(b - a)
                line(a - v, b + v, 9, white, 0.25, 1)
                line(a - v, b + v, 7, 0x717577, 0.26, 1)
            }
            aprons.append(route)
        }
        return (aprons,trucks)
    }

    // Samples are spaced in travel time. The position and yaw follow the
    // same fillets as the painted route, including at the loop boundary.
    private func track(
        _ mesh: String, _ path: [Point], _ size: SIMD3<Float>, _ color: Int,
        _ lift: Double, _ speed: Double, _ phase: Double, to bytes: inout Data, directory d: inout Directory
    ) {
        var times = [0.0]
        var headings = [Point]()
        for pair in zip(path, path.dropFirst()) {
            let delta = pair.1 - pair.0
            times.append(times.last! + simd_length(delta) / speed)
            headings.append(simd_normalize(delta))
        }
        let period = times.last!
        let count = Int(ceil(period * 3))
        var data = [Float]()
        for i in 0..<count {
            let time = (Double(i) / Double(count) + phase).truncatingRemainder(dividingBy: 1) * period
            var j = 0
            while j < path.count - 2 && times[j + 1] <= time { j += 1 }
            let v = path[j + 1] - path[j]
            let ratio = (time - times[j]) / (times[j + 1] - times[j])
            let p = plan.world(path[j] + v * ratio)
            let adjacent = (j + (ratio < 0.5 ? headings.count - 1 : 1)) % headings.count
            let distance = simd_length(v) * min(ratio, 1 - ratio)
            let weight = 0.5 * max(0, 1 - distance / min(6, simd_length(v) * 0.5))
            let facing = headings[j] * (1 - weight) + headings[adjacent] * weight
            let theta = plan.yaw + atan2(facing.y, facing.x) - Double.pi / 2
            data += [Float(p.x), Float(plan.elevation + lift), Float(p.y), Float(theta)]
        }
        d.tracks.append(
            .init(
                mesh: mesh, tint: color, offset: bytes.store(data), count: count,
                w: size.x, h: size.y, d: size.z, period: Float(period)))
    }
    func assemble() -> (model:SiteModel, loop:[Point], aprons:[[Point]], trucks:[Point], network:AirportNetwork) {
        if let project = plan.reclamation { islandWorks(project) }
        runways()
        let circulation: [Point]?
        if plan.family.hasCore {
            switch plan.family {
            case .boulevard: circulation = boulevardTerminals()
            case .terraces: circulation = terraceTerminals()
            default: circulation = coreTerminals()
            }
            coreAccess()
        } else {
            terminals()
            circulation = nil
        }
        serviceAreas()
        tower()
        airsideBoundary()
        let service = serviceRoads()
        let publicStart = model.parts.count
        var loop = circulation ?? publicRoads()
        if !plan.family.hasCore { model.append(AirportInterchange.model(plan:plan),at:0,0,y:0.24) }
        let rental = SiteModel.rentalCentre(seed:plan.seed,large:layout.hallCount>1)
        let offset = layout.hallCount>1 ? 565.0 : 390.0
        model.append(rental,at:-offset,779+rental.depth/2,y:0.24)
        let buses = SiteModel.busDepot(width:112,depth:76,seed:plan.seed)
        model.append(buses,at:offset,817,y:0.24)
        // A shelterbelt behind the car park and the coach depot. Keep
        // both sides of the station viaduct and the road portal clear.
        for sign in [-1.0,1] {
            for i in 0..<36 {
                let x = sign * (offset - 80 + Double(i % 18)*15)
                let z = (sign>0 ? 878.0 : 804+rental.depth) + Double((i/18)*16+bits(9))
                let size = Double(bits(7)+12)
                part("crown",Point(x,z),0,size,size*0.9,size,0x52743c,0,9)
            }
        }
        // Keep the station, skybridges, curb lanes and moving traffic in
        // the same local frame as the check-in hall, independent of cargo.
        if plan.family.branchExtension > 0 {
            let shift = Point(0,plan.family.branchExtension)
            model.translate(from:publicStart,by:shift)
            loop = loop.map { $0 + shift }
        }
        if plan.family.largeSite { airportApproach() }
        heavyApron()
        var network = AirportNetwork(plan:plan,model:model)
        network.addLinks(to:self)
        taxiJunctions(network)
        network.pavement=AirportPavement(model)
        // A narrow mast can obstruct an unfolding tip even with a tiny footprint.
        network.obstacles=model.parts.filter {
            !$0.apronActor && ($0.mesh=="block" || $0.mesh=="drum") && $0.y<19 && $0.y+$0.height>2
        }
        airportSigns(&network)
        airportLights(network)
        return (model,loop,service.aprons,service.trucks,network)
    }

    @discardableResult
    func build(to bytes: inout Data, directory d: inout Directory, hostAirportTraffic: Bool = false) -> AirportNetwork {
        let site = assemble()
        if hostAirportTraffic {
            model.hostApron()
        } else {
            for (i,route) in site.aprons.enumerated() {
                track("van", route, SIMD3(2.7, 2.8, 6.4), white, 0.28, 7.8, i == 0 ? 0.67 : 0.11,
                      to:&bytes,directory:&d)
            }
            track("van", site.trucks, SIMD3(2.9, 3.2, 7.5), 0x3d7798, 0.30, 8, 0.08, to:&bytes,directory:&d)
            let traffic = AirportTraffic(plan:plan,network:site.network,model:site.model)
            traffic.write(plan:plan,datum:plan.elevation,to:&bytes,directory:&d)
            model.vacate(traffic.parkedCenters)
        }
        for i in 0..<8 {
            let bus = i % 3 == 0
            track(
                bus ? "coach" : "saloon", site.loop, bus ? SIMD3(2.61, 3.1, 11.6) : SIMD3(1.95, 1.5, 4.6),
                liveries[bits(7)], 0.27, 9.4, Double(i) / 8, to: &bytes, directory: &d)
        }
        var kit = CivicBatch()
        model.emit(to:&kit,center:plan.center,yaw:plan.yaw,datum:plan.elevation)
        kit.write(to:&bytes,directory:&d)
        return site.network
    }
}
