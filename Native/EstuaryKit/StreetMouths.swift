import simd

/// Pavement belongs to the node, even though the renderer draws one
/// grade-fitted strip at a time. A projected crossing is never a junction.
struct StreetMouths {
    struct Arm {
        let axis: Point
        let half: Double
        init(_ vector:Point, _ width:Double) {
            axis = simd_normalize(vector)
            half = width/2
        }
    }
    struct Cut {
        var negative = 0.0, positive = 0.0
        var stop = false
        // Two unsigned lengths, in eighths of a metre, and one stop-bar bit.
        // Subtract distance already travelled on short terrain samples.
        func packed(_ distance:Double = 0) -> Float {
            func quantize(_ s:Double) -> Int { Int((8*min(31,max(0,s-distance))).rounded()) }
            let code = quantize(negative) | (quantize(positive)<<8)
            return Float(stop && code != 0 ? code | (1<<16) : code)
        }
    }
    struct Corner {
        let point, outward:Point
        let radius, cosine:Double
    }
    private typealias Key = SIMD2<Int32>
    private static func key(_ p:Point) -> Key {
        Key(Int32((100*p.x).rounded()),Int32((100*p.y).rounded()))
    }
    private var nodes = [Key:[Arm]]()

    init(_ graph:CitySurvey.Graph, widths:[Double], network:StreetNetworkMap?) {
        guard let network else { return }
        nodes.reserveCapacity(graph.segments.count)
        for (i,e) in graph.segments.enumerated() where !e.footpath && Self.key(e.a) != Self.key(e.b) {
            nodes[Self.key(e.a),default:[]].append(Arm(e.b-e.a,widths[i]))
            nodes[Self.key(e.b),default:[]].append(Arm(e.a-e.b,widths[i]))
        }
        // Consider only real shared endpoints. Do not cut the corners of
        // a street under a viaduct or for a parallel frontage road.
        for (i,e) in network.edges.enumerated() where e.kind == .connector || e.kind == .stationDrive {
            let width = network.connectorWidths[i] ?? 7.3
            nodes[Self.key(e.a)]?.append(Arm(e.b-e.a,width))
            nodes[Self.key(e.b)]?.append(Arm(e.a-e.b,width))
        }
    }

    func footwayInset(_ a:Point, toward b:Point) -> Double {
        guard let arms = nodes[Self.key(a)] else { return 0 }
        let axis = simd_normalize(b-a)
        var inset = 0.0
        for arm in arms {
            let dot = simd_dot(axis,arm.axis)
            let sine = dot>0 ? sqrt(max(0.0001,1-dot*dot)):1
            inset = max(inset,(arm.half+1.2)/sine)
        }
        return inset
    }

    func cut(_ a:Point, toward b:Point, width:Double, atEnd:Bool = false) -> Cut {
        guard let arms = nodes[Self.key(a)], arms.count>=2 else { return Cut() }
        let axis = simd_normalize(b-a)
        let side = Point(axis.y,-axis.x)*(atEnd ? -1.0:1.0)
        var c = Cut(), priority = false
        for other in arms {
            let sine = simd_dot(side,other.axis), cosine = simd_dot(axis,other.axis)
            if abs(sine)<0.001 || cosine < -0.98 { continue }
            // Intersection of the two inner curb lines. At a tee only
            // the curb on the incoming side of the host street opens.
            let run = min(25,(other.half+width*0.5*cosine)/abs(sine))
            if sine>0 { c.positive = max(c.positive,run) }
            else { c.negative = max(c.negative,run) }
            if other.half>width/2+0.6 { priority = true }
        }
        c.stop = priority && arms.count>=3 && min(c.positive,c.negative)>0 &&
                 simd_distance(a,b)>2*max(c.positive,c.negative)+9
        return c
    }

    /// A butt joint leaves a sector uncovered on the outside of a bend.
    /// Emit it once, in survey order, for gaps larger than a half turn.
    func corners(_ graph:CitySurvey.Graph, emit:(Corner)->Void) {
        var seen = Set<Key>()
        for e in graph.segments where !e.footpath {
            for p in [e.a,e.b] {
                let key = Self.key(p)
                guard let arms = nodes[key], arms.count>=2, seen.insert(key).inserted else { continue }
                var pair = (0,1), cosine = 1.0
                for i in arms.indices {
                    for j in (i+1)..<arms.count {
                        let dot = simd_dot(arms[i].axis,arms[j].axis)
                        if dot<cosine { pair = (i,j); cosine = dot }
                    }
                }
                guard cosine > -0.96 && cosine < 0.95 else { continue }
                let a = arms[pair.0], b = arms[pair.1]
                let outward = -simd_normalize(a.axis+b.axis)
                guard arms.allSatisfy({ simd_dot(outward,$0.axis)<0 }) else { continue }
                let half = min(a.half,b.half)
                emit(Corner(point:p,outward:outward,radius:half+(half>5 ? 2.3:1.65),
                            cosine:sqrt((1-cosine)*0.5)))
            }
        }
    }
}
