import simd

/// Keep the original lot's frontage even when the end of a block moves.
/// Only a two-sided replacement of a redundant path may use another road.
struct HomeFrontage {
    private var arms: [[Int]]
    private let graph: CitySurvey.Graph
    private let widths: [Double]
    private let mouths: StreetMouths

    init(_ graph:CitySurvey.Graph, roads:Int, widths:[Double], mouths:StreetMouths) {
        self.graph = graph
        self.widths = widths
        self.mouths = mouths
        arms = Array(repeating:[],count:roads)
        let node = ApproachIndex.node
        var missing = [Int]()
        var ends = [Point:[Int]]()
        for (i,s) in graph.segments.enumerated() {
            if s.footpath && mouths.repeatsSidewalk(s.a,s.b) {
                ends[node(s.a)] = []
                ends[node(s.b)] = []
                missing.append(i)
            } else { arms[s.road].append(i) }
        }
        guard !missing.isEmpty else { return }
        for (i,s) in graph.segments.enumerated() where !s.footpath {
            ends[node(s.a)]?.append(i)
            ends[node(s.b)]?.append(i)
        }
        for i in missing {
            let path = graph.segments[i]
            let a = node(path.a), b = node(path.b)
            let length = simd_distance(a,b)
            for j in ends[a] ?? [] {
                let u = graph.segments[j], p = node(u.a)==a ? node(u.b):node(u.a)
                for k in ends[b] ?? [] {
                    let v = graph.segments[k], q = node(v.a)==b ? node(v.b):node(v.a)
                    guard p==q, simd_distance(a,p)+simd_distance(p,b)<length*1.18 else { continue }
                    arms[path.road].append(contentsOf:[j,k])
                }
            }
        }
    }

    /// Ray-cast outward from the entrance to the finished walk. Allow a
    /// small overlap under the curb, including the far edge on a skew lot.
    func gap(_ road:Int, from door:Point, inward:Point, width:Double, infill:Bool = false) -> Double? {
        var best = 38.0
        for i in arms[road] {
            let s = graph.segments[i], delta = s.b-s.a
            if infill && (s.footpath || widths[i]>=12) { continue }
            let run = simd_length(delta)
            guard run>width else { continue }
            let axis = delta/run, cross = Point(-axis.y,axis.x)
            let cosine = simd_dot(inward,cross)
            guard abs(cosine)>0.62 else { continue }
            let dist = simd_dot(door-s.a,cross)/cosine
            if dist<=0 || dist>best+17 { continue }
            let w = widths[i], sine = simd_dot(inward,axis)
            let outer = w/2+(s.footpath ? 0:w>10 ? 2.3:1.65)
            var t = dist-outer/abs(cosine)
            let along = simd_dot(door-s.a,axis)
            let head = along-t*sine
            guard head>=width/2, head<=run-width/2 else { continue }
            if w>=9.5 {
                let profile = StreetMouths.Profile(start:mouths.cut(s.a,toward:s.b,width:w),
                    finish:mouths.cut(s.b,toward:s.a,width:w,atEnd:true),run:run)
                t += profile.trim(head)/abs(cosine)
            }
            t += 0.35+width*abs(sine)/(2*abs(cosine))
            if t>0.4 && t<best { best = t }
        }
        return best<38 ? best:nil
    }
}
