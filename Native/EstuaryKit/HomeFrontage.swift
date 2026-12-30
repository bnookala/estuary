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
    func gap(_ road:Int, from door:Point, inward:Point, width:Double, infill:Bool = false,
             streetOnly:Bool = false) -> Double? {
        var best = 38.0
        for i in arms[road] {
            let s = graph.segments[i], delta = s.b-s.a
            if (s.footpath && (streetOnly || infill)) || (infill && widths[i]>=12) { continue }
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

    /// A width change can pull the sidewalk inside the conservative
    /// pavement envelope. Before retrying a rejected walk, prove that the
    /// full tip lies on the footway of its own street, clear of the lanes.
    func sidewalk(_ road:Int, at tip:Point, inward:Point, width:Double) -> PublicSpace.Edge? {
        let across = Point(inward.y,-inward.x)
        for i in arms[road] {
            let s = graph.segments[i], w = widths[i]
            guard !s.footpath else { continue }
            let run = simd_distance(s.a,s.b)
            guard run>width else { continue }
            let along = (s.b-s.a)/run, cross = Point(-along.y,along.x)
            let cosine = simd_dot(cross,inward)
            guard abs(cosine)>0.62 else { continue }
            let side = cosine<0 ? -cross:cross
            let outer = w/2+(w>10 ? 2.3:1.65)
            let profile = w<9.5 ? nil:StreetMouths.Profile(start:mouths.cut(s.a,toward:s.b,width:w),
                finish:mouths.cut(s.b,toward:s.a,width:w,atEnd:true),run:run)
            var fits = true
            for x in [-width/2,0,width/2] {
                let delta = tip+across*x-s.a, station = simd_dot(delta,along)
                let d = simd_dot(delta,side)+(profile?.trim(station) ?? 0)
                if station<0 || station>run || d>outer+0.00001 || d<w/2+0.1 {
                    fits = false
                    break
                }
            }
            if fits { return .init(a:s.a,b:s.b,margin:outer) }
        }
        return nil
    }

    /// A door on an existing home can face a greenway. Only its rendered
    /// span is usable, after removing redundant paths and trimming junctions.
    /// This walk does not establish street frontage for new lots or shops.
    func pedestrianGap(_ road:Int, from door:Point, inward:Point, width:Double,
                       walks:[Int:[PublicSpace.Edge]], existingAccess:Bool = false) -> Double? {
        let street = gap(road,from:door,inward:inward,width:width,
                         infill:!existingAccess,streetOnly:true)
        guard let paths = walks[road] else { return street }
        var best = street
        for path in paths {
            if let reach = Self.pathGap(path,from:door,inward:inward,width:width) {
                best = min(best ?? reach,reach)
            }
        }
        return best
    }

    static func pathGap(_ path:PublicSpace.Edge, from door:Point, inward:Point, width:Double) -> Double? {
        let delta = path.b-path.a, run = simd_length(delta)
        guard run>width else { return nil }
        let u = delta/run, v = Point(-u.y,u.x)
        let cosine = simd_dot(inward,v), c = abs(cosine)
        guard c>0.62 else { return nil }
        let distance = simd_dot(door-path.a,v)/cosine - path.margin/c
        guard distance>0 else { return nil }

        // On skew lots the two sides of the approach reach the path
        // at different distances. Keep both intersections and the
        // entire overlapping end within the trimmed path.
        let sine = simd_dot(inward,u), half = width/2
        let head = simd_dot(door-path.a,u)-distance*sine
        let lap = 0.35+half*abs(sine)/c
        let end = head-lap*sine
        guard min(head,run-head)>=half/c, min(end,run-end)>=half*c,
              lap*c+half*abs(sine)<=2*path.margin else { return nil }
        return distance+lap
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
    var planting = [EntrancePlot]()

    func emit(to batch:inout CivicBatch, planted:Bool = true) {
        batch.add("block",center,start-0.36,yaw,width,0.36,depth,color,52,level,rise:rise)
        if planted {
            for plot in planting { plot.emit(yaw:yaw,level:level,to:&batch) }
            for s in shrubs {
                let leaf = s.companion(yaw:yaw)
                batch.add("crown",leaf.point,leaf.base,yaw+1.1,leaf.spread,leaf.height,leaf.spread,leaf.color,9,level)
                batch.add("crown",s.point,s.base,yaw,s.spread,s.height,s.spread,s.color,9,level)
            }
        }
    }

    static func fit(landing:SiteModel.Part, datum:Double, front:Point, axis:Point,
                    offset:Double, span:Double, distance:(Double)->Double?,
                    ground:(Point)->Double, blocked:(Point)->Bool,
                    paved:(Point)->Bool, gardenSeed:UInt32? = nil, facadeWidth:Double = 0,
                    title:StreetCourt.Interval? = nil, row:UInt32? = nil) -> EntryWalk? {
        let width = min(2,landing.width)
        let projection = landing.depth/2-landing.position.y
        guard landing.kind==52, landing.position.x==0, projection>0,
              abs(offset)+width/2<=span/2,
              let gap = distance(width), gap<=12 else { return nil }
        let top = datum+landing.y+landing.height-landing.rise/2
        guard var walk = connect(front:front,axis:axis,width:width,gap:gap,projection:projection,
                                  top:top,color:landing.color,level:landing.level,
                                  ground:ground,blocked:blocked,paved:paved) else { return nil }
        if let gardenSeed {
            let half = min(facadeWidth/2,span/2-abs(offset))
            walk.shrubs = EntranceGarden.fit(seed:gardenSeed,front:front,axis:axis,
                halfWidth:half,depth:gap,landing:landing.width,ground:ground,blocked:blocked,paved:paved)
            // A narrow porch can have space for grass even when a shrub
            // group would crowd the landing. Match painted residential doors.
            if !walk.shrubs.isEmpty || (row != nil && gap>=3.6 && half>=3) {
                walk.planting = EntrancePlot.fit(shrubs:walk.shrubs,front:front,axis:axis,
                    halfWidth:half,gap:gap,landing:landing.width,seed:gardenSeed,
                    ground:ground,blocked:blocked,paved:paved,title:title,row:row)
            }
        }
        return walk
    }

    /// A door painted on the wall has no porch. Run directly to its sill,
    /// without adding a second slab or a stack of projecting facade parts.
    static func fitPainted(style:FacadeStyle, front:Point, axis:Point, offset:Double, span:Double,
                           distance:(Double)->Double?, ground:(Point)->Double,
                           blocked:(Point)->Bool, paved:(Point)->Bool) -> EntryWalk? {
        let width = style.entrance == .plain || style.entrance == .porch ? 1.5 : 2.0
        guard style.entrance != .shopfront, abs(offset)+width/2<=span/2,
              let gap = distance(width), gap>=1.2, gap<=10 else { return nil }
        return connect(front:front,axis:axis,width:width,gap:gap,projection:0,
                       top:ground(front)+0.15,color:style.darkTrim ? 0xb1a797:0xc6bcaa,
                       level:2,ground:ground,blocked:blocked,paved:paved)
    }

    /// A deep residential approach can share the grass colour of its row
    /// even when the neighbouring door has a modelled landing. Keep short
    /// thresholds clear and vary the planting independently of the city RNG.
    mutating func garden(front:Point, axis:Point, halfWidth:Double, title:StreetCourt.Interval?,
                         seed:UInt32, row:UInt32, district:Neighborhood,
                         ground:(Point)->Double, blocked:(Point)->Bool, paved:(Point)->Bool) {
        guard depth>=3.6, halfWidth>=3 else { return }
        let key = planKey(.zero,seed ^ 0x97bd32f1)
        let lush = district == .garden || district == .residential
        if (key&7) < (lush ? 3:2) {
            shrubs = EntranceGarden.fit(seed:seed,front:front,axis:axis,
                halfWidth:halfWidth,depth:depth,landing:width,
                ground:ground,blocked:blocked,paved:paved)
        }
        planting = EntrancePlot.fit(shrubs:shrubs,front:front,axis:axis,halfWidth:halfWidth,
            gap:depth,landing:width,seed:seed,ground:ground,blocked:blocked,paved:paved,
            title:title,row:row)
    }

    private static func connect(front:Point, axis:Point, width:Double, gap:Double, projection:Double,
                                top:Double, color:Int, level:Int, ground:(Point)->Double,
                                blocked:(Point)->Bool, paved:(Point)->Bool) -> EntryWalk? {
        let run = gap-projection
        guard run>0.5 else { return nil }
        let inward = Point(-axis.y,axis.x)
        let curb = front-inward*gap, start = ground(curb)+0.18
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
        return EntryWalk(center:curb+inward*(run/2),start:start,rise:rise,
                         width:width,depth:run,color:color,level:level,yaw:atan2(axis.y,axis.x))
    }
}
