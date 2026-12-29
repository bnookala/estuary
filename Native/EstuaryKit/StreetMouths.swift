import simd

/// Pavement belongs to the node, even though the renderer draws one
/// grade-fitted strip at a time. A projected crossing is never a junction.
struct StreetMouths {
    struct Arm {
        let axis: Point
        let half, length: Double
        let sidewalk:Bool
        init(_ vector:Point, _ width:Double, sidewalk:Bool = true) {
            self.sidewalk = sidewalk
            length = simd_length(vector)
            axis = vector/length
            half = width/2
        }
    }
    struct Cut {
        var negative = 0.0, positive = 0.0
        var stop = false
        var taper = 0.0
        var median = false
        // Two unsigned lengths, in eighths of a metre, and one stop-bar bit.
        // The upper bits carry a four-bit taper (quarter metres per side)
        // or a continuation of the centre stripe through an ordinary tee.
        // Subtract distance already travelled on short terrain samples.
        func packed(_ distance:Double = 0, trim:Double? = nil) -> Float {
            func quantize(_ s:Double) -> Int { Int((8*min(31,max(0,s-distance))).rounded()) }
            let code = quantize(negative) | (quantize(positive)<<8)
            let reduction = trim ?? (distance==0 ? taper:0)
            let width = Int(min(15,max(0,(reduction*4).rounded())))
            let flags = (stop && code != 0 ? 1<<16:0) | (median && code != 0 ? 1<<21:0)
            return Float(code | flags | (width<<17))
        }
    }
    /// Width belongs to a whole approach. Keep both ends of a terrain
    /// strip on the same easing curve, including where two tapers meet.
    struct Profile {
        let start, finish:Cut
        let run:Double

        func trim(_ distance:Double) -> Double {
            func reduction(_ amount:Double,_ remaining:Double) -> Double {
                guard amount>0 else { return 0 }
                let t = min(1,max(0,remaining/min(run,max(45,amount*32))))
                return amount*(1-t*t*(3-2*t))
            }
            return max(reduction(start.taper,distance),reduction(finish.taper,run-distance))
        }

        func cuts(from a:Double,to b:Double) -> SIMD2<Float> {
            .init(start.packed(a,trim:trim(a)),finish.packed(run-b,trim:trim(b)))
        }

        var count:Int {
            let spacing = max(start.taper,finish.taper)>1 && run<180 ? 17.0:37.0
            return max(1,Int(ceil(run/spacing)))
        }
    }

    /// Clip the bridge furniture in route metres, independently on each
    /// side of a skew landing. Sidewalks return to the edge of the receiving
    /// carriageway. Parapets start clear of the driven lane.
    struct Landing {
        var negative = 0.0, positive = 0.0
        mutating func include(axis:Point, width:Double, arm:Arm) {
            let side = simd_dot(arm.axis,Point(axis.y,-axis.x))
            guard abs(side)>0.05 else { return }
            let cosine = simd_dot(arm.axis,axis)
            let across = width/2+(cosine>0 ? 1.7:0)
            let gap = min(18,(arm.half+0.7+across*cosine)/abs(side))
            if side>0 { positive = max(positive,gap) }
            else { negative = max(negative,gap) }
        }
        func setback(_ sign:Double) -> Double {
            max(3,sign>0 ? positive:negative)
        }
        var paint: Double { max(8,negative+1.2,positive+1.2) }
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
            nodes[Self.key(e.a)]?.append(Arm(e.b-e.a,width,sidewalk:false))
            nodes[Self.key(e.b)]?.append(Arm(e.a-e.b,width,sidewalk:false))
        }
    }

    /// A triangular remnant parallel to a collector need not carry its
    /// own path when both sidewalks already meet around the same corner.
    /// Keep substantial shortcuts, park paths and standalone footways.
    func repeatsSidewalk(_ a:Point,_ b:Point) -> Bool {
        let distance = simd_distance(a,b)
        guard distance>1, distance<150, let first = nodes[Self.key(a)],
              let last = nodes[Self.key(b)] else { return false }
        let heading = (b-a)/distance
        for l in first where l.sidewalk {
            for r in last where r.sidewalk && l.length+r.length<distance*1.18 && min(l.length,r.length)<48 {
                guard (l.half>=4.75 && simd_dot(heading,l.axis)>0.95) ||
                      (r.half>=4.75 && simd_dot(-heading,r.axis)>0.95) else { continue }
                if simd_distance(a+l.axis*l.length,b+r.axis*r.length)<0.03 { return true }
            }
        }
        return false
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
        var cut = Self.localCut(arms,axis:axis,width:width,atEnd:atEnd,run:simd_distance(a,b))

        // A skew mouth can reach past a short length of street into the
        // preceding strip. Follow real, equal-width links backwards along
        // this street, never a nearby projection or a grade separation.
        // 31 m is the maximum opening represented by the strip format.
        var at = a, links = arms, distance = 0.0
        for _ in 0..<8 {
            guard let link = links.first(where: {
                $0.sidewalk && $0.length+distance<31 && abs(2*$0.half-width)<0.01 &&
                    simd_dot(axis,$0.axis) < -0.998
            }) else { break }
            distance += link.length
            at += link.axis*link.length
            guard let next = nodes[Self.key(at)], next.count>=2 else { break }
            links = next
            let mouth = Self.localCut(next,axis:-link.axis,width:width,atEnd:atEnd,run:link.length)
            let left = mouth.negative-distance, right = mouth.positive-distance
            if left>cut.negative || right>cut.positive {
                cut.negative = max(cut.negative,left)
                cut.positive = max(cut.positive,right)
                // The opening crosses a node. Neither a stop bar nor a
                // through stripe belongs inside a compound junction.
                cut.stop = false
                cut.median = false
            }
        }
        return cut
    }

    private static func localCut(_ arms:[Arm],axis:Point,width:Double,atEnd:Bool,run:Double) -> Cut {
        let side = Point(axis.y,-axis.x)*(atEnd ? -1.0:1.0)
        var c = Cut(), priority = false
        for other in arms {
            let sine = simd_dot(side,other.axis), cosine = simd_dot(axis,other.axis)
            if cosine>0.999999 { continue }
            let elbow = arms.count==2
            if elbow && width>2*other.half {
                let outer = width/2+(width>10 ? 2.3:1.65)
                let inner = other.half+(other.half>5 ? 2.3:1.65)
                c.taper = outer-inner
            }
            if cosine < -0.98 {
                // The centre line can cross a simple side entrance. A
                // stagger shorter than the junction envelope, an oblique
                // merge, or a change in lane count needs a clear centre.
                if arms.count==3 && cosine < -0.998 && width>10 && other.half>5 &&
                   (width>=12.5)==(other.half>=6.25) {
                    c.median = arms.allSatisfy { arm in
                        let dot = abs(simd_dot(arm.axis,axis))
                        return arm.length>max(width,2*arm.half)+6 &&
                            (dot>0.998 || (dot<0.50 && arm.half<=width/2+0.25))
                    }
                }
                continue
            }
            if abs(sine)<0.001 { continue }
            // Intersection of the two inner curb lines. At a tee only
            // the curb on the incoming side of the host street opens.
            let half = elbow ? min(other.half,width*0.5):other.half
            // At an acute junction the outside of the sidewalk reaches
            // farther into the other lane than its inside edge. Project
            // that far corner too, so no concrete tip crosses the lane.
            let walk = !elbow && cosine>0 ? (width>10 ? 2.3:1.65):0
            let reach = elbow ? half:width*0.5+walk
            let run = min(31,(half+reach*cosine)/abs(sine))
            if sine>0 { c.positive = max(c.positive,run) }
            else { c.negative = max(c.negative,run) }
            if other.half>width/2+0.6 { priority = true }
        }
        c.stop = priority && arms.count>=3 && min(c.positive,c.negative)>0 &&
                 run>2*max(c.positive,c.negative)+9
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
