import simd

/// Measure the built edge from blocks that survived the terrain and access
/// checks. A favourable demand field alone can extend well up an empty ridge.
struct DistrictEdge {
    struct Frontage {
        let side: Int
        let lo, hi: Double
        var length: Double { hi-lo }
    }

    /// One allotment face of an unfinished block may still front an actual
    /// street. Never extend development along a merely proposed street.
    private(set) var frontages = [Int:Frontage]()
    private static let step = 128.0
    private static let half = Int(CruiseColumn.width/(2*step))+10
    private static let side = 2*half+1
    private var mass = [Double](repeating:0,count:side*side)

    init() {}

    init(_ plan:CitySurvey,_ graph:CitySurvey.Graph) {
        var occupied = [Bool](repeating:false,count:plan.blocks.count)
        for i in graph.occupied {
            occupied[i] = true
            let b = plan.blocks[i]
            var twiceArea = 0.0, u = b.outline.last!.p-b.center
            for vertex in b.outline {
                let v = vertex.p-b.center
                twiceArea += u.x*v.y-u.y*v.x
                u = v
            }
            include(b.center,area:abs(twiceArea)/2)
        }
        var curbs = [Int:[Int]]()
        for i in graph.segments.indices where !graph.segments[i].footpath {
            curbs[graph.segments[i].road,default:[]].append(i)
        }
        for i in plan.blocks.indices where !occupied[i] && !plan.blocks[i].park {
            let poly = plan.blocks[i].outline
            var best:Frontage?
            for j in poly.indices {
                guard let spans = curbs[poly[j].incoming] else { continue }
                let start = poly[(j+poly.count-1)%poly.count].p
                let delta = poly[j].p-start, length = simd_length(delta)
                guard length>35 else { continue }
                let axis = delta/length
                for index in spans {
                    let e = graph.segments[index]
                    let x = simd_dot(e.a-start,axis), z = simd_dot(e.b-start,axis)
                    let f = Frontage(side:j,lo:max(0,min(x,z)),hi:min(length,max(x,z)))
                    if f.length>(best?.length ?? 35) { best = f }
                }
            }
            if let best { frontages[i] = best }
        }
    }

    /// Triangular kernel with 512 m of support on either side. The 610 m
    /// survey apron keeps the tile boundary from behaving like countryside.
    mutating func include(_ center:Point,area:Double) {
        let q = center/Self.step + Double(Self.half)
        let x = Int(floor(q.x)), y = Int(floor(q.y))
        let weight = area / (512*512)
        for j in y-3...y+4 where j>=0 && j<Self.side {
            let wy = weight*(1-abs(q.y-Double(j))/4)
            for i in x-3...x+4 where i>=0 && i<Self.side {
                mass[j*Self.side+i] += wy*(1-abs(q.x-Double(i))/4)
            }
        }
    }

    func exposure(_ center:Point) -> Double {
        let q = center/Self.step + Double(Self.half)
        let x = Int(floor(q.x)), y = Int(floor(q.y))
        let k = y*Self.side+x
        let top = blend(mass[k],mass[k+1],q.x-Double(x))
        let bottom = blend(mass[k+Self.side],mass[k+Self.side+1],q.x-Double(x))
        return fade(0.90,0.27,blend(top,bottom,q.y-Double(y)))
    }
}
