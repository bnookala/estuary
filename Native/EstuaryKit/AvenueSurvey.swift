import Foundation
import simd

/// The county road predates the subdivision. A frontage too close to
/// support the two verges and a useful lot can share the county road.
/// Work on the survey before street routing and parcel placement so that
/// the pavement, access network and house setbacks all see the same edit.
struct AvenueSurvey {
    typealias Segment = CitySurvey.Graph.Segment
    typealias Cell = SIMD2<Int>
    struct Landing {
        let point, axis: Point
        let level, grade: Double
        let chain: Int
    }
    let roads: [RoadEdge]
    private var bins = [Cell:[Int]]()
    private var chains = [Int]()
    private static let reach = 33.0
    private static func cell(_ p:Point) -> Cell {
        Cell(Int(floor(p.x/96)),Int(floor(p.y/96)))
    }

    init(_ all:[RoadEdge]) {
        roads = all.filter { $0.boulevard && $0.levels != nil && simd_distance_squared($0.a,$0.b)>0.01 }
        var chain = 0
        for (i,e) in roads.enumerated() {
            if i>0 && simd_distance_squared(roads[i-1].b,e.a)>0.0001 { chain += 1 }
            chains.append(chain)
            let lo = Self.cell(simd_min(e.a,e.b)-Self.reach)
            let hi = Self.cell(simd_max(e.a,e.b)+Self.reach)
            for x in lo.x...hi.x {
                for z in lo.y...hi.y { bins[Cell(x,z),default:[]].append(i) }
            }
        }
    }

    func nearest(_ p:Point) -> Landing? {
        guard let list = bins[Self.cell(p)] else { return nil }
        var best = Self.reach*Self.reach, result:Landing?
        for i in list {
            let road = roads[i], levels = road.levels!
            let delta = road.b-road.a
            let u = max(0,min(1,simd_dot(p-road.a,delta)/simd_length_squared(delta)))
            let q = road.a+delta*u, d = simd_distance_squared(p,q)
            if d<best {
                best = d
                result = Landing(point:q,axis:simd_normalize(delta),
                                 level:blend(levels.x,levels.y,u),
                                 grade:(levels.y-levels.x)/simd_length(delta),chain:chains[i])
            }
        }
        return result
    }

    func adopt(_ graph:CitySurvey.Graph, ground:(Point)->Double, clear:(Point,Point)->Bool,
               reserve:inout Clearing) -> CitySurvey.Graph {
        guard !roads.isEmpty else { return graph }
        // Work in centimetres, like the routing graph. Different lots
        // can compute a shared corner with slightly different roundoff.
        func key(_ p:Point) -> Cell { Cell(Int((p.x*100).rounded()),Int((p.y*100).rounded())) }
        var snaps = [Cell:Landing]()
        var affected = [Int]()
        for (i,e) in graph.segments.enumerated() {
            if bins[Self.cell(e.a)]==nil && bins[Self.cell(e.b)]==nil { continue }
            for p in [e.a,e.b] {
                guard max(abs(p.x),abs(p.y)) < CruiseColumn.width/2-100,
                      snaps[key(p)]==nil, let h = nearest(p),
                      abs(h.level-ground(h.point)-0.265)<0.95 else { continue }
                snaps[key(p)] = h
            }
            affected.append(i)
        }
        guard !snaps.isEmpty else { return graph }
        // Collapse the short side of an acute corner to a single tee.
        // Prefer the point closest to the historic road. Do not weld
        // different routes, or across a missing or grade-separated span.
        for i in affected {
            let e = graph.segments[i], u = key(e.a), v = key(e.b)
            if let a = snaps[u], let b = snaps[v], a.chain==b.chain,
               simd_distance_squared(a.point,b.point)<17*17 {
                if simd_distance_squared(a.point,e.a)<simd_distance_squared(b.point,e.b) {
                    snaps[v] = a
                } else { snaps[u] = b }
            }
        }
        func absorbed(_ a:Landing,_ b:Landing) -> Bool {
            guard a.chain==b.chain else { return false }
            let d = simd_distance(a.point,b.point)
            if d<0.01 { return true }
            guard d<410 else { return false }
            let count = max(2,Int(ceil(d/35)))
            for i in 1..<count {
                let p = a.point+(b.point-a.point)*(Double(i)/Double(count))
                guard let h = nearest(p), h.chain==a.chain,
                      simd_distance_squared(p,h.point)<16*16 else { return false }
            }
            return true
        }
        // Recheck every moved incident arm as a unit. A rejected ramp
        // keeps its original shared vertex, including the opposite arm.
        var changed = true
        while changed {
            changed = false
            for i in affected {
                let e = graph.segments[i], u = key(e.a), v = key(e.b)
                let a = snaps[u], b = snaps[v]
                if a==nil && b==nil { continue }
                if let a,let b,absorbed(a,b) { continue }
                let p = a?.point ?? e.a, q = b?.point ?? e.b
                let y = a?.level ?? ground(p)+0.265, z = b?.level ?? ground(q)+0.265
                if simd_distance_squared(p,q)<12*12 || abs(z-y)>0.069*simd_distance(p,q) || !clear(p,q) {
                    snaps[u] = nil
                    snaps[v] = nil
                    changed = true
                }
            }
        }
        var edits = [Int:Segment](), removed = Set<Int>()
        var incident = [Cell:[Int]](), sites = [Cell:Landing]()
        for i in affected {
            let e = graph.segments[i]
            let a = snaps[key(e.a)], b = snaps[key(e.b)]
            if a==nil && b==nil { continue }
            if let a,let b,absorbed(a,b) {
                removed.insert(i)
                continue
            }
            let p = a?.point ?? e.a, q = b?.point ?? e.b
            edits[i] = Segment(a:p,b:q,road:e.road,component:e.component,footpath:e.footpath)
            if !e.footpath {
                for h in [a,b].compactMap({ $0 }) {
                    incident[key(h.point),default:[]].append(i)
                    sites[key(h.point)] = h
                }
            }
        }
        // Where a branch would peel off alongside a crossing, aim it
        // into the side street a little way back from the avenue. The
        // result is an ordinary tee, with no thin triangle of asphalt.
        var tees = [Int:[Point]]()
        for k in incident.keys.sorted(by:{ $0.x==$1.x ? $0.y<$1.y : $0.x<$1.x }) {
            let h = sites[k]!, p = h.point, indices = incident[k]!
            func other(_ e:Segment) -> Point { key(e.a)==k ? e.b:e.a }
            for i in indices {
                let e = edits[i]!, q = other(e)
                // Reserve room for an opposite approach when an avenue
                // also receives a transverse street at this point.
                guard simd_distance_squared(p,q)>64*64,
                      abs(simd_dot(simd_normalize(q-p),h.axis))>0.77 else { continue }
                let side = Point(-h.axis.y,h.axis.x)
                for j in indices where j != i && tees[j]==nil {
                    let branch = edits[j]!, arm = other(branch)-p
                    guard simd_length_squared(arm)>62*62,
                          simd_dot(arm,side)*simd_dot(q-p,side)>0,
                          abs(simd_dot(simd_normalize(arm),h.axis))<0.67 else { continue }
                    let tee = p+simd_normalize(arm)*34
                    guard abs(simd_dot(simd_normalize(q-tee),simd_normalize(arm)))<0.78,
                          abs(ground(tee)+0.265-h.level)<34*0.069,
                          clear(tee,q), clear(tee,p), clear(tee,p+arm) else { continue }
                    let start = key(e.a)==k
                    edits[i] = Segment(a:start ? tee:q,b:start ? q:tee,road:e.road,
                                       component:e.component,footpath:false)
                    tees[j] = [tee]
                    break
                }
            }
        }
        var segments = [Segment]()
        segments.reserveCapacity(graph.segments.count)
        for (i,original) in graph.segments.enumerated() {
            if removed.contains(i) { continue }
            guard let e = edits[i] else { segments.append(original); continue }
            if let t = tees[i]?.first {
                segments.append(Segment(a:e.a,b:t,road:e.road,component:e.component,footpath:false))
                segments.append(Segment(a:t,b:e.b,road:e.road,component:e.component,footpath:false))
            } else { segments.append(e) }
            // Oblique realignments can take a corner out of an existing
            // lot. Keep the frontage only where its original setback fits.
            let n = max(1,Int(ceil(simd_distance(e.a,e.b)/10)))
            for step in 0...n {
                let f = Double(step)/Double(n), p = e.a+(e.b-e.a)*f
                let delta = original.b-original.a
                let drift = abs(simd_dot(p-original.a,simd_normalize(Point(-delta.y,delta.x))))
                if drift>0.5 { reserve.reserve(p,14) }
            }
        }
        return .init(segments:segments,occupied:graph.occupied,components:graph.components)
    }
}

extension AvenueSurvey {
    /// Match the final at-grade nodes back to their profiled deck.
    /// Separate projected overpasses have no network junction here.
    struct Intersections {
        struct Mouth {
            let landing:Landing
            let side, skew:Double
        }
        var nodes = [Landing]()
        var mouths = [Mouth]()
        private var cells = [Cell:[Int]]()

        init(_ plan:AvenueSurvey,_ net:StreetNetworkMap?) {
            guard !plan.roads.isEmpty,let net else { return }
            var junctions = [Point:Int]()
            func node(_ p:Point) -> Point { (p*100).rounded(.toNearestOrAwayFromZero)/100 }
            for p in net.junctions.prefix(net.regionalJunctions) {
                guard let h = plan.nearest(p), simd_distance_squared(p,h.point)<0.001 else { continue }
                let lo = cell(p-26), hi = cell(p+26)
                for x in lo.x...hi.x {
                    for z in lo.y...hi.y { cells[Cell(x,z),default:[]].append(nodes.count) }
                }
                junctions[node(p)] = nodes.count
                nodes.append(h)
            }
            guard !nodes.isEmpty else { return }
            // Open only the curb with a real street arm. A tee leaves
            // the centre line, opposite verge and outer edge intact.
            var seen = Set<Int>()
            func approach(_ p:Point,_ q:Point) {
                guard let index = junctions[p] else { return }
                let h = nodes[index], delta = q-p
                let across = simd_dot(delta,Point(h.axis.y,-h.axis.x))
                guard abs(across)>0.01,seen.insert(2*index+(across>0 ? 1:0)).inserted else { return }
                let skew = simd_dot(delta,h.axis)/abs(across)
                mouths.append(Mouth(landing:h,side:across>0 ? 1:-1,skew:max(-0.95,min(0.95,skew))))
            }
            for edge in net.edges where edge.kind == .metro {
                approach(edge.a,edge.b)
                approach(edge.b,edge.a)
            }
        }

        func treeFits(_ p:Point) -> Bool {
            !(cells[cell(p)] ?? []).contains { simd_distance_squared(p,nodes[$0].point)<22*22 }
        }

        // The regional surface is already on its engineered profile.
        // Ease the lower local street up to the same level at the stop line.
        func height(_ p:Point,terrain:Double) -> Double {
            guard !nodes.isEmpty, let nearby = cells[cell(p)] else { return terrain }
            for i in nearby {
                let h = nodes[i], offset = p-h.point
                let distance = simd_length(offset)
                if distance<25 {
                    let street = h.level+h.grade*simd_dot(offset,h.axis)
                    return blend(street-0.265,terrain,fade(5,25,distance))
                }
            }
            return terrain
        }
    }
}
