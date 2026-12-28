import Foundation
import simd

/// The survey predates the houses. Each convex grant carries the identity
/// of the road on each boundary, even after a later street cuts it in two.
struct CitySurvey {
    struct Vertex {
        let p: Point
        let incoming: Int
    }
    typealias Polygon = [Vertex]
    struct Block {
        let outline: Polygon
        let seed: UInt32
        let era: Int
        let direction: Point
        let field: MetroScale.Sample
        let center: Point
        let style: UInt32
        let park, industry: Bool
    }
    struct Road {
        let width: Double
        let era: Int
        let axis: Point
    }
    struct Grant {
        let lo,hi: Double
        let id: UInt32
        let parents: Int
        var span: Double { hi-lo }
    }
    struct Random {
        var state: UInt32
        mutating func draw() -> Double {
            state &+= 0x6d2b79f5
            var t = state
            t = (t ^ (t>>15)) &* (t | 1)
            t ^= t &+ ((t ^ (t>>7)) &* (t | 61))
            return Double(t ^ (t>>14))/4294967296
        }
    }

    // Grants of a common vintage share a building line and a family of
    // widths. Later owners can assemble adjoining grants, keeping the
    // surviving identities stable when another building changes.
    static func frontage(_ length:Double, pitch:Double, pressure:Double, seed:UInt32) -> [Grant] {
        var rng = Random(state:seed), cuts = [0.0]
        guard length>9 else { return [] }
        var rhythm = pitch
        while true {
            if cuts.count==1 || rng.draw()<0.26 { rhythm = pitch*(0.77+0.49*rng.draw()) }
            let step = max(9.0,rhythm*(0.79+0.43*rng.draw()))
            let head = cuts.last!
            if head+step+pitch*0.58>=length { break }
            cuts.append(head+step)
        }
        cuts.append(length)
        var grants = [Grant]()
        var i = 0
        while i+1<cuts.count {
            let id = planKey(Point(Double(i),7),seed)
            var n = 1
            if i+2<cuts.count && rng.draw()<pressure && cuts[i+2]-cuts[i]<70 {
                n = 2
                if i+3<cuts.count && rng.draw()<pressure*0.69 && cuts[i+3]-cuts[i]<72 { n = 3 }
            }
            grants.append(Grant(lo:cuts[i],hi:cuts[i+n],id:id,parents:n))
            i += n
        }
        return grants
    }

    static func cut(_ poly:Polygon, normal:Point, offset:Double, street:Int) -> Polygon {
        guard var a = poly.last else { return [] }
        var da = simd_dot(a.p,normal)-offset
        var result = Polygon()
        result.reserveCapacity(poly.count+1)
        for b in poly {
            let db = simd_dot(b.p,normal)-offset
            if (da<=0) != (db<=0) {
                let p = a.p+(b.p-a.p)*(da/(da-db))
                result.append(Vertex(p:p,incoming:da<=0 ? b.incoming:street))
            }
            if db<=0 { result.append(b) }
            a = b
            da = db
        }
        return result
    }

    private var boundaries = [SIMD4<Int>:Int]()
    private(set) var roads = [Road]()
    private(set) var blocks = [Block]()
    // Skipped titles are evidence of vacant land only. They cannot vote
    // for roads, take a building grant or change subdivision randomness.
    private(set) var vacant = [Block]()
    private mutating func road(_ width:Double,_ era:Int,_ axis:Point) -> Int {
        roads.append(Road(width:width,era:era,axis:axis))
        return roads.count-1
    }

    // A bisector is shared by the old settlements on either side. Its key
    // is independent of enumeration order, clipping and tile ownership.
    private mutating func boundary(_ x:Int,_ z:Int,_ i:Int,_ j:Int,axis:Point) -> Int {
        let key = i>x || (i==x && j>z) ? SIMD4(x,z,i,j):SIMD4(i,j,x,z)
        if let id = boundaries[key] { return id }
        // Some shared boundaries were lanes between fields. Only a
        // subset became wide streets, even after the land filled in.
        let rank = planKey(Point(Double(key.z),Double(key.w)),
                           planKey(Point(Double(key.x),Double(key.y)),0x4f3a8e01))
        let id = road(rank%5<2 ? 12.6:rank%5==2 ? 9.5:7.2,0,axis)
        boundaries[key] = id
        return id
    }

    private func range(_ poly:Polygon,_ n:Point) -> (Double,Double) {
        var a = Double.infinity, b = -Double.infinity
        for v in poly { let q = simd_dot(v.p,n); a = min(a,q); b = max(b,q) }
        return (a,b)
    }

    /// Parallel lines describe one particular land survey. A later
    /// subdivision may terminate on either side in different positions.
    private mutating func divide(_ poly:Polygon,_ normal:Point,_ step:Double,_ width:Double,
                                 _ era:Int,_ rng:inout Random,aligned:Bool = false) -> [Polygon] {
        let (lo,hi) = range(poly,normal)
        let span = hi-lo
        guard span>1.52*step else { return [poly] }
        let count = max(2,Int((span/step).rounded()))
        var tail = poly, parts = [Polygon]()
        for index in 1..<count {
            let f = (Double(index)+(rng.draw()-0.5)*(aligned ? 0.11:0.47))/Double(count)
            let d = lo+span*f
            let id = road(width,era,Point(-normal.y,normal.x))
            let part = Self.cut(tail,normal:normal,offset:d,street:id)
            if part.count>=3 { parts.append(part) }
            tail = Self.cut(tail,normal:-normal,offset:-d,street:id)
        }
        if tail.count>=3 { parts.append(tail) }
        return parts
    }

    /// A surveyor may stake one transverse street across several strips.
    /// Give both sides the same identifier so the graph retains X junctions.
    private mutating func crossings(_ piece: Polygon, _ bands: [Polygon], _ normal: Point,
                                    _ spacing: Double, _ rng: inout Random) -> [Polygon] {
        let (lo,hi) = range(piece,normal)
        let count = Int(((hi-lo)/spacing).rounded())
        if count<2 { return bands }
        var cells = bands
        for j in 1..<count {
            let d = lo+(Double(j)+(rng.draw()-0.5)*0.18)*(hi-lo)/Double(count)
            let id = road(7.6,2,Point(-normal.y,normal.x))
            let n = cells.count
            for i in 0..<n {
                let (a,b) = range(cells[i],normal)
                guard a+10<d && d<b-10 else { continue }
                let old = cells[i]
                cells[i] = Self.cut(old,normal:normal,offset:d,street:id)
                cells.append(Self.cut(old,normal:-normal,offset:-d,street:id))
            }
        }
        return cells
    }

    /// A subdivision inherits one governing frontage. An early estate
    /// follows an existing boundary, while a market quarter faces the
    /// nearest centre. Each straight survey persists to the next collector.
    private static func frontageAngle(_ poly:Polygon, _ fallback:Double) -> Double {
        var longest = 0.0, theta = fallback
        for i in poly.indices {
            let delta = poly[(i+1)%poly.count].p-poly[i].p
            let length = simd_length_squared(delta)
            // Opposite edges can be equal. Retain the first when the
            // difference is only roundoff from a different tile origin.
            if length>longest+0.0001 {
                longest = length
                theta = atan2(delta.y,delta.x)
            }
        }
        return theta
    }

    /// Four passes: early catchment boundaries, the route to the old job
    /// centre, municipal surveys and individual local subdivision.
    init(_ tile:CruiseColumn, _ map:Landscape) {
        self.init(metro:tile.metro,origin:tile.origin,worldSeed:map.seed,
                  procedural:tile.procedural,height:map.apronHeight)
    }

    /// The flight atlas can consume each block as soon as it is surveyed.
    /// Only the street-level graph needs to retain all of the polygons.
    init(metro:MetroScale, origin:Point, worldSeed:UInt32, procedural:Bool,
         height:(Point)->Double, visit:((Block,[Road])->Void)? = nil) {
        let extent = CruiseColumn.width/2
        let relief = RegionalRelief(seed:worldSeed)
        let profile = metro.profile, compact = profile==4 || profile==5
        let formal = profile==0 || profile==7
        let pitch = [1960.0,1720,1280,1410,1190,1320,1150,1810,1580][profile]
        let variance = [0.076,0.33,0.44,0.40,0.57,0.38,0.59,0.23,0.26][profile]
        let seed = planKey(metro.center,worldSeed)
        let q = (origin-metro.center)/pitch
        let reach = (extent+pitch*2.3)/pitch
        func site(_ x:Int,_ z:Int) -> Point {
            var r = Random(state:planKey(Point(Double(x),Double(z)),seed))
            return metro.center-origin + (Point(Double(x),Double(z))+Point(r.draw()-0.5,r.draw()-0.5)*0.91)*pitch
        }
        let halo = 610.0
        if visit == nil {
            blocks.reserveCapacity(46000)
            roads.reserveCapacity(42000)
        }
        for z in Int(floor(q.y-reach))...Int(ceil(q.y+reach)) {
            for x in Int(floor(q.x-reach))...Int(ceil(q.x+reach)) {
                let s = site(x,z)
                if max(abs(s.x),abs(s.y))>extent+pitch*1.65+halo { continue }
                // The atlas only needs road widths for one estate at a
                // time. Widths on shared boundaries come from stable keys.
                if visit != nil {
                    boundaries.removeAll(keepingCapacity:true)
                    roads.removeAll(keepingCapacity:true)
                }
                let state = planKey(Point(Double(x),Double(z)),seed ^ 0xa61d47c3)
                var r = Random(state:state)
                let delta = pitch*2
                var poly = [Vertex(p:s-Point(delta,delta),incoming:-1),
                            Vertex(p:s+Point(delta,-delta),incoming:-1),
                            Vertex(p:s+delta,incoming:-1),
                            Vertex(p:s+Point(-delta,delta),incoming:-1)]
                for j in z-3...z+3 {
                    for i in x-3...x+3 where i != x || j != z {
                        let p = site(i,j)
                        let n = p-s
                        if simd_length_squared(n)>7.5*pitch*pitch { continue }
                        let id = boundary(x,z,i,j,axis:simd_normalize(Point(-n.y,n.x)))
                        poly = Self.cut(poly,normal:n,offset:simd_dot((p+s)/2,n),street:id)
                    }
                }
                guard poly.count>=3 && !poly.contains(where:{$0.incoming<0}) else { continue }
                let east = range(poly,Point(1,0)), south = range(poly,Point(0,1))
                if east.0>extent+halo || east.1 < -extent-halo || south.0>extent+halo || south.1 < -extent-halo { continue }
                let spine = metro.spine(at:origin+s)
                let field = metro.sample(origin+s)
                var estates = [poly]
                if spine.influence>0.43 {
                    let axis = Point(cos(spine.bearing),sin(spine.bearing))
                    let n = Point(-axis.y,axis.x)
                    let d = simd_dot(spine.point-origin,n)
                    let reach = range(poly,n)
                    if reach.0+190<d && d<reach.1-190 {
                        let id = road(15,0,axis)
                        estates = [Self.cut(poly,normal:n,offset:d,street:id),
                                   Self.cut(poly,normal:-n,offset:-d,street:id)]
                    }
                }
                // One local survey can inherit a rail or riverward
                // alignment without mirroring that turn across the city.
                for zone in estates {
                    let c = zone.reduce(Point.zero) { $0+$1.p }/Double(zone.count)
                    let g = Point(height(c+Point(160,0))-height(c-Point(160,0)),
                                  height(c+Point(0,160))-height(c-Point(0,160)))/320
                    let direction = metro.angle
                    var theta = direction
                    let town = metro.centers.min {
                        simd_distance_squared(origin+c,$0)<simd_distance_squared(origin+c,$1)
                    } ?? metro.center
                    let market = town-origin-c
                    let marketInfluence = fade(6000,1200,simd_length(market))
                    let charter = procedural ? (formal ? 0.43:0.13) : (formal ? 0.78:0.21)
                    let formalSurvey = r.draw()<charter
                    let radial = procedural && !formalSurvey && r.draw()<0.13+0.57*marketInfluence
                    if radial {
                        theta = atan2(market.y,market.x)
                    } else if procedural && !formalSurvey && r.draw()<0.46 {
                        theta = Self.frontageAngle(zone,direction)
                    } else if !formalSurvey {
                        theta += (field.bearing-direction).remainder(dividingBy:.pi/2)*0.54
                        theta += (r.draw()-0.5)*1.42*variance
                        if spine.influence>0.57 && r.draw()<0.72 {
                            theta += (spine.bearing-theta).remainder(dividingBy:.pi/2)*0.92
                        }
                    }
                    let slope = simd_length(g)
                    if slope>0.018 {
                        let contour = atan2(g.x,-g.y)
                        theta += (contour-theta).remainder(dividingBy:.pi/2)*fade(0.018,0.061,slope)
                    }
                    if slope>0.032 {
                        if abs(simd_dot(g,Point(cos(theta),sin(theta))))>abs(simd_dot(g,Point(-sin(theta),cos(theta)))) {
                            theta += .pi/2
                        }
                    } else if r.draw()<(formal ? 0.19:0.41) { theta += .pi/2 }
                    let axis = Point(cos(theta),sin(theta))
                    let across = Point(-axis.y,axis.x)
                    let lean = (r.draw()-0.5)*(formalSurvey ? 0:0.43)
                    let cross = simd_normalize(axis+across*lean)
                    let spacing = (compact ? 79.0:94.0)*(0.87+0.35*r.draw())
                    let stretch = (compact ? 156.0:193.0)*(0.8+0.48*r.draw())
                    let colony = r.draw()<0.36 && !formalSurvey && !radial
                    let ribbons: [Polygon]
                    if colony {
                        ribbons = divide(zone,cross,stretch*(2.2+1.5*r.draw()),12.8,1,&r)
                    } else {
                        ribbons = divide(zone,across,spacing*(3.6+2*r.draw()),11.3,1,&r)
                    }
                    for ribbon in ribbons {
                        // Early grants cluster along the first trading routes.
                        // Younger subdivisions grow out from these markets.
                        let early = spine.influence>0.46 && spine.generation<=1
                        let generation = r.draw()<(early ? 0.74:0.32) ? 1:2
                        let style = r.state
                        let main = colony ? [ribbon]:divide(ribbon,cross,stretch*2.9,10.2,1,&r)
                        // Separate owners redevelop entire groups of plots
                        // together. Keep their shared frontage straight even
                        // when ownership or lot orientation changes next door.
                        let renewal = procedural && generation==2 && !formalSurvey
                        let campus = renewal && r.draw()<0.16
                        let narrow = procedural && generation==1 && r.draw()<0.36
                        let depth = spacing*(campus ? 1.55:narrow ? 0.84:1)
                        let module = stretch*(campus ? 1.31:narrow ? 0.83:1)
                        for piece in main {
                            var bearing = theta
                            if radial && slope<0.036 {
                                let middle = piece.reduce(Point.zero) { $0+$1.p }/Double(piece.count)
                                let view = town-origin-middle
                                let turn = (atan2(view.y,view.x)-theta).remainder(dividingBy:.pi/2)
                                bearing += max(-0.47,min(0.47,turn))
                            } else if renewal && slope<0.025 && r.draw()<0.43 {
                                let inherited = Self.frontageAngle(piece,theta)
                                bearing = inherited + (r.draw()<0.42 ? .pi/2:0)
                            }
                            let local = bearing==theta ? axis:Point(cos(bearing),sin(bearing))
                            let normal = Point(-local.y,local.x)
                            let transverse = bearing==theta ? cross:simd_normalize(local+normal*lean)
                            let bands = divide(piece,normal,depth,compact ? 6.7:7.5,generation,&r,aligned:formalSurvey)
                            var pieces = [Polygon]()
                            if r.draw()<(formalSurvey ? 0.91:early ? 0.23:0.46) {
                                pieces = crossings(piece,bands,transverse,module,&r)
                            } else {
                                for band in bands {
                                    let tilt = formalSurvey ? 0:(r.draw()-0.5)*(procedural ? 0.34:0.15)
                                    let secondary = simd_normalize(transverse+normal*tilt)
                                    pieces += divide(band,secondary,module,6.7,2,&r)
                                }
                            }
                            for outline in pieces {
                                let blockSeed = r.state
                                let keep = r.draw()
                                let landscape = r.draw(), reuse = r.draw()
                                let center = outline.reduce(Point.zero){$0+$1.p}/Double(outline.count)
                                if max(abs(center.x),abs(center.y))>extent+halo { continue }
                                let h = height(center)
                                if h<0 || h>480 { continue }
                                let grad = Point(height(center+Point(45,0))-height(center-Point(45,0)),
                                                 height(center+Point(0,45))-height(center-Point(0,45)))/90
                                let f = metro.sample(origin+center,elevation:h,slope:simd_length(grad))
                                if f.density<0.08 { continue }
                                let wp = origin+center
                                let estate = relief.noise(wp.x/870,wp.y/780)
                                let skipped = keep>=fade(0.05,0.51,f.density+0.115*estate)*0.978
                                if skipped && (visit != nil || !procedural || f.density<0.58 || f.jobs<0.18) { continue }
                                var area = 0.0
                                for k in outline.indices {
                                    let p = outline[k].p-center, t = outline[(k+1)%outline.count].p-center
                                    area += p.x*t.y-p.y*t.x
                                }
                                if area<2300 || outline.indices.contains(where: {
                                    simd_distance_squared(outline[$0].p,outline[($0+1)%outline.count].p)<0.0001
                                }) { continue }
                                let grove = relief.noise(wp.x/555,wp.y/444+49)
                                let green = grove>0.72+landscape*0.06 || area<6000
                                let freight = (estate < -0.51 || f.corridor>0.88 && reuse<0.37) && f.jobs<0.44
                                let block = Block(outline:outline,seed:blockSeed,era:generation,direction:local,
                                                  field:f,center:center,style:style,park:green,industry:freight)
                                if let visit { visit(block,roads) }
                                else if !skipped { blocks.append(block) }
                                else if !freight && area<46_000 { vacant.append(block) }
                            }
                        }
                    }
                }
            }
        }
    }
}

extension CitySurvey {
    /// Stage a real junction graph before any triangles are emitted.
    /// Collinear lots reference the original line. Sweep both sides of
    /// that line together to split it at every later T, without doubling
    /// the road or carrying it through an unoccupied gap.
    struct Graph {
        struct Segment {
            let a,b:Point
            let road:Int
            let component:Int
            let footpath:Bool
        }
        private struct Event {
            let t: Double
            let delta, block: Int
            let p: Point
        }
        let segments: [Segment]
        let occupied: [Int]
        let components: [Int]
        init(segments:[Segment], occupied:[Int], components:[Int]) {
            self.segments = segments
            self.occupied = occupied
            self.components = components
        }

        init(_ plan:CitySurvey, valid:(Point,Point,Double)->Bool, available:(Point)->Bool) {
            var events = [[Event]](repeating:[],count:plan.roads.count)
            var rows = [Int]()
            var parent = Array(plan.blocks.indices)
            var size = [Int](repeating:1,count:parent.count)
            func root(_ i:Int) -> Int {
                var j = i
                while parent[j] != j { parent[j] = parent[parent[j]]; j = parent[j] }
                return j
            }
            func join(_ i:Int,_ j:Int) {
                let a = root(i), b = root(j)
                guard a != b else { return }
                if size[a]<size[b] { parent[a]=b; size[b]+=size[a] }
                else { parent[b]=a; size[a]+=size[b] }
            }
            for (index,block) in plan.blocks.enumerated() where available(block.center) {
                let poly = block.outline
                var ok = true, a = poly.last!.p
                for v in poly {
                    if !valid(a,v.p,plan.roads[v.incoming].width) { ok = false; break }
                    a = v.p
                }
                guard ok else { continue }
                rows.append(index)
                for v in poly {
                    let id = v.incoming
                    let axis = plan.roads[id].axis
                    let lo = simd_dot(a,axis), hi = simd_dot(v.p,axis)
                    let sign = lo<hi ? 1:-1
                    events[id].append(Event(t:lo,delta:sign,block:index,p:a))
                    events[id].append(Event(t:hi,delta:-sign,block:index,p:v.p))
                    a = v.p
                }
            }
            var splits = [Segment]()
            splits.reserveCapacity(rows.count*3)
            for id in events.indices where !events[id].isEmpty {
                var line = events[id]
                line.sort { $0.t<$1.t }
                var previous = line[0], open = 0, parks = 0
                for event in line {
                    if open>0 || event.t-previous.t<0.001 {
                        join(previous.block,event.block)
                        if open>0 && event.t-previous.t>0.001 {
                            // Two facing park grants can share a pedestrian
                            // path. Retain all collectors and private access.
                            let path = open==2 && parks==2 && plan.roads[id].width<9 && plan.roads[id].era>0
                            splits.append(Segment(a:previous.p,b:event.p,road:id,component:previous.block,
                                                  footpath:path))
                        }
                    }
                    if plan.blocks[event.block].park { parks += event.delta }
                    open += event.delta
                    previous = event
                }
            }
            var connected = Set<Int>()
            for s in splits where !s.footpath && plan.roads[s.road].width>=10 { connected.insert(root(s.component)) }
            // Avoid single isolated loops in open country. The district
            // edge or an original collector must serve every retained block.
            func served(_ id:Int) -> Bool {
                let k = root(id)
                return size[k]>1 && connected.contains(k)
            }
            segments = splits.compactMap { s in
                guard served(s.component) else { return nil }
                return Segment(a:s.a,b:s.b,road:s.road,component:root(s.component),footpath:s.footpath)
            }
            occupied = rows.filter(served)
            components = occupied.map(root)
        }
    }
}
