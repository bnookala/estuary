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

/// A narrow walk across the remaining verge. The porch itself keeps its
/// original projection. The outer end laps under the surveyed sidewalk.
struct EntryWalk {
    let center:Point
    let start, rise, width, depth:Double
    let color, level:Int
    let yaw:Double
    var shrubs = [EntranceGarden.Shrub]()

    func emit(to batch:inout CivicBatch, planted:Bool = true) {
        batch.add("block",center,start-0.36,yaw,width,0.36,depth,color,52,level,rise:rise)
        if planted {
            for s in shrubs {
                batch.add("crown",s.point,s.base,yaw,s.spread,s.height,s.spread,s.color,9,level)
            }
        }
    }

    static func fit(landing:SiteModel.Part, datum:Double, front:Point, axis:Point,
                    offset:Double, span:Double, distance:(Double)->Double?,
                    ground:(Point)->Double, blocked:(Point)->Bool,
                    paved:(Point)->Bool, gardenSeed:UInt32? = nil, facadeWidth:Double = 0) -> EntryWalk? {
        let width = min(2,landing.width)
        let projection = landing.depth/2-landing.position.y
        guard landing.kind==52, landing.position.x==0, projection>0,
              abs(offset)+width/2<=span/2,
              let gap = distance(width), gap<=12 else { return nil }
        let run = gap-projection
        guard run>0.5 else { return nil }
        let inward = Point(-axis.y,axis.x)
        let curb = front-inward*gap, start = ground(curb)+0.18
        let top = datum+landing.y+landing.height-landing.rise/2
        let rise = top-start
        guard abs(rise)<=run*0.07 else { return nil }

        // Test both edges as well as the centre. Only the sidewalk at the
        // end of the walk may overlap it, never an intervening street.
        let steps = Int(ceil(run))
        for i in 0...steps {
            let t = Double(i)/Double(steps)
            let p = curb+inward*(run*t)
            for q in [p-axis*(width/2),p,p+axis*(width/2)] {
                let lift = start+rise*t-ground(q)
                guard lift>=0.05, lift<=0.33, !blocked(q),
                      run*t<0.85 || !paved(q) else { return nil }
            }
        }
        var walk = EntryWalk(center:curb+inward*(run/2),start:start,rise:rise,
                             width:width,depth:run,color:landing.color,level:landing.level,
                             yaw:atan2(axis.y,axis.x))
        if let gardenSeed {
            walk.shrubs = EntranceGarden.fit(seed:gardenSeed,front:front,axis:axis,
                halfWidth:min(facadeWidth/2,span/2-abs(offset)),depth:gap,landing:landing.width,
                ground:ground,blocked:blocked,paved:paved)
        }
        return walk
    }
}
