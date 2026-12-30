import Foundation
import simd

/// The metropolitan catchment is too large to materialize all the rooms,
/// yards and shops in a million parcels. Here one persistent street frontage
/// represents a house, apartment building or a short attached terrace.
enum UrbanFabric {
    private enum Mesh: String {
        case surface, block, crown, residence, tower, gable, hip, mansard, barrel, sawtooth
    }
    private struct Key: Hashable {
        let x, z: Int
        let mesh: Mesh
    }
    private typealias Wall = BlockFrontage.Wall
    private struct Part {
        let origin, size, tint, skew: SIMD4<Float>
    }
    /// One instanced house uses a hip roof with a continuous ridge
    /// instead of a stack of overlapping boxes. The lot sets its pitch.
    static func installMeshes(to bytes: inout Data,directory d: inout Directory) {
        typealias V = SIMD3<Float>
        var data = [Float]()
        func face(_ a: V,_ b: V,_ c: V) {
            var n = simd_normalize(simd_cross(b-a,c-a))
            if simd_dot(n,(a+b+c)/3-V(0,0.38,0))<0 { n = -n }
            for p in [a,b,c] { data.append(contentsOf:[p.x,p.y,p.z,n.x,n.y,n.z,0]) }
        }
        let pos = [V(-0.5,0,-0.5),V(0.5,0,-0.5),V(0.5,0,0.5),V(-0.5,0,0.5)]
        let e = pos.map { $0+V(0,0.74,0) }
        for i in 0..<4 {
            let j = (i+1)%4
            face(pos[i],pos[j],e[i])
            face(e[i],pos[j],e[j])
        }
        let l = V(-0.29,1,0), r = V(0.29,1,0)
        face(e[0],e[1],l); face(l,e[1],r); face(e[1],e[2],r)
        face(e[2],e[3],r); face(r,e[3],l); face(e[3],e[0],l)
        d.meshes["residence"] = .init(offset:bytes.store(data),count:data.count/7)
    }

    /// A wing or an individual roof bay can be closer to the runway
    /// than its parent building. Project both half edges into runway space
    /// and use the lowest clearance anywhere under this footprint.
    static func approachLimit(_ airport:AirportPlan, center:Point, dx:Point, dz:Point) -> Double {
        let p = airport.local(center)
        let extent = simd_abs(airport.local(center+dx)-p) + simd_abs(airport.local(center+dz)-p)
        if airport.family.largeSite {
            var ceiling = Double.infinity
            for r in airport.runways {
                let delta = p - Point(r.x,r.z)
                let side = abs(simd_dot(delta,r.normal)) - simd_dot(extent,simd_abs(r.normal))
                let beyond = abs(simd_dot(delta,r.axis)) - simd_dot(extent,simd_abs(r.axis)) - r.length/2
                if beyond<4800 && side<320+max(0,beyond)*0.14 {
                    ceiling = min(ceiling,airport.elevation+11+max(0,beyond)*0.028)
                }
            }
            return ceiling
        }
        let near = simd_abs(p)-extent
        guard near.y<1220, near.x<7100 else { return .infinity }
        return airport.elevation+11+max(0,near.x-2310)*0.028
    }

    /// Jobs also attract mid-rise strips. Restrict the tallest buildings
    /// to a much narrower ellipse at each employment node. The long axis
    /// models the lakeshore, valley, railway or peninsula that shaped it.
    static func skyline(_ m: MetroScale,_ world: Point,_ u: Point,_ v: Point) -> Double {
        let widths = [770.0,870,660,510,830,755,545,775,825]
        let lengths = [2060.0,810,1060,1230,1050,1220,1380,980,2590]
        let shoulders = [0.29,0.53,0.38,0.42,0.90,0.77,0.53,0.48,0.65]
        var peak = 0.0
        for (i,c) in m.centers.enumerated() {
            let delta = world-c
            if simd_length_squared(delta)>28e6 { continue }
            let x = simd_dot(delta,u)/widths[m.profile], z = simd_dot(delta,v)/lengths[m.profile]
            let strength = i==0 ? 1:i<3 ? shoulders[m.profile]:0.39
            let shape = (x*x+z*z)*(i==0 ? 1:1.91)
            peak = max(peak,strength/(1+shape*shape))
        }
        return peak
    }

    static func emit(_ tile: CruiseColumn,_ map: Landscape,roads: [RoadEdge],addresses: [Address],
                     to bytes: inout Data,directory d: inout Directory) -> Int {
        guard tile.metro.urbanWeight > 0 else {
            if tile.procedural {
                d.streetNetwork = StreetNetworkMap(regional:roads)
                if var regional = d.regionalRail {
                    var civic = CivicBatch()
                    regional.attachApproaches(map:map,network:&d.streetNetwork!,kit:&civic,blocked:{ _ in false })
                    d.regionalRail = regional
                    civic.write(to:&bytes,directory:&d)
                }
            }
            return 0
        }
        let m = tile.metro, origin = tile.origin, half = CruiseColumn.width/2
        let u = Point(cos(m.angle),sin(m.angle)), v = Point(-u.y,u.x)
        let compact = m.profile==4 || m.profile==5
        var mask = RoadReserve()
        mask.airport = tile.airport
        // A public avenue can receive a local street. Reserve the road
        // footprint for crossings and exclude building foundations there.
        var avenue = Clearing()
        var setbacks = Clearing()
        for edge in roads {
            if edge.boulevard {
                let n = max(1,Int(ceil(simd_distance(edge.a,edge.b)/12)))
                for i in 0...n { avenue.reserve(edge.a+(edge.b-edge.a)*(Double(i)/Double(n)),28) }
            } else if tile.procedural {
                // The coarse 40 m routing cells include their eight neighbours.
                // A building setback uses the actual carriageway width instead.
                let r = edge.form.width/2 + (edge.form.tier == .highway ? 24:10)
                let count = max(1,Int(ceil(simd_distance(edge.a,edge.b)/14)))
                for i in 0...count { setbacks.reserve(edge.a+(edge.b-edge.a)*(Double(i)/Double(count)),r) }
            } else { mask.add(edge.a,edge.b) }
        }
        for a in addresses {
            if tile.procedural {
                let big = a.use == .industry || a.use == .civic || a.use == .farm
                setbacks.reserve(a.point,big ? 52:30)
            } else { mask.add(a.point,a.point) }
        }
        for creek in map.creeks {
            for i in stride(from:0.0,to:creek.length,by:32) {
                mask.add(creek.point(i),creek.point(min(creek.length,i+32)))
            }
        }
        // Protect actual developed frontages and recreation grounds.
        // Allow later infill into the empty corners of a town survey.
        var commons = Clearing()
        if tile.procedural {
            for park in d.publicSpaces + d.facilities.map(\.pad) where park.town != nil {
                commons.reserve(park.point(0,0),hypot(park.width,park.depth)*0.5+18)
            }
        }
        func reserved(_ p: Point) -> Bool {
            if mask.contains(p) || commons.contains(p) || setbacks.contains(p) { return true }
            for site in map.activeSites {
                if tile.procedural {
                    let delta = (p-site.center)/Point(site.w,site.d)
                    if simd_length_squared(delta)<0.48 { return true }
                } else if abs(p.x-site.x)<site.w+35 && abs(p.y-site.z)<site.d+35 { return true }
            }
            return false
        }
        func owns(_ p: Point) -> Bool {
            p.x >= -half && p.y >= -half && p.x<half && p.y<half
        }
        // Reconstruct only the narrow off-tile apron needed to complete
        // lots whose streets cross an edge. Never clamp a road to the rim.
        func height(_ p: Point) -> Double {
            if max(abs(p.x),abs(p.y))<=half { return map.ground(p) }
            return map.apronHeight(p)
        }
        var batches = [Key:[Part]](), order = [Key]()
        func add(_ mesh: Mesh,_ p: Point,_ y: Double,_ yaw: Double,_ w: Double,_ h: Double,_ depth: Double,
                 _ material: Int,_ color: Int,_ rise: Double = 0,_ cross: Double = 0,
                 trim:SIMD2<Float> = .zero) {
            let k = Key(x:Int(floor(p.x/1024)),z:Int(floor(p.y/1024)),mesh:mesh)
            if batches[k]==nil { order.append(k) }
            let tint = SIMD4<Float>(Float(color>>16),Float(color>>8 & 255),Float(color & 255),0)/255
            batches[k,default:[]].append(Part(origin:.init(Float(p.x),Float(y),Float(p.y),Float(yaw)),
                size:.init(Float(w),Float(h),Float(depth),Float(material)),tint:tint,
                skew:.init(trim.x,trim.y,Float(rise),Float(cross))))
        }
        var regional = d.regionalRail ?? RegionalRail()
        let rail = MetroRail(tile,map,blocked:{ reserved($0) || regional.near($0) })
        var access = regional.access
        for line in rail.lines {
            for i in line.stops { access.add(line.nodes[i].p) }
        }
        func track(_ p:Point) -> Bool { rail.near(p) || regional.near(p) }
        d.metroRail = rail
        var streets = avenue
        let survey = CitySurvey(tile,map)
        func validStreet(_ a:Point,_ b:Point,_ width:Double) -> Bool {
            // Ground access follows the actual triangle surface. Keep a
            // small grade reserve for re-sampling after junction splits.
            let length = simd_distance(a,b)
            guard length>0.05 else { return true }
            let n = max(1,Int(ceil(length/24)))
            var h = height(a)
            if h<0.65 || (tile.procedural && map.isWet(a)) || reserved(a) || regional.facilities.contains(a) { return false }
            for k in 1...n {
                let p = a+(b-a)*(Double(k)/Double(n))
                let y = height(p)
                if y<0.65 || (tile.procedural && map.isWet(p)) || abs(y-h)>0.067*length/Double(n) || reserved(p) || regional.facilities.contains(p) { return false }
                h = y
            }
            return true
        }
        var graph = CitySurvey.Graph(survey,valid:validStreet,available:{
            !reserved($0) && (!tile.procedural || !map.isWet($0))
        })
        let boulevards = AvenueSurvey(tile.procedural ? roads:[])
        let railSurvey = RailStreetSurvey(regional)
        func validAdjustment(_ a:Point,_ b:Point) -> Bool {
            guard validStreet(a,b,0) else { return false }
            let steps = max(1,Int(ceil(simd_distance(a,b)/10)))
            for i in 0...steps {
                let p = a+(b-a)*(Double(i)/Double(steps))
                if rail.near(p) || railSurvey.protected(p) || railSurvey.deck(p) != nil ||
                    (railSurvey.ceiling(p) ?? .infinity)<height(p)+0.7 { return false }
            }
            return true
        }
        var courtFrontages = TurningCourt.Frontages()
        var altered = Set<Int>()
        var banks = StreetNetworkMap.BankSurvey()
        graph = boulevards.adopt(graph,ground:height,clear:validAdjustment,reserve:&avenue)
        typealias Segment = CitySurvey.Graph.Segment
        var greenways = [(path:Segment,collector:Segment)]()
        if tile.procedural {
            graph = graph.retiringWedges(survey,goods:regional.goods) { greenways.append(($0,$1)) }
            graph = graph.refiningBlocks(survey,clear:validAdjustment,reserve:&avenue,landing:{
                banks.closeToWater(StreetNetworkMap.BankSurvey.cell($0),map:map)
            },changedFrontage:{ altered.insert($0) })
        }
        var civic = CivicBatch()
        if tile.procedural {
            var existingLots = Clearing()
            for a in addresses {
                existingLots.reserve(a.point,a.use == .industry || a.use == .civic ? 44:21)
            }
            d.streetNetwork = StreetNetworkMap(regional:roads,survey:survey,graph:graph,map:map,blocked:{ p in
                // The metro runs on a high viaduct. Reserve its supports
                // against all new roads, just as for the original blocks.
                if rail.station(p) || railSurvey.protected(p) || commons.contains(p) ||
                    existingLots.contains(p) || map.airport?.reserves(p,margin:55)==true { return true }
                // Allow collector approaches into the gaps between the town's
                // actual parcels. Existing street geometry guards against
                // unsplit intersections and a cut through the historic core.
                return map.activeSites.contains {
                    let q = (p-$0.center)/Point($0.w,$0.d)
                    return simd_length_squared(q)<0.14
                }
            },reserve:&avenue,kit:&civic,railDeck:railSurvey.deck,railCeiling:railSurvey.ceiling,
               preciseRail:railSurvey.preciseDeck,crossTown:true,shorelineSurvey:banks)
            if d.regionalRail != nil {
                regional.attachApproaches(map:map,network:&d.streetNetwork!,kit:&civic,blocked:{
                    rail.near($0) || existingLots.contains($0) || commons.contains($0) ||
                    map.airport?.reserves($0,margin:55)==true
                })
                d.regionalRail = regional
            }
            let edits = TurningCourt.plan(survey,graph,d.streetNetwork!,ground:height,blocked:{ p in
                reserved(p) || map.isWet(p) || avenue.contains(p) || track(p) || regional.facilities.contains(p)
            },clear:validAdjustment)
            courtFrontages = d.streetNetwork!.adopt(edits,graph:&graph)
            if !altered.isEmpty { courtFrontages.refresh(altered,graph:graph) }
            streets = avenue
        }
        let courts = d.streetNetwork?.turningCourts ?? []
        var courtEnds = [Point:TurningCourt](), courtGround = Clearing()
        for court in courts {
            let p = court.center, r = court.radius, u = court.axis
            let side = Point(u.y,-u.x)
            let depth = court.depth
            let rise = simd_dot(court.grade,u)*depth, bank = simd_dot(court.grade,side)*r*2
            courtEnds[ApproachIndex.node(p)] = court
            courtGround.reserve(p,r)
            streets.reserve(p,r+2)
            add(.surface,p,height(p)+0.29-rise/2,-atan2(u.x,u.y),2*r,court.streetWidth/2,depth,
                court.industrial ? 60:59,0x535758,rise,bank)

            // Frame a waterside lane on its inland shoulder, keeping the
            // view out along the street. A few sparse inland lanes retain
            // smaller stands. RoadsideTrees fits crowns to the final lots.
            guard !court.industrial else { continue }
            let world = origin+p
            var grove = CitySurvey.Random(state:planKey(world,map.seed ^ 0x273ac51b))
            let rightWet = map.isWet(p+side*58) || map.isWet(p+(u+side)*39)
            let leftWet = map.isWet(p-side*58) || map.isWet(p+(u-side)*39)
            let bankSide = rightWet || leftWet || map.isWet(p+u*58)
            guard bankSide || (grove.draw()<0.25 && m.sample(world,elevation:height(p)).density<0.32),
                  WorldGeography(seed:map.seed).sample(world).arid<0.85 else { continue }
            let right = rightWet == leftWet ? grove.draw()<0.5 : leftWet
            let flank = right ? side : -side
            let count = bankSide ? 3+Int(grove.draw()*3) : 2+Int(grove.draw()*2)
            let start = -3.5*Double(count-1)+grove.draw()*9-2
            for i in 0..<count {
                let offset = flank*(r+6+grove.draw()*6)
                let q = p+offset+u*(start+Double(i)*7+grove.draw()*2)
                guard owns(q), !reserved(q), !track(q), !regional.facilities.contains(q),
                      !avenue.contains(q), height(q)>0.65, !map.isWet(q) else { continue }
                let h = 6+grove.draw()*6
                add(.crown,q,height(q)-0.25,grove.draw()*6.28,h*0.68,h,h*0.68,9,
                    grove.draw()<0.5 ? 0x42592e:0x597140)
            }
        }
        // In the metropolis the local street graph is only available now.
        // Bridge the remaining gap from a concourse or loading lane to a
        // real curb and keep that route clear when grants are occupied.
        for stop in regional.stops where !tile.procedural && (stop.name=="Union" || stop.role == .yard) {
            let origin = stop.passenger ? stop.at(0,-26):stop.at(18,94)
            let out = stop.passenger ? -stop.side:stop.side
            let y = stop.passenger ? height(origin)+0.24:stop.level-0.03
            var choices = [(Double,Point)]()
            for edge in graph.segments {
                let ab = edge.b-edge.a
                let q = edge.a+ab*min(1,max(0,simd_dot(origin-edge.a,ab)/simd_length_squared(ab)))
                let distance = simd_distance(q,origin)
                if distance>320 || distance<6 || simd_dot(q-origin,out)<distance*0.47 { continue }
                if regional.facilities.contains(q) { continue }
                choices.append((distance,q))
            }
            for (_,q) in choices.sorted(by:{ $0.0<$1.0 }).prefix(32) {
                let planner = RoutePlanner(creeks:map.creeks,waterLevel:map.waterLevel,ground:height)
                guard let route = planner.profile([origin,q],start:y,end:height(q)+0.28),
                      !route.usesStructure, route.samples.allSatisfy({ p in
                          !reserved(p.point) && !rail.near(p.point) &&
                          !regional.shops.contains(where:{ simd_distance($0,p.point)<18 })
                      }) else { continue }
                for (a,b) in zip(route.samples,route.samples.dropFirst()) {
                    let u = b.point-a.point
                    let p = (a.point+b.point)/2
                    avenue.reserve(p,11)
                    civic.add("block",p,a.level-0.74,-atan2(u.x,u.y),9,0.74,simd_length(u)+0.16,
                              stop.passenger ? 0xaeaa9e:0x585952,stop.passenger ? 52:5,rise:b.level-a.level)
                }
                break
            }
        }
        let approaches = d.streetNetwork?.collectorApproaches ?? []
        let arterials = d.streetNetwork?.arterialApproaches ?? []
        let broad = Set(arterials.map { graph.segments[$0].road })
        let wider = Set(approaches.map { graph.segments[$0].road })
        var bridgeSetbacks = [Int:Double]()
        func setbackWidth(_ road:Int) -> Double {
            max(broad.contains(road) ? 12.6:0,wider.contains(road) ? 10:0,
                bridgeSetbacks[road] ?? 0,survey.roads[road].width)
        }
        // Open the sidewalk only where a street enters. Follow its
        // bearing from the carriageway to the stop bar on the approach.
        let crossings = AvenueSurvey.Intersections(boulevards,d.streetNetwork)
        for arm in crossings.mouths where owns(arm.landing.point) {
            let h = arm.landing, yaw = -atan2(h.axis.x,h.axis.y)
            let across = Point(h.axis.y,-h.axis.x)*arm.side
            func patch(_ offset:Double,_ shift:Double,_ width:Double,_ run:Double,_ lift:Double,_ color:Int) {
                let along = arm.skew*offset+shift
                let p = h.point+across*offset+h.axis*along
                let y = h.level+lift+h.grade*(along-run/2)
                add(.surface,p,y,yaw,width,1,run,6,color,h.grade*run)
            }
            patch(3.74,0,7.12,10.8+abs(arm.skew)*3,0.058,0x54585c)
            patch(9.2,0,3.86,9.1+abs(arm.skew)*3,0.064,0x505458)
            patch(9.8,-1.7*arm.side,0.39,2.95,0.086,0xd4d2c5)
        }
        for (i,road) in boulevards.roads.enumerated() {
            let center = (road.a+road.b)*0.5
            guard crossings.treeFits(center),let h = road.levels else { continue }
            let axis = simd_normalize(road.b-road.a)
            let side = Point(-axis.y,axis.x)*9.5
            for p in [center-side,center+side] where owns(p) && crossings.treeFits(p) && !track(p) {
                add(.crown,p,(h.x+h.y)/2-0.2,atan2(axis.y,axis.x),8,11,8,9,i%2==0 ? 0x516831:0x385735)
            }
        }
        // Keep regional woodlands. Compete for level, accessible recreation
        // lots independently, so woodland noise never controls public access.
        var candidates = [(Int,Point,Double,Double)]()
        var sites = [Int:PublicSpace]()
        for index in graph.occupied {
            let b = survey.blocks[index], p = b.center
            let f = b.field
            if b.industry || regional.goods(p) || f.density<0.24 || b.park || b.seed%4 != 0 { continue }
            let v = b.outline
            let edges = v.indices.map { j in
                PublicSpace.Edge(a:v[(j+v.count-1)%v.count].p,b:v[j].p,
                                 margin:setbackWidth(v[j].incoming)/2+4)
            }
            let access = edges.contains { $0.margin>=9 }
            guard let park = PublicSpace.fit(edges,center:p,seed:b.seed,jobs:f.jobs,density:f.density,
                ground:height,blocked:{ reserved($0) || avenue.contains($0) || courtGround.contains($0) || track($0) }) else { continue }
            let space = min(1,park.width*park.depth/10000)
            let score = Double(planKey(Point(8,6),b.seed))/4294967296
                + (access ? 0.21:0) + 0.27*space + 0.20*f.density
            candidates.append((index,p,score,491-172*f.density))
            sites[index] = park
        }
        let selected = PublicSpace.winners(candidates)
        var bridgeWidths = [Int:Double]()
        if tile.procedural {
            bridgeWidths = d.streetNetwork?.alignBridges(survey,graph:&graph,parks:selected,
                frontages:&courtFrontages,clear:validAdjustment) ?? [:]
            for (i,width) in bridgeWidths {
                let road = graph.segments[i].road
                bridgeSetbacks[road] = max(bridgeSetbacks[road] ?? 0,width)
            }
        }
        let widths = graph.segments.enumerated().map { i,e -> Double in
            if !courtEnds.isEmpty, let head = courtEnds[ApproachIndex.node(e.a)] ?? courtEnds[ApproachIndex.node(e.b)] {
                return head.streetWidth
            }
            return e.footpath ? 2.7:max(arterials.contains(i) ? 12.6:0,approaches.contains(i) ? 10:0,
                                       bridgeWidths[i] ?? 0,survey.roads[e.road].width)
        }
        let mouths = StreetMouths(graph,widths:widths,network:d.streetNetwork)
        let junctions = TrafficJunctions(graph:graph,widths:widths,mouths:mouths,origin:origin)
        var grades = RoadTraffic.Grades(graph)
        var traffic = RoadTraffic(graph:graph,widths:widths,junctions:junctions,origin:origin) {
            grades.request($0,$1)
        }
        mouths.corners(graph) { arc in
            let p = arc.point, u = arc.outward, r = arc.radius
            guard owns(p) else { return }
            let v = Point(u.y,-u.x)
            let rise = min(0.1398*r,max(-0.1398*r,height(p+u*r)-height(p-u*r)))
            let bank = height(p+v*r)-height(p-v*r)
            add(.surface,p,crossings.height(p,terrain:height(p))+0.256-rise/2,-atan2(u.x,u.y),
                2*r,arc.cosine,2*r,58,0x535758,rise,bank)
        }
        var walks = [Int:[PublicSpace.Edge]]()
        for (i,edge) in graph.segments.enumerated() {
            var a = edge.a, b = edge.b
            let width = widths[i]
            if edge.footpath {
                if mouths.repeatsSidewalk(a,b) { continue }
                let start = mouths.footwayInset(a,toward:b), end = mouths.footwayInset(b,toward:a)
                guard simd_distance(a,b)>start+end+0.5 else { continue }
                let axis = simd_normalize(b-a)
                a += axis*start
                b -= axis*end
                walks[edge.road,default:[]].append(.init(a:a,b:b,margin:width/2))
            }
            var start = mouths.cut(a,toward:b,width:width)
            var finish = mouths.cut(b,toward:a,width:width,atEnd:true)
            if !courtEnds.isEmpty {
                if let head = courtEnds[ApproachIndex.node(a)] {
                    let r = head.depth*0.5-1.75
                    start = .init(negative:r,positive:r)
                }
                if let head = courtEnds[ApproachIndex.node(b)] {
                    let r = head.depth*0.5-1.75
                    finish = .init(negative:r,positive:r)
                }
            }
            let run = simd_distance(a,b)
            if !rail.lines.isEmpty {
                let count = max(1,Int(ceil(run/11)))
                for k in 0...count {
                    let p = a+(b-a)*(Double(k)/Double(count))
                    if rail.near(p) { streets.reserve(p,width/2+2.8) }
                }
            }
            let profile = StreetMouths.Profile(start:start,finish:finish,run:run)
            let n = profile.count
            let step = (b-a)/Double(n)
            let angle = -atan2(step.x,step.y)
            let lateral = Point(cos(angle),sin(angle))*width/2
            let length = run/Double(n)
            var h = crossings.height(a,terrain:height(a))
            for k in 1...n {
                let end = a+step*Double(k), c = end-step/2
                let y = crossings.height(end,terrain:height(end))
                if owns(c) {
                    let bank = height(c+lateral)-height(c-lateral)
                    let lift = max(0.265,height(c)-(h+y)*0.5+0.15)
                    let rise = min(0.0699*length,max(-0.0699*length,y-h))
                    let curb = width>10 ? 4.6:3.3
                    let overlap = 1.3
                    if edge.footpath {
                        add(.surface,c,h+lift,angle,width,1,length+overlap,6,0xab997c,rise,bank)
                    } else {
                        // Carry the two-lane marking across the last collector
                        // block to the bridge, even at exactly ten metres.
                        let marked = width>=10
                        let strip = StreetLighting.Strip(center:c,axis:step/length,
                            level:h+lift+rise/2,rise:rise,bank:bank,length:length+overlap,width:width+curb)
                        grades.fit(strip,segment:i,to:&traffic)
                        var cuts = profile.cuts(from:length*Double(k-1),to:k==n ? run:length*Double(k))
                        // Both approaches can belong to the same short strip.
                        if k==1, let arm = junctions.approach(i,atEnd:false) {
                            cuts.x = StreetLighting.paint(cuts.x,for:arm)
                            strip.install(arm,in:&civic)
                        }
                        if k==n, let arm = junctions.approach(i,atEnd:true) {
                            cuts.y = StreetLighting.paint(cuts.y,for:arm)
                            strip.install(arm,in:&civic)
                        }
                        strip.light(index:k,marked:marked,cuts:&cuts,in:&civic)
                        add(.surface,c,h+lift,angle,width+curb,1,length+overlap,
                            marked ? 43:42,marked ? 0x424648:0x535758,rise,bank,trim:cuts)
                    }
                }
                h = y
            }
        }
        d.traffic = traffic
        let roofs = [0x546777,0x795e52,0x425665,0x97745d,0x4d776b,0x9c4938,0x827566,0xb46546]
        let metal = [0x537280,0x647f79,0x9a6954,0x848988,0xb8ae94]
        let walls = [0xc4b9a5,0xa49a8d,0xe2ddd0,0x9f9d93,0xa48975,0x887c71,0xb4afa5,0xdbd4c3]
        let glass = [0x698691,0x456577,0x679299,0x778891,0x344d5c,0x8c9fa6]
        let edgeSurvey = tile.procedural ? DistrictEdge(survey,graph):nil
        let outskirts = edgeSurvey?.frontages.keys.sorted() ?? []
        var buildings = 0
        var paving = PavementSetbacks()
        if let network = d.streetNetwork, tile.procedural {
            for (i,e) in graph.segments.enumerated() {
                let walk = e.footpath ? 0:(widths[i]>10 ? 2.3:1.65)
                paving.street(e.a,e.b,halfWidth:widths[i]/2+walk)
            }
            for e in roads {
                paving.street(e.a,e.b,halfWidth:e.form.width/2+2.25)
            }
            for (i,e) in network.edges.enumerated() where e.kind == .connector || e.kind == .stationDrive {
                paving.street(e.a,e.b,halfWidth:(network.connectorWidths[i] ?? 7.3)/2+2)
            }
            for court in courts { paving.court(court) }
        }
        let civicPlan = FacilitySite.metro(survey,graph,widths:widths,airport:tile.airport,
            regional:regional,access:access.strength,parks:selected,existing:d.facilities,paving:paving,edge:edgeSurvey,
            setback:setbackWidth,ground:height,blocked:{ p in
                reserved(p) || avenue.contains(p) || courtGround.contains(p) || track(p) ||
                regional.facilities.contains(p) || map.isWet(p)
            })
        var neighbours = BuiltFrontage(civicPlan.blocks.values)
        let frontage = HomeFrontage(graph,roads:survey.roads.count,widths:widths,mouths:mouths)
        func reservedGround(_ p:Point) -> Bool {
            !owns(p) || reserved(p) || track(p) || regional.facilities.contains(p) ||
            courtGround.contains(p) || map.isWet(p)
        }
        func blockedGround(_ p:Point) -> Bool { avenue.contains(p) || reservedGround(p) }
        // The 14 m clearing grid reserves space for buildings and trees.
        // Its stair steps can cut through a garden even on perfectly flat
        // land. Keep the other exclusions and use the actual road edge for turf.
        func lawnBlocked(_ p:Point) -> Bool {
            (avenue.contains(p) && paving.paved(p)) || reservedGround(p)
        }
        // Refinement and turning heads can renumber or replace segments.
        // Landscape only an unchanged pair, using the actual trimmed path.
        for link in greenways {
            let a = link.path, b = link.collector
            guard let i = graph.segments.firstIndex(where:{
                !$0.footpath && $0.road==b.road && $0.a==b.a && $0.b==b.b
            }), let path = walks[a.road]?.first(where:{
                let u = simd_normalize(a.b-a.a), delta = $0.b-$0.a
                return simd_dot(delta,u)>0.99999*simd_length(delta) &&
                       simd_dot($0.a-a.a,u) >= -0.001 && simd_dot(a.b-$0.b,u) >= -0.001 &&
                       abs(simd_dot($0.a-a.a,Point(-u.y,u.x)))<0.001
            }) else { continue }
            let margin = widths[i]/2+(widths[i]>10 ? 2.3:1.65)
            let collector = PublicSpace.Edge(a:b.a,b:b.b,margin:margin)
            GreenwayVerge.emit(path:path,collector:collector,localWidth:survey.roads[a.road].width,
                ground:height,blocked:{ reservedGround($0) || paving.paved($0) },to:&civic)
        }
        func recreation(_ park:PublicSpace, _ block:CitySurvey.Block) {
            d.publicSpaces.append(park)
            if tile.procedural {
                ParkVerge.emit(park,block:block,frontage:frontage,ground:height,blocked:reservedGround,to:&civic,
                               tint:park.use == .square ? 0x779457:nil)
            }
            park.emit(to:&civic,ground:height,blocked:{ reserved($0) || track($0) || paving.contains($0) })
        }
        for blockIndex in graph.occupied + outskirts {
            if civicPlan.blocks[blockIndex] != nil { continue }
            if selected.contains(blockIndex), var park = sites[blockIndex] {
                if owns(park.center) {
                    let paths = survey.blocks[blockIndex].outline.flatMap { walks[$0.incoming] ?? [] }
                    if !paths.isEmpty { park.connectWalks(paths) }
                    recreation(park,survey.blocks[blockIndex])
                }
                continue
            }
            let block = survey.blocks[blockIndex]
            let poly = block.outline, p = block.center
            let f = block.field, world = p+origin
            let remnant = edgeSurvey?.frontages[blockIndex]
            let peak = remnant == nil ? skyline(m,world,u,v)*m.urbanWeight*fade(0.28,0.90,f.jobs):0
            let vertical = [0.33,0.14,0.24,0.21,0.17,0.154,0.25,0.23,0.45][m.profile]
            let landmark = [386.0,294,302,276,255,216,287,304,437][m.profile]
            let heightBias = [0.81,0.55,0.7,0.66,1.12,0.95,0.73,0.76,1.31][m.profile]
            let blockSeed = block.seed
            var rng = CitySurvey.Random(state:block.style)
            func random() -> Double { rng.draw() }
            func pick(_ palette:[Int]) -> Int { palette[Int(random()*Double(palette.count))] }
            let rowColor = pick(roofs)
            let palette = pick(walls)
            let original = block.era==1
            let yard = (original ? 1.2:2.6)+random()*(original ? 2.3:4.8)
            let rhythm = (original ? 0.70:0.88)+random()*0.4
            let vintage = random()
            let industry = block.industry || regional.goods(p)
            let district = Neighborhood.district(industry:industry,jobs:f.jobs,density:f.density,
                historic:original,coastal:height(p)<8)
            let walk = industry ? 0:access.strength(p)
            let nearby = industry || remnant != nil || block.park ?
                (homes:0.0,services:0.0):civicPlan.influence(p)
            // Thin the last few streets irregularly. A station, employment
            // centre or historic main street can still sustain a denser node.
            let exposure = edgeSurvey?.exposure(p) ?? 0
            let demand = max(walk,fade(0.12,0.51,f.jobs),0.42*f.corridor)
            let fringe = remnant == nil ? exposure*(1-0.83*demand):1
            let terrace = fringe<0.55 && !industry && (compact || m.profile==8 || vintage<(original ? 0.51:0.18)) && f.density>0.49
            let grain = f.density+0.18*walk+0.12*nearby.homes+0.12*map.noise(world.x/870,world.y/780)
            let level = (compact ? 1.0:0.69)*f.jobs
            let floors = vintage*2+level*3+0.65*nearby.services
            let edges = poly.indices.map { i -> Wall in
                let a = poly[(i+poly.count-1)%poly.count].p, b = poly[i].p
                let axis = simd_normalize(b-a)
                let road = survey.roads[poly[i].incoming]
                return Wall(a:a,axis:axis,inward:Point(-axis.y,axis.x),length:simd_distance(a,b),
                            margin:setbackWidth(poly[i].incoming)/2+2,age:road.era)
            }
            if block.park {
                let radius = min(140,edges.map { simd_distance($0.a,p) }.max() ?? 0)
                for k in 0..<75 {
                    rng.state = planKey(Point(-1,Double(k)),blockSeed)
                    let t = random(), b = edges[k%edges.count]
                    let q = p+(b.a+b.axis*(b.length*t)-p)*sqrt(random())
                    if !owns(q) || reserved(q) || avenue.contains(q) || track(q) { continue }
                    if edges.contains(where: {simd_dot(q-$0.a,$0.inward)<$0.margin+2}) { continue }
                    let y = height(q)
                    if y<1 || simd_distance(q,p)<min(15,radius*0.12) { continue }
                    let h = 7+random()*13
                    add(.crown,q,y-0.4,t*5,h*0.76,h,h*0.76,9,random()<0.5 ? 0x42592e:0x597140)
                }
                continue
            }
            // Preserve existing paired titles. In a built-up district a
            // later street can also face the old row at a skew.
            let candidates = edges.indices.filter { abs(simd_dot(edges[$0].axis,block.direction))>0.999999 }
            let primary = remnant?.side ?? (candidates.isEmpty ? Array(edges.indices):candidates).max { edges[$0].length<edges[$1].length }!
            let reverse = remnant != nil ? nil:candidates.first { simd_dot(edges[$0].axis,edges[primary].axis) < -0.99999 }
            let infill = tile.procedural && remnant==nil && !industry &&
                BlockFrontage.urban(density:f.density,jobs:f.jobs,walk:walk,fringe:fringe)
            let extra = infill && reverse==nil ? BlockFrontage.secondStreet(edges,primary:primary):nil
            let alternative = infill && reverse==nil && extra==nil ?
                BlockFrontage.vacantSide(edges,primary:primary):nil
            var sharedCourt = StreetCourt()
            let before = buildings
            for side in [primary,reverse ?? extra?.side ?? alternative].compactMap({ $0 }) {
                if side==alternative && buildings != before { continue }
                let edge = edges[side], axis = edge.axis, normal = edge.inward
                let secondary = extra?.side==side
                var parcel = edges
                if let extra, secondary { parcel.append(extra.limit) }
                let angle = atan2(axis.y,axis.x)
                if edge.length<19 { continue }
                let row = Double(side)
                rng.state = planKey(Point(row,-1),blockSeed)
                let main = edge.age<=1
                // Concentrate shopfronts and flats on the walk to a public
                // entrance. A quiet street behind a school keeps its houses.
                let activity = industry || remnant != nil ? CivicFrontage.Activity() :
                    civicPlan.frontage.activity(poly[side].incoming,from:edge.a,to:poly[side].p)
                let baseStoreys = 1+floor(floors+1.5*activity.shops)
                let service = nearby.services*(main ? 0.14:0.04)+0.54*activity.shops
                let commercial = 0.26*walk+0.68*peak+0.28*f.jobs+(main ? 0.21:0.035)*f.corridor
                let shop = industry || (remnant == nil && random()<(commercial+service)*(1-0.6*activity.homes))
                let typical = industry ? 50.0:shop ? 24.0:terrace ? 16.5:compact ? 19:24
                let pressure = industry ? 0.2:shop ? 0.25+0.48*f.jobs:0.025+0.12*f.jobs
                let inset = edge.margin+(shop || terrace ? 1.35:yard)+fringe*(1+4*vintage)
                let depthLimit = reverse.map { rear in
                    let opposite = edges[side==primary ? rear:primary]
                    return simd_dot(opposite.a-edge.a,normal)*0.5-1.0
                } ?? BlockFrontage.singleDepth
                let streetLine = edge.a+normal*inset
                // Intersect the frontage with each of the other setbacks.
                // A diagonal corner takes real land out of the adjacent lots.
                var (lo,hi) = courtFrontages.range(poly[side].incoming,from:edge.a,along:axis,
                                                  lo:remnant?.lo ?? 0,hi:remnant?.hi ?? edge.length)
                if hi-lo<6 { continue }
                for wall in parcel {
                    let k = simd_dot(axis,wall.inward)
                    let distance = wall.margin-simd_dot(streetLine-wall.a,wall.inward)
                    if k>0.001 { lo = max(lo,distance/k) }
                    if k < -0.001 { hi = min(hi,distance/k) }
                }
                let pitch = typical*rhythm*(1+fringe*(industry ? 0.13:0.52))
                let grants = CitySurvey.frontage(hi-lo,pitch:pitch,pressure:pressure*(1-fringe),seed:rng.state)
                // One building of lookahead. A rejected grant is not a
                // neighbour, and the last lot never sees around a corner.
                var previous:StreetWallSetback.Neighbour?
                var pending:((StreetWallSetback.Neighbour?) -> Void)?
                for grant in grants {
                    rng.state = grant.id
                    let midpoint = lo+(grant.lo+grant.hi)*0.5
                    let streetLife = max(activity.homes,activity.shops)
                    let live = min(1,0.32+grain*1.22+0.15*streetLife) *
                        (1-fringe*(0.35+0.29*vintage)*(1-0.6*streetLife))
                    // A dedicated spur is evidence of occupied lots, even
                    // in an otherwise sparse subdivision. Let vacancies fall
                    // towards the through road before emptying the last row.
                    let service = courtFrontages.access(poly[side].incoming,at:edge.a+axis*midpoint)
                    let occupancy = service == nil ? live:max(live,industry ? 0.92:0.85)
                    guard random()<occupancy else {
                        // Some titles remain as orchards and wooded gardens.
                        // Use only the interior of this grant, away from rails,
                        // new connectors and neighbouring street corners.
                        if fringe>0.07 && random()<fringe*0.83 {
                            for _ in 0..<3 {
                                let t = midpoint+(random()-0.5)*grant.span*0.64
                                let distance = inset+random()*16+3
                                let q = edge.a+axis*t+normal*distance
                                if distance>depthLimit-4 || !owns(q) || track(q) || reserved(q)
                                    || avenue.contains(q) || map.isWet(q) || height(q)<1 { continue }
                                if parcel.contains(where:{ simd_dot(q-$0.a,$0.inward)<$0.margin+4 }) { continue }
                                let h = 7+random()*7
                                add(.crown,q,height(q)-0.4,angle,h*0.68,h,h*0.68,9,random()<0.5 ? 0x455d34:0x667847)
                            }
                        }
                        continue
                    }
                    let replacement = grant.parents>1
                    let tower = shop && !industry && random()<vertical*peak*(replacement ? 0.99:original ? 0.19:0.52)
                    let heightZone = max(peak,0.66*f.jobs)*heightBias*m.urbanWeight
                    let slot = grant.span
                    let tight = terrace || shop || replacement
                    let share = tight ? 0.9+0.09*random():0.61+0.24*random()
                    var wide = min(slot*share,tower ? 48:industry ? 69:replacement ? 52:shop ? 39:23)
                    var start = streetLine+axis*midpoint
                    let setback = tight ? random()*0.62:random()*2.2
                    var depth = depthLimit-inset
                    for wall in parcel {
                        let k = simd_dot(normal,wall.inward)
                        if k>=0 { continue }
                        let clearance = simd_dot(start-wall.a,wall.inward)-wall.margin
                            - abs(simd_dot(axis,wall.inward))*wide/2
                        depth = min(depth,clearance/(-k))
                    }
                    depth -= setback
                    var corner = false
                    if depth<8, infill, !tower, service==nil,
                       let fitted = BlockFrontage.corner(parcel,start:start,axis:axis,normal:normal,
                                                         width:wide,setback:setback,limit:depthLimit-inset) {
                        (start,wide,depth) = fitted
                        corner = true
                    }
                    if depth<8 || wide<6 { continue }
                    let maxDepth = industry ? 55.0:shop || replacement ? 40:terrace ? 23:21
                    var deep = min(depth*(tight ? 0.79+random()*0.19:0.64+random()*0.24),maxDepth)
                    var foot = start+normal*(deep/2+setback)
                    if !owns(foot) { continue }
                    let originalDepth = deep
                    if tile.procedural {
                        guard let pad = paving.fit(.init(center:foot,width:wide,depth:deep),along:axis,
                                                   lotDepth:remnant == nil ? depth:deep),
                              owns(pad.center) else { continue }
                        // Charge the retreat to this grant's remaining garden
                        // before considering a rear service yard or tree.
                        depth -= max(0,simd_dot(pad.center-foot,normal)+(deep-pad.depth)*0.5)
                        foot = pad.center
                        wide = pad.width
                        deep = pad.depth
                    }
                    if reserved(foot) || avenue.contains(foot) { continue }
                    let dx = axis*wide/2, dz = normal*deep/2
                    if secondary || corner || side==alternative {
                        // A historic boundary may now face a path or a
                        // retired section. Require a curb at the actual door.
                        let door = foot-dz
                        guard let gap = frontage.gap(poly[side].incoming,from:door,inward:normal,width:3,infill:true),
                              gap<14 else { continue }
                        let curb = door-normal*gap
                        let approach = (door+curb)/2
                        if !owns(curb) || track(approach) || map.isWet(approach) ||
                           reserved(approach) || avenue.contains(approach) ||
                           regional.facilities.contains(approach) ||
                           abs(height(door)-height(curb))>0.07*gap { continue }
                    }
                    if remnant != nil {
                        // Only the face along the surviving curb has access.
                        // Verify foundations and the short driveway separately
                        // because this block failed the whole-block survey.
                        let curb = edge.a+axis*midpoint
                        let checks = [foot-dx-dz,foot+dx-dz,foot+dx+dz,foot-dx+dz,
                                      curb+normal*(inset*0.5),start,foot]
                        if checks.contains(where:{ reserved($0) || avenue.contains($0) || track($0)
                            || map.isWet($0) || regional.facilities.contains($0) }) { continue }
                        if abs(height(start)-height(curb))>inset*0.07 { continue }
                    }
                    if tile.procedural {
                        if map.isWet(foot) || map.isWet(foot-dx-dz) || map.isWet(foot+dx-dz)
                            || map.isWet(foot+dx+dz) || map.isWet(foot-dx+dz) { continue }
                        // Adjacent grants own disjoint spans on a convex block.
                        // Check the complete rotated footprint at acute corners.
                        if parcel.contains(where:{ wall in
                            let reach = abs(simd_dot(dx,wall.inward))+abs(simd_dot(dz,wall.inward))
                            return simd_dot(foot-wall.a,wall.inward)-reach < wall.margin-0.001
                        }) { continue }
                    }
                    if !rail.lines.isEmpty || !regional.links.isEmpty {
                        let left: Point = foot-dx, right: Point = foot+dx
                        let corners: [Point] = [left-dz,right-dz,left+dz,right+dz]
                        let bounds: [Point] = [foot]+corners+[left,right,foot-dz,foot+dz]
                        if bounds.contains(where:regional.near) { continue }
                        if bounds.contains(where:rail.near) {
                            // Retain the cadastral footprint as a paved arcade
                            // or a planted verge below an elevated alignment.
                            let a = height(foot-dx-dz), b = height(foot+dx-dz)
                            let c = height(foot+dx+dz), e = height(foot-dx+dz)
                            let rise = (c+e-a-b)/2, bank = (c+b-a-e)/2
                            let base = (a+b+c+e)/4+0.106-rise/2
                            if max(a,b,c,e)-min(a,b,c,e)<1.7 {
                                let civicSite = rail.station(foot)
                                let color = civicSite ? 0xc0b6a2:0x8a9b6d
                                civic.add("surface",foot,base,angle,wide,1,deep,color,civicSite ? 52:4,
                                          rise:rise,bank:bank)
                                if min(wide,deep)>13 {
                                    let q = foot-dz*0.68
                                    if !rail.near(q) {
                                        civic.add("crown",q,height(q)-0.24,angle,7.8,10,7.8,0x5b7c47,9)
                                        civic.add("bench",q+axis*3.3,height(q)+0.16,angle,2.4,1.3,1.1,0x6a4e36,0,1)
                                    }
                                }
                            }
                            continue
                        }
                    }
                    let h0 = height(foot-dx-dz), h1 = height(foot+dx-dz)
                    let h2 = height(foot+dx+dz), h3 = height(foot-dx+dz)
                    let low = min(h0,h1,h2,h3), high = max(h0,h1,h2,h3)
                    if low<1 || high-low>3.6 { continue }
                    var h = industry ? 7+random()*9:3.2*(baseStoreys+floor(random()*1.58))+0.5
                    let apartment = shop || replacement || (fringe<0.58 && grain>0.55 && random()<f.jobs*0.6+(compact ? 0.31:0.08))
                    if apartment && !industry {
                        let addition = replacement ? 5.0:1.0
                        h = 7+floor(random()*random()*(addition+heightZone*14)+baseStoreys*0.6)*3.25
                    }
                    if !industry && !tower {
                        // Inherited low houses persist between larger, newer
                        // buildings. Heights are still capped by the airfield.
                        let floors = apartment ? 3+Double(blockSeed%4):1
                        h += floor(walk*floors+0.5)*3.25
                    }
                    if !apartment && !industry && fringe>0.12 {
                        h = min(h,3.7+3.2*floor(1.15+vintage*1.95-1.1*fringe))
                    }
                    if tower { h = 46+pow(random(),2.28)*(landmark-46)*(0.28+0.72*peak) }
                    if !tower && (secondary || corner || side==alternative) {
                        h = min(h,BlockFrontage.roofLimit(width:wide,depth:deep,storeys:baseStoreys,jobs:f.jobs))
                    }
                    var ceiling = Double.infinity
                    if let airport = tile.airport {
                        ceiling = approachLimit(airport,center:foot,dx:dx,dz:dz)-high
                        if ceiling<5 { continue }
                        h = min(h,ceiling)
                    }
                    let material = tower ? (random()<0.71 ? 2:40):apartment ? 19:41
                    let paint = tower ? pick(glass):apartment ?
                        (random()<0.44 && !replacement ? palette:pick(walls)):(random()<0.55 ? rowColor:pick(roofs))
                    let residence = !apartment && !industry && (rng.state & 3 != 0)
                    let roofKey = planKey(.zero,grant.id ^ 0xdb82cc31)
                    let finish = industry ? metal[Int((roofKey>>8)%UInt32(metal.count))]:
                        (roofKey & 32 == 0 ? rowColor:roofs[Int((roofKey>>8)%UInt32(roofs.count))])
                    // A full street wall can survive when the upper
                    // building steps back. Keep every stage inside its lot.
                    let stepped = tower && h>92 && min(wide,deep)>15 && random()<0.64
                    // On shallow or very steep grants the single-mesh home
                    // still fits. Keep the major volumes of a composed house
                    // in the same distant-city bake as its neighbours.
                    let detached = !tight && !industry && !apartment
                    if !industry {
                        neighbours.record(foot,floors:Int((h/3.25).rounded()),home:detached)
                    }
                    // A setback or clipped corner may shift a foundation within
                    // its grant. Both kinds of garden must use the same boundary.
                    let titleOffset = simd_dot(foot-edge.a,axis)-midpoint
                    let streetGrant = StreetCourt.Interval(lo: -slot/2-titleOffset,hi:slot/2-titleOffset)
                    let title = reverse == nil ? nil:streetGrant
                    if infill {
                        sharedCourt.lots.append(.init(center:foot,axis:axis,width:wide,depth:deep,
                            road:poly[side].incoming,seed:grant.id,
                            urban:service==nil && !detached && h>=8,
                            title:title,rearDepth:reverse == nil || service != nil ? nil : depth-deep,
                            detached:detached))
                    }
                    let use: BuildingUse
                    if industry { use = .workshop }
                    else if tower { use = .office }
                    else if shop { use = .shop }
                    else if apartment { use = .apartment }
                    else { use = tight ? .townhouse:.house }
                    let style = FacadeStyle.make(use:use,neighborhood:district,seed:grant.id,streetSeed:block.style)
                    let current = StreetWallSetback.Neighbour(center:foot,width:wide,height:h)
                    pending?(current)
                    pending = nil
                    var garageX: Double?
                    if detached && deep>=7 && h<=10.5 && high-low<1.1 {
                        let green = service==nil ? HomeGarden.footway(walks[poly[side].incoming],
                            from:foot-dz,inward:normal,width:wide):nil
                        let home = SiteModel.house(width:wide,depth:deep,seed:grant.id ^ 0x55ac719b,
                                                   height:h,roof:paint,wall:style.color.rgb,style:style,allowsGarage:green==nil)
                        garageX = home.garageX
                        let end = foot-dz+axis*(garageX ?? home.entryX)
                        let apron = garageX==nil ? 1.65:3.3
                        func approachGap() -> Double? {
                            let road = poly[side].incoming
                            if garageX != nil {
                                return frontage.gap(road,from:end,inward:normal,width:apron,streetOnly:true)
                            }
                            // A path may cross one end of a house, while
                            // the front door still faces the next local curb.
                            return frontage.pedestrianGap(road,from:end,inward:normal,width:apron,
                                                         walks:walks,existingAccess:true)
                        }
                        if service==nil, remnant==nil, let gap = approachGap() {
                            let start = end-normal*gap
                            let mid = (start+end)/2
                            let bank = height(mid+axis*apron/2)-height(mid-axis*apron/2)
                            let rise = height(end)-height(start)
                            let steps = max(2,Int(ceil(gap/5)))
                            // Stay inside this grant's side boundaries. Recheck
                            // the entire run when the curb moves across a verge.
                            let reach = abs(simd_dot(end-edge.a,axis)-midpoint)+apron/2
                            if reach<=grant.span/2 && abs(rise)<=gap*0.07 && abs(bank)<=apron*0.07 &&
                                (1..<steps).allSatisfy({ i in
                                    let t = Double(i)/Double(steps)
                                    let p = start+normal*(gap*t)
                                    return !reserved(p) && !track(p) && !map.isWet(p) && !avenue.contains(p)
                                        && abs(height(p)-height(start)-rise*t)<0.14
                                }) {
                                civic.add("surface",mid,height(start)+0.16,angle,apron,1,gap+0.12,
                                          0xbdb6a0,6,1,rise:rise,bank:bank)
                                if infill || green != nil {
                                    HomeGarden.emit(front:foot-dz,axis:axis,width:wide,home:home,foundation:high,
                                        road:poly[side].incoming,frontage:frontage,paving:paving,
                                        parcel:parcel,title:title,footway:green,frontWall:side,ground:height,
                                        blocked:green==nil ? blockedGround:lawnBlocked,to:&civic)
                                }
                            }
                        }
                        for part in home.parts {
                            let q = foot+axis*part.position.x+normal*part.position.y
                            let base = part.y==0 ? low-0.23:high+part.y
                            let size = part.height+high+part.y-base
                            if part.level==0, let mesh = Mesh(rawValue:part.mesh) {
                                add(mesh,q,base,angle+part.yaw,part.width,size,
                                    part.depth,part.kind,part.color,trim:part.wall)
                            } else {
                                civic.add(part.mesh,q,base-part.rise/2,angle+part.yaw,part.width,size,
                                          part.depth,part.color,part.kind,part.level,rise:part.rise,trim:part.wall)
                            }
                        }
                    } else if stepped {
                        let ledge = min(38,h*(0.14+0.18*random()))
                        let shoulder = h*(0.64+0.22*random())
                        let scale = 0.79+0.16*random()
                        let rear = normal*deep*(1-scale)*0.34
                        let stone = original && random()<0.56
                        let shell = stone ? palette:style.color.rgb
                        let skin = stone ? 19:material
                        add(.tower,foot,low-0.23,angle,wide,ledge+high-low+0.23,deep,19,palette,trim:style.encoded())
                        add(.tower,foot+rear,high+ledge-0.1,angle,wide*scale,shoulder-ledge+0.1,deep*scale,skin,shell,trim:style.encoded(door:false))
                        add(.tower,foot+rear,high+shoulder-0.1,angle,wide*scale*0.84,h-shoulder+0.1,deep*scale*0.84,skin,shell,trim:style.encoded(door:false))
                    } else {
                        let shopTrim: SiteModel?
                        if apartment && !tower && service==nil {
                            var draw = activity.shops
                            if draw==0 && infill && shop && h<=38 && activity.homes==0 {
                                draw = ShopFront.streetActivity(jobs:f.jobs,walk:walk,corridor:f.corridor,
                                    main:main,width:wide,relief:high-low) { x in
                                    frontage.gap(poly[side].incoming,from:foot-dz+axis*x,
                                                 inward:normal,width:1,infill:true)
                                }
                            }
                            shopTrim = ShopFront.model(width:wide,depth:deep,height:h,ceiling:ceiling,
                                activity:draw,shop:shop,joined:replacement,seed:grant.id)
                        } else { shopTrim = nil }
                        shopTrim?.emit(to:&civic,center:foot,yaw:angle,datum:high)
                        let fittedShop = shop && shopTrim != nil
                        let sky = tower || h>44
                        let shell: Mesh = sky ? .tower:residence ? .residence:.block
                        let hip = shell == .residence
                        let untrimmed = shopTrim==nil
                        func emitShell(_ transition:StreetWallSetback?) {
                            let walls = (transition?.wall ?? h)+high-low+0.23
                            let front = foot-dz
                            func blockedEntry(_ q:Point) -> Bool {
                                reservedGround(q) || parcel.indices.contains { j in
                                    let wall = parcel[j]
                                    return j != side && simd_dot(q-wall.a,wall.inward)<wall.margin
                                }
                            }
                            // A single row still has separate frontage grants
                            // even without a facing row to define back yards.
                            // Keep the court and corner reservations in infill.
                            let gardenTitle = infill ? nil:streetGrant
                            var path:EntryWalk?
                            // Near geometry is reserved for clear, level frontages.
                            // The painted version keeps the remaining city cheap.
                            var relief = false
                            if !sky && !hip && !fittedShop && grant.id%9==0 && high-low<0.45 && remnant==nil && service==nil {
                                let gap = min(2,simd_dot(front-edge.a,normal)-edge.margin)
                                let curb = front-normal*gap
                                if gap>0.75 && !blockedGround(curb) && !paving.contains(curb)
                                    && !parcel.contains(where:{ wall in
                                        simd_dot(curb-wall.a,wall.inward)-abs(simd_dot(dx,wall.inward))<wall.margin-0.001
                                    }) {
                                    var strip = SiteModel(width:wide,depth:gap*2,seed:grant.id)
                                    strip.frontage(style,x:0,z:0,width:wide,height:walls,projection:gap,sparse:true,
                                                   entryRise:height(front)-low+0.43)
                                    strip.emit(to:&civic,center:front,yaw:angle,datum:low-0.23,minimumLevel:1)
                                    if tile.procedural, !industry, let slab = strip.parts.first {
                                        path = EntryWalk.fit(landing:slab,datum:low-0.23,front:front,axis:axis,
                                            offset:titleOffset,span:grant.span,distance:{ width in
                                                frontage.pedestrianGap(poly[side].incoming,from:front,
                                                    inward:normal,width:width,walks:walks,existingAccess:true)
                                            },ground:height,blocked:blockedEntry,paved:paving.paved,
                                            gardenSeed:detached || shop ? nil:grant.id,facadeWidth:wide,
                                            title:gardenTitle,row:block.style)
                                    }
                                    relief = true
                                }
                            }
                            let kind = industry ? 13:(!hip && material==41 ? 12:material)
                            let finishPlan = transition.map { _ in
                                SteppedRoof(street:block.style,parcel:grant.id,neighborhood:district)
                            }
                            let streetDoor = !fittedShop
                            let facade = style.encoded(door:streetDoor,rails:!relief,hip:hip)
                            // The ground-floor shader puts a single door at the
                            // centre of the -Z wall. Connect it with one near
                            // strip, leaving paved courts to supply their own access.
                            if tile.procedural, streetDoor, !relief,
                               shell == .block, use == .apartment || use == .townhouse,
                               !shop, untrimmed, service==nil, remnant==nil, high-low<0.30 {
                                path = EntryWalk.fitPainted(style:style,front:front,axis:axis,
                                    offset:titleOffset,span:grant.span,distance:{ width in
                                        frontage.pedestrianGap(poly[side].incoming,from:front,
                                                               inward:normal,width:width,walks:walks)
                                    },ground:height,blocked:blockedEntry,paved:paving.paved)
                                path?.garden(front:front,axis:axis,
                                    halfWidth:min(wide/2,grant.span/2-abs(titleOffset)),title:gardenTitle,
                                    seed:grant.id,row:block.style,district:district,
                                    ground:height,blocked:blockedEntry,paved:paving.paved)
                            }
                            if let path {
                                if infill { sharedCourt.entries.append((foot,path)) }
                                else { path.emit(to:&civic) }
                            }
                            add(shell,foot,low-0.23,angle,wide,walls,deep,kind,hip ? paint:style.color.rgb,
                                trim:finishPlan?.trim(facade,.ledge) ?? facade)
                            var roofCenter = foot, roofWidth = wide, roofDepth = deep
                            if let step = transition, let finishPlan {
                                let upper = foot+axis*step.side+normal*step.rear
                                let trim = style.encoded(upper:true)
                                if let stack = ApartmentStack.fit(step,height:h,seed:roofKey) {
                                    func emit(_ v:ApartmentStack.Volume) {
                                        let p = upper+axis*v.x+normal*v.z
                                        add(.block,p,high+v.bottom,angle,v.width,v.top-v.bottom,
                                            v.depth,kind,style.color.rgb,
                                            trim:finishPlan.trim(trim,v.top<h && v.bottom==step.wall ? .terrace:.roof))
                                    }
                                    emit(stack.crown)
                                    for wing in stack.wings { emit(wing) }
                                    roofCenter = upper+axis*stack.crown.x
                                    roofWidth = stack.crown.width
                                    if let deck = stack.terrace, roofKey%3 != 0,
                                       let garden = ShoulderGarden.model(width:deck.width,depth:deck.depth,seed:roofKey) {
                                        garden.emit(to:&civic,center:upper+axis*deck.x+normal*deck.z,
                                                    yaw:angle+(deck.facesRear ? .pi:0),datum:high+deck.level,minimumLevel:1)
                                    }
                                } else {
                                    add(.block,upper,high+step.wall,angle,step.width,h-step.wall,
                                        step.depth,kind,style.color.rgb,trim:finishPlan.trim(trim,.roof))
                                    roofCenter = upper
                                    roofWidth = step.width
                                }
                                roofDepth = step.depth
                            }
                            // A hip is already part of a residence. Give other
                            // low buildings one cap, clipped to the flight limit.
                            if shell == .block && !replacement && untrimmed && ceiling-h>0.7,
                               let form = RoofForm.urban(seed:roofKey,industrial:industry,apartment:apartment,
                                                        original:original,height:h),
                               let mesh = Mesh(rawValue:form.rawValue) {
                                let w = roofWidth, d = roofDepth, roof = roofCenter
                                let rise = form.rise(span:min(w,d),limit:min(ceiling-h,3.8,h*0.36),seed:roofKey)
                                let turn = d>w ? Double.pi/2:0
                                add(mesh,roof,high+h,angle+turn,max(w,d),rise,min(w,d),3,finish)
                            }
                            if replacement && !tower && h>10 && h+1.8<ceiling {
                                // Each former title retains its own roof volume.
                                let bay = roofWidth/Double(grant.parents)
                                for k in 0..<grant.parents {
                                    let roof = ShopFront.roofBay(width:bay,depth:roofDepth,height:h,ceiling:ceiling,
                                                                 seed:grant.id,index:k,industrial:industry)
                                    let center = roofCenter+axis*((Double(k)+0.5)*bay-roofWidth/2)+normal*roof.shift
                                    if industry && h<=29 {
                                        add(.barrel,center,high+h,angle + .pi/2,deep,1.75,bay,3,finish)
                                        continue
                                    }
                                    let turn = roof.pitched && roof.width<roof.depth
                                    add(roof.pitched ? .gable : (h>44 ? .tower:.block),center,high+h-0.05,turn ? angle + .pi/2:angle,
                                        turn ? roof.depth:roof.width,roof.height,turn ? roof.width:roof.depth,
                                        roof.pitched ? 3:6,roof.color)
                                }
                            }
                        }
                        if infill && apartment && !sky && service==nil && untrimmed &&
                           wide>=13 && deep>=14 && h>=16 {
                            // Resolve the cornice once the next surviving
                            // footprint is known. Roof bays use the same cut.
                            pending = { [previous] next in
                                emitShell(StreetWallSetback.fit(center:foot,axis:axis,width:wide,depth:deep,
                                    height:h,streetFloors:baseStoreys,previous:previous,next:next))
                            }
                        } else {
                            emitShell(nil)
                        }
                    }
                    previous = current
                    buildings += 1
                    if let street = service {
                        let freight = street.head.industrial && industry
                        let apron = min(wide*0.68,freight ? 9.5:3.3)
                        let offset = garageX ?? ((wide-apron)*0.32*(grant.id & 1 == 0 ? 1.0:-1))
                        let sign = offset<0 ? -1.0:1
                        let door = foot-dz+axis*offset
                        if let gap = street.driveway(from:door,inward:normal) {
                            let curb = door-normal*gap, rise = height(door)-height(curb)
                            let mid = (curb+door)/2, side = axis*apron/2
                            let bank = height(mid+side)-height(mid-side)
                            if abs(rise)<=0.07*gap && abs(bank)<=0.07*apron &&
                               !track(mid) && !map.isWet(mid) && !avenue.contains(mid) {
                                add(.surface,mid,height(curb)+0.16,angle,apron,1,gap+0.24,6,
                                    freight ? 0x95948f:0xb2ab9c,rise,bank)
                                let tree = foot-dz-axis*(wide*sign*0.29)-normal*min(4,gap/2)
                                if !freight && gap>6 && wide>13 && grant.id%3 != 0 &&
                                   !reserved(tree) && !track(tree) && !map.isWet(tree) {
                                    add(.crown,tree,height(tree)-0.22,angle,5.1,6+Double(grant.id%4),5.1,9,0x546d3b)
                                }
                            }
                        }
                    }
                    if tower {
                        let trim = pick(walls)
                        if !stepped && random()<0.68 && wide*1.07<slot && deep*1.06<depth {
                            let podium = min(14,h*0.24)
                            add(.tower,foot,low-0.25,angle,wide,podium+high-low,deep,19,trim,trim:style.encoded())
                        }
                        if h>86 && h+min(21,h*0.093)<ceiling && random()<0.58 {
                            let cap = min(21,h*0.093)
                            add(.tower,foot,high+h-0.1,angle,wide*0.62,cap,deep*0.52,40,paint)
                            if h>190 && h+cap+0.139*h<ceiling && random()<0.37 {
                                add(.tower,foot,high+h+cap-0.2,angle,2.3,0.139*h,2.3,6,0xd5d0c2)
                            }
                        } else if h+4<=ceiling {
                            add(.tower,foot,high+h-0.1,angle,wide*0.38,4,deep*0.47,6,trim)
                        }
                    }
                    if (industry || shop) && deep==originalDepth && depth-deep>8 && wide>12 {
                        let space = min(13,depth-deep-1)
                        let court = foot+normal*(deep+space)/2
                        let slope = height(court+normal*space/2)-height(court-normal*space/2)
                        let bank = height(court+dx)-height(court-dx)
                        if abs(slope)<0.59 && abs(bank)<1.0 && !track(court) && !avenue.contains(court) {
                            if infill { sharedCourt.lots[sharedCourt.lots.count-1].loading = space }
                            civic.add("surface",court,height(court)+0.135-slope/2,angle,wide,1,space,
                                      industry ? 0x777672:0x989388,53,1,rise:slope,bank:bank)
                        }
                    }
                    // Recheck the rear strip after the pavement pass. A
                    // rotated or clipped foundation has less garden left.
                    var planted = false
                    let spare = min(22,depth-deep-0.65)
                    if detached && spare>=5.5 && wide>=7 && remnant==nil &&
                        grant.id%3 != 0 && ceiling>=10 {
                        let yard = foot+normal*(deep/2+0.35+spare/2)
                        if let pad = paving.fit(.init(center:yard,width:wide,depth:spare),along:axis),
                           pad.width>=7, pad.depth>=5.5 {
                            let x = axis*pad.width/2, z = normal*pad.depth/2, c = pad.center
                            let clear = [c,c-x-z,c+x-z,c+x+z,c-x+z].allSatisfy { q in
                                owns(q) && !track(q) && !map.isWet(q) && !reserved(q) &&
                                !avenue.contains(q) && !regional.facilities.contains(q) &&
                                parcel.allSatisfy { simd_dot(q-$0.a,$0.inward)>=$0.margin }
                            }
                            planted = clear && SiteModel.plantYard(pad,axis:axis,seed:grant.id,
                                                                  ground:height,to:&civic)
                            if planted && infill { sharedCourt.lots[sharedCourt.lots.count-1].recordTurf(pad) }
                        }
                    }
                    if tile.procedural && detached && remnant==nil && ceiling>=10 &&
                       f.density>=0.28 && fringe<0.65 && depth-deep>=(infill && service==nil && reverse != nil ? 6.65:10.65) {
                        let lawn = GardenEdge.emit(center:foot,axis:axis,width:wide,depth:deep,spare:depth-deep-0.65,
                                        seed:grant.id,planted:planted,paving:paving,ground:height,blocked:{ q in
                            blockedGround(q) || parcel.contains { simd_dot(q-$0.a,$0.inward)<$0.margin }
                        },to:&civic)
                        if infill, let lawn { sharedCourt.lots[sharedCourt.lots.count-1].recordTurf(lawn) }
                    }
                    if infill && detached && service==nil && reverse != nil {
                        HomeGarden.sides(center:foot,axis:axis,width:wide,depth:deep,spare:depth-deep,
                                         offset:titleOffset,span:slot,seed:grant.id,paving:paving,
                                         ground:height,blocked:{ q in
                            blockedGround(q) || parcel.contains { simd_dot(q-$0.a,$0.inward)<$0.margin }
                        },to:&civic)
                    }
                    if planted { continue }
                    if !industry && !shop && depth-deep>7 && random()<0.75 {
                        let tree = foot+normal*(deep*0.5+4.3)
                        // The lot owns its garden even if its tree
                        // extends just past the square boundary.
                        if !avenue.contains(tree) && !track(tree) {
                            if infill { sharedCourt.trees.append(tree) }
                            add(.crown,tree,height(tree)-0.3,angle,8.8,7+random()*7,8.8,9,random()>0.5 ? 0x44603a:0x5d743e)
                        }
                    }
                }
                pending?(nil)
            }
            if infill {
                sharedCourt.emit(edges:edges,frontage:frontage,paving:paving,ground:height,
                           blocked:blockedGround,to:&civic)
                CornerGarden.emit(sharedCourt,block:block,frontage:frontage,paving:paving,ground:height,
                                  blocked:blockedGround,lawnBlocked:lawnBlocked,to:&civic)
            }
        }
        // A walk may enter the building setback of a connector. The pad
        // itself must pass the exact finished-pavement intersection test.
        for block in survey.vacant where owns(block.center) && !regional.goods(block.center) {
            if let park = BlockGreen.fit(block,paving:paving,setback:setbackWidth,
                                         ground:height,blocked:reservedGround) {
                recreation(park,block)
            }
        }
        // Resolve civic silhouettes only after the neighbouring lots are
        // built. Preserve survey order for deterministic draw buffers.
        for id in graph.occupied {
            guard var site = civicPlan.blocks[id] else { continue }
            site.adapt(to:neighbours)
            d.facilities.append(site)
            let model = site.emit(to:&civic,ground:height)
            if tile.procedural {
                CivicVerge.emit(site,model:model,block:survey.blocks[id],frontage:frontage,ground:height,
                                blocked:blockedGround,lawnBlocked:lawnBlocked,to:&civic,paving:paving)
            }
        }
        // Keep towers, podiums and caps together until full haze.
        for k in order {
            let parts = batches[k]!
            d.draws.append(.init(x:Float(k.x*1024+512),z:Float(k.z*1024+512),mesh:k.mesh == .tower ? "block":k.mesh.rawValue,
                level:0,offset:bytes.store(parts),count:parts.count,global:false,skyline:k.mesh == .tower))
        }
        rail.emit(streets,ground:height,kit:&civic,bytes:&bytes,directory:&d)
        civic.write(to:&bytes,directory:&d)
        return buildings
    }
}
