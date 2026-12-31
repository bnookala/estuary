import Foundation
import simd

/// A coastal survey made after the city has been laid out. Follow the actual
/// triangle/sea intersections, including sheltered bays and small islands.
enum Waterfront {
    struct Summary {
        var urbanMetres = 0.0, wildMetres = 0.0
        var piers = 0, parasols = 0, boulders = 0, approaches = 0
        var gardens = 0, courts = 0, kiosks = 0
        var walkSite: Point?, pierSite: Point?, wildSite: Point?
        var pierAxis: Point?
    }
    static func sand(_ world: Point, map: Landscape) -> Double {
        fade(-0.26,0.17,map.noise(world.x/1500,world.y/1660))
    }

    /// A fractured rock with an asymmetric crown and a buried skirt.
    /// Facets get their own normals, so the silhouettes survive at altitude.
    static func installMeshes(to bytes: inout Data, directory d: inout Directory) {
        typealias V = SIMD3<Float>
        var data = [Float]()
        let toe: [V] = [V(-0.48,0,-0.21),V(-0.11,0,-0.5),V(0.35,0,-0.36),
                        V(0.5,0,0.14),V(0.17,0,0.46),V(-0.38,0,0.37)]
        let rim: [V] = [V(-0.42,0.61,-0.16),V(-0.17,0.83,-0.31),V(0.17,0.74,-0.30),
                        V(0.43,0.32,0.13),V(0.1,0.57,0.27),V(-0.23,0.81,0.25)]
        func face(_ a: V,_ b: V,_ c: V) {
            let n = simd_normalize(simd_cross(b-a,c-a))
            for p in [a,b,c] { data += [p.x,p.y,p.z,n.x,n.y,n.z,0] }
        }
        for i in toe.indices {
            let j = (i+1)%toe.count
            face(toe[i],rim[i],toe[j])
            face(toe[j],rim[i],rim[j])
            face(rim[i],V(-0.12,1,-0.06),rim[j])
        }
        d.meshes["outcrop"] = .init(offset:bytes.store(data),count:data.count/7)
    }

    struct Reach {
        let a, b, coast, inland, axis: Point
        let length: Double
    }

    /// The wet vertex is opposite the dry edge or vice versa. Orient each
    /// line so the inland side always lies on the same side of the walk.
    static func reach(_ a: Point,_ b: Point,_ c: Point,_ x: Double,_ y: Double,_ z: Double) -> Reach? {
        let sea = Alignment.sea
        let u: Point, v: Point, w: Point
        let h: Double, j: Double, k: Double
        if (x<sea) == (y<sea) { u=c; v=a; w=b; h=z; j=x; k=y }
        else if (x<sea) == (z<sea) { u=b; v=c; w=a; h=y; j=z; k=x }
        else { u=a; v=b; w=c; h=x; j=y; k=z }
        guard (h<sea) != (j<sea) else { return nil }
        let p = u+(v-u)*((sea-h)/(j-h))
        let q = u+(w-u)*((sea-h)/(k-h))
        let len = simd_distance(p,q)
        if len<0.06 { return nil }
        let t = (q-p)/len, n = Point(-t.y,t.x)
        let sign = (simd_dot(n,u-p)>0) == (h>=sea) ? 1.0 : -1.0
        return Reach(a:p,b:q,coast:(p+q)/2,inland:n*sign,axis:t*sign,length:len)
    }

    /// Trace dry ground against both rendered water surfaces. Taking the
    /// higher value only at the lattice corners would connect two different
    /// planes with a fictitious slope across the mouth of the river.
    static func scan(step:Double, count:Int, ground:(Point)->Double, ocean:(Point)->Bool,
                     stage:(Point)->Double = { _ in Alignment.sea }) -> [Reach] {
        let half = Double(count)*step/2, sea = Alignment.sea
        var result = [Reach]()
        func row(_ y:Double) -> [Point] {
            (0...count).map {
                let p = Point(Double($0)*step-half,y)
                return Point(ground(p),stage(p))
            }
        }
        func append(_ edge:Reach?) {
            guard let e = edge, ocean(e.coast-e.inland*11) else { return }
            result.append(e)
        }
        func triangle(_ p:Point,_ q:Point,_ r:Point,_ a:Point,_ b:Point,_ c:Point) {
            if max(a.y,b.y,c.y)<=sea {
                append(reach(p,q,r,a.x,b.x,c.x))
                return
            }
            // Clip each contour to where its own sheet is uppermost.
            // Use barycentric weights on either half of the cell.
            func clip(_ edge:Reach?,river:Bool) {
                guard let e = edge else { return }
                func offset(_ x:Point) -> Double {
                    let d = x-p, m = q-p, n = r-p
                    let det = m.x*n.y-m.y*n.x
                    let u = (d.x*n.y-d.y*n.x)/det
                    let v = (m.x*d.y-m.y*d.x)/det
                    return a.y-sea+(b.y-a.y)*u+(c.y-a.y)*v
                }
                let lo = offset(e.a), hi = offset(e.b)
                let left = (lo>0)==river, right = (hi>0)==river
                if left && right { append(e); return }
                guard left || right else { return }
                let cut = e.a+(e.b-e.a)*(lo/(lo-hi))
                let x = left ? e.a:cut, y = right ? e.b:cut
                let length = simd_distance(x,y)
                if length>=0.06 {
                    append(Reach(a:x,b:y,coast:(x+y)/2,inland:e.inland,axis:e.axis,length:length))
                }
            }
            clip(reach(p,q,r,a.x,b.x,c.x),river:false)
            clip(reach(p,q,r,sea+(a.x-a.y),sea+(b.x-b.y),sea+(c.x-c.y)),river:true)
        }
        var north = row(-half)
        for j in 0..<count {
            let y = Double(j)*step-half
            let south = row(y+step)
            for i in 0..<count {
                let a = north[i], b = north[i+1], c = south[i], d = south[i+1]
                if max(a.x,b.x,c.x,d.x)<sea { continue }
                if min(a.x,b.x,c.x,d.x)>=sea && a.x>=a.y && b.x>=b.y && c.x>=c.y && d.x>=d.y { continue }
                let p = Point(Double(i)*step-half,y)
                let q = p+Point(step,0), r = p+Point(0,step)
                triangle(p,q,r,a,b,c)
                triangle(r,q,p+step,c,b,d)
            }
            north = south
        }
        return result
    }

    /// Index only existing development near the shore, not the whole metro.
    /// The low-density field alone is insufficient to justify a promenade.
    struct Neighbours {
        private var homes = [RegionIndex:Int]()
        private var paths = [RegionIndex:[Point]]()
        private var occupied = Clearing()
        private static func cell(_ p: Point) -> RegionIndex {
            RegionIndex(Int(floor(p.x/256)),Int(floor(p.y/256)))
        }
        init(_ reaches: [Reach], _ d: Directory, _ bytes: Data) {
            var nearby = Set<RegionIndex>()
            for e in reaches {
                let c = Self.cell(e.coast)
                for i in -3...3 {
                    for j in -3...3 { nearby.insert(c &+ RegionIndex(i,j)) }
                }
            }
            bytes.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
                // Ships are animated. Keep the full sailing corridor clear,
                // including the gaps between successive keyframes.
                let vessels = ["launch","skiff","runabout","yawl","sloop","yacht","tug","ferry","coaster","liner"]
                for track in d.tracks where vessels.contains(track.mesh) && track.count > 0 {
                    let data = raw.baseAddress!.advanced(by:track.offset).assumingMemoryBound(to:SIMD4<Float>.self)
                    let beam = ["coaster","liner"].contains(track.mesh) ? 44.0 : 23.0
                    var last: Point?
                    for i in 0..<track.count {
                        let p = Point(Double(data[i].x),Double(data[i].z))
                        let a = last ?? p
                        let steps = max(1,Int(ceil(simd_distance(a,p)/beam)))
                        for j in 1...steps { occupied.reserve(a+(p-a)*(Double(j)/Double(steps)),beam) }
                        last = p
                    }
                }
                for batch in d.draws where !batch.global && batch.level == 0 {
                    guard ["block","surface","residence"].contains(batch.mesh) else { continue }
                    let f = raw.baseAddress!.advanced(by:batch.offset).assumingMemoryBound(to:Float.self)
                    for i in stride(from:0,to:batch.count*16,by:16) {
                        let p = Point(Double(f[i]),Double(f[i+2]))
                        let c = Self.cell(p)
                        if !nearby.contains(c) { continue }
                        let kind = Int(f[i+7])
                        let width = Double(f[i+4]), depth = Double(f[i+6])
                        if [1,2,12,13,19,40,41].contains(kind) {
                            homes[c,default:0] += 1
                            occupied.reserve(p,hypot(width,depth)/2+2)
                        } else if kind == 64 {
                            // Protect the island without routing a walk to its centre.
                            occupied.reserve(p,width/2)
                        } else if kind == 42 || kind == 43 || kind == 59 || kind == 60 {
                            paths[c,default:[]].append(p)
                            occupied.reserve(p,max(width,depth)/2)
                        }
                    }
                }
            }
        }
        func developed(_ p: Point) -> Bool {
            let c = Self.cell(p)
            var count = 0
            for i in -1...1 {
                for j in -1...1 {
                    count += homes[c &+ RegionIndex(i,j),default:0]
                    if count>=14 { return true }
                }
            }
            return false
        }
        func blocked(_ p: Point) -> Bool { occupied.contains(p) }
        func curbs(_ p: Point) -> [Point] {
            let c = Self.cell(p)
            var points = [Point]()
            for i in -2...2 {
                for j in -2...2 {
                    for q in paths[c &+ RegionIndex(i,j),default:[]] where simd_distance_squared(p,q)<360*360 {
                        points.append(q)
                    }
                }
            }
            return points.sorted { simd_distance_squared(p,$0)<simd_distance_squared(p,$1) }
        }
    }

    static func emit(_ tile: CruiseColumn,_ map: Landscape, clear: inout Clearing,
                     to bytes: inout Data, directory d: inout Directory) -> Summary? {
        guard tile.procedural else { return nil }
        let coast = scan(step:Double(d.step),count:d.side-1,ground:map.ground,
                         ocean:map.oceanShore,stage:map.waterPlane)
        var report = Summary()
        if coast.isEmpty { return report }
        let city = Neighbours(coast,d,bytes)
        var kit = CivicBatch(), exclusion = Clearing()
        // Keep street entrances distinct. Allocate the walking corridors
        // before placing furniture so an adjacent reach cannot block a ramp.
        var entrances = Clearing(), ramps = Clearing()
        var avenues = [Access]()
        var planters = [(p:Point,angle:Double,palm:Bool,height:Double,deck:Double)]()
        var chairs = [(p:Point,angle:Double,level:Double,tint:Int)]()
        var reservations = [(Point,Double)]()
        let half = CruiseColumn.width/2
        func blocked(_ p: Point) -> Bool {
            if max(abs(p.x),abs(p.y))>half-2 || clear.contains(p) || city.blocked(p) { return true }
            if tile.airport?.reserves(p,margin:35)==true || d.metroRail?.near(p)==true { return true }
            if let railway = d.regionalRail, railway.near(p) || railway.goods(p) { return true }
            return false
        }
        let land = WorldGeography(seed:map.seed)
        for e in coast {
            let p = e.coast, u = e.axis, n = e.inland
            // The shoreline can be above mean sea level. Grade the quay
            // between the two edge elevations so the next panel picks up
            // at the same datum. A crossfall is measured along local +X.
            let a = max(Alignment.sea,map.waterPlane(e.a))
            let b = max(Alignment.sea,map.waterPlane(e.b))
            let sea = (a+b)/2, deck = sea+1.55
            let bank = simd_dot(e.b-e.a,u)>0 ? b-a:a-b
            let grade = bank/e.length
            func height(_ pos:Point) -> Double { deck+simd_dot(pos-p,u)*grade }
            let world = p+tile.origin
            var rng = CitySurvey.Random(state:planKey(world,map.seed ^ 0xf05de2ac))
            func random() -> Double { rng.draw() }
            let beach = sand(world,map:map)
            let angle = atan2(u.y,u.x)
            if !city.developed(p) {
                report.wildMetres += e.length
                if e.length<10 || random()<0.09+beach*0.86 { continue }
                let headland = 1+floor(random()*5)
                for k in 0..<Int(headland) {
                    let b = p+u*((random()-0.5)*e.length)-n*(Double(k)*4+random()*6)
                    let y = map.ground(b)
                    let size = (8+random()*19)*(1-beach*0.64)/(1+Double(k)*0.3)
                    guard y<sea+1, y>sea-size*0.29, !blocked(b), !exclusion.contains(b),
                          map.oceanShore(b) else { continue }
                    let color = [0x66635a,0x787369,0x515558,0x7f796e,0x969185][Int(random()*5)]
                    kit.add("outcrop",b,y-size*0.18,angle+random()*1.4,size,size*(0.42+random()*0.25),size*0.81,color,4)
                    if report.wildSite == nil { report.wildSite = b }
                    report.boulders += 1
                }
                continue
            }
            if abs(grade)>0.05 || blocked(p) || blocked(e.a) || blocked(e.b) ||
                [e.a,p,e.b].contains(where:{ map.ground($0+n*6)>height($0)-0.1 || blocked($0+n*5) }) { continue }
            // A river plume or inland pool can sit above the marine
            // datum. Test the stage across the whole deck before emitting
            // any isolated furniture, paving or pier on this segment.
            guard PierHead.dry(e.a,e.b,inland:n,deck:deck,rise:b-a,water:map.waterLevel,
                               ground:map.ground,blocked:blocked) else { continue }
            let length = e.length
            var pier = false
            // Resolve the walk after the boat and depth tests. Preserve
            // all original random draws for this shore segment.
            defer {
                PierHead.promenade(length:length,pier:pier,center:p,axis:u,deck:deck,grade:grade,to:&kit)
            }
            report.urbanMetres += length
            if report.walkSite == nil && length>30 { report.walkSite = p }
            // Continuous timber walk, solid seawall, coping, and two-tone inlay.
            kit.add("block",p,sea-1.8,angle,length+0.3,3.35,10.6,0xb99f78,4,bank:grade*(length+0.3),phase:-7)
            kit.add("block",p+n*2.5,deck,angle,length,0.058,2.55,0xb3624c,4,bank:bank,phase:-8)
            kit.add("drum",e.a,a-1.8,angle,10.65,3.32,10.65,0xb49774,4,1)
            if length<11 { continue }
            let climate = land.sample(world)
            let count = max(1,Int(length/21))
            for i in 0..<count {
                let q = p+u*(length*((Double(i)+0.5)/Double(count)-0.5))
                reservations.append((q,14))
                kit.add("walker",q+u*2,height(q+u*2),angle+random()*3,0.69,1.78,0.52,0x923c2e,0,2)
                let planter = q+n*4.5
                let palm = climate.arid>0.28 && climate.snow<0.1
                planters.append((planter,angle,palm,8+random()*4,height(planter)))
                if beach>0.42 && climate.snow<0.26 && random()<0.58 {
                    for row in 0..<2 {
                        for col in -1...1 {
                            let chair = q+n*(15+Double(row)*8)+u*(Double(col)*5.1)
                            let level = map.ground(chair)
                            if level<sea+0.18 || level>0.4 || blocked(chair) || exclusion.contains(chair) { continue }
                            let tint = [0xd94e3f,0xf5e6c8,0x287783,0xe59129][Int(random()*4)]
                            chairs.append((chair,angle,level,tint))
                        }
                    }
                }
            }
            if length<28 || exclusion.contains(p) { continue }
            // A long pier needs a bay with room outside the fairway and a
            // dry, unobstructed ramp to the back of the beach.
            if random()<0.26 && abs(grade)<0.006 {
                let run = 78+floor(random()*5)*14
                let tip = p-n*run
                let surface = map.waterLevel(tip) ?? sea
                let depth = surface-map.ground(tip)
                if abs(surface-sea)<0.32 && depth>0.72 && depth<15 && map.oceanShore(tip) &&
                    PierHead.clear(p,tip,axis:u,deck:deck,water:map.waterLevel,blocked:blocked) {
                    pier = true
                    buildPier(p,tip,u,n,angle,deck,map,planKey(world,map.seed),&kit)
                    if report.pierSite == nil { report.pierSite = tip; report.pierAxis = -n }
                    report.piers += 1
                    exclusion.reserve(p,235+120*random())
                }
            }
            if length>33 && !entrances.contains(p) {
                for q in city.curbs(p).prefix(24) {
                    let length = simd_distance(p,q), delta = q-p
                    if length<30 || simd_dot(n,delta)<length*0.85 || entrances.contains(q) { continue }
                    // A path starts at the landward timber edge. Its
                    // skewed first end must match the whole sloping edge
                    // without laying a triangle of concrete over the inlay.
                    guard let joint = QuayLanding(center:p,axis:u,grade:grade,
                        deck:deck,length:e.length,destination:q) else { continue }
                    let start = joint.start, step = joint.step, intervals = joint.count
                    var heights = [joint.level]
                    for i in 1...intervals {
                        let point = start+step*Double(i)
                        let h = map.ground(point)
                        if h<sea || map.isWet(point) || ramps.contains(point) || (i<intervals-2 && blocked(point)) { break }
                        let y = max(h+0.31,joint.level-0.048*Double(i)*simd_length(step))
                        if i==1 {
                            if !joint.accepts(y) { break }
                        } else if abs(y-heights.last!)>0.065*simd_length(step) { break }
                        heights.append(y)
                    }
                    if heights.count != intervals+1 { continue }
                    entrances.reserve(p,84)
                    entrances.reserve(q,54)
                    for i in 0..<intervals {
                        let center = start+step*(Double(i)+0.5)
                        ramps.reserve(center,6)
                        kit.add("block",center,heights[i]-1.4,-atan2(step.x,step.y),4.5,1.4,
                                simd_length(step)+(i==0 ? 0:0.08),0xd5c7af,4,0,rise:heights[i+1]-heights[i],
                                trim:i==0 ? joint.trim:.zero,phase:i==0 ? -9:0)
                        reservations.append((center,5))
                    }
                    avenues.append(Access(start:start,step:step,levels:heights))
                    report.approaches += 1
                    break
                }
            }
        }
        for tree in planters where !ramps.contains(tree.p) {
            kit.add("planter",tree.p,tree.deck,tree.angle,2.6,0.7,1.54,0xb0a38c,0,1)
            kit.add(tree.palm ? "fanpalm":"crown",tree.p,tree.deck+0.3,tree.angle,7.2,tree.height,7.2,0x496839,9)
        }
        for seat in chairs where !ramps.contains(seat.p) && !map.isWet(seat.p) && map.sandyBank(seat.p) {
            let u = Point(cos(seat.angle),sin(seat.angle))
            kit.add("parasol",seat.p,seat.level-0.17,seat.angle,4.1,3.15,4.1,seat.tint,0,1)
            kit.add("block",seat.p+u*1.1,seat.level+0.02,seat.angle,0.91,0.26,2.35,0xf7efe1,0,1)
            report.parasols += 1
        }
        // Allocate the land between the actual street entrances and the
        // strand. These little parks can only grow along a completed path.
        var sites = Clearing()
        for chair in chairs { sites.reserve(chair.p,3) }
        for tree in planters { sites.reserve(tree.p,4) }
        for (i,access) in avenues.enumerated() {
            var rng = CitySurvey.Random(state:planKey(tile.origin+access.start,map.seed ^ 0xf36877a0))
            let climate = land.sample(tile.origin+access.start)
            var k = 5+Int(rng.draw()*2)
            while k < access.levels.count-4 {
                let point = access.start+access.step*Double(k)
                let axis = simd_normalize(access.step)
                let direction = rng.draw()<0.5 ? 1.0 : -1.0
                for sign in [direction,-direction] {
                    let use = rng.draw()
                    let kind:PublicSpace.Use = use<0.18 ? .basketball:use<0.34 ? .tennis:use<0.63 ? .square:.garden
                    let seed = planKey(tile.origin+point,map.seed ^ (sign>0 ? 715:447))
                    guard let park = promenadeLot(at:point,axis:axis*sign,height:access.levels[k],use:kind,
                            seed:seed,snowy:climate.snow>0.38,arid:climate.arid>0.28,ground:map.ground,
                            blocked:{ q in
                                if blocked(q) || sites.contains(q) || map.isWet(q) { return true }
                                if ramps.contains(q) {
                                    for (j,path) in avenues.enumerated() where j != i && path.distance(q)<6 { return true }
                                }
                                return false
                            }) else { continue }
                    d.publicSpaces.append(park)
                    if kind == .square {
                        pavilion(park,&kit)
                        report.kiosks += 1
                    } else {
                        park.emit(to:&kit,ground:map.ground,blocked:blocked)
                        if kind == .garden { report.gardens += 1 }
                        else { report.courts += 1 }
                    }
                    for x in stride(from:-park.width/2,through:park.width/2,by:6) {
                        for z in stride(from:-park.depth/2,through:park.depth/2,by:6) {
                            let q = park.point(x,z)
                            sites.reserve(q,4)
                            reservations.append((q,7))
                        }
                    }
                    break
                }
                k += 6+Int(rng.draw()*3)
            }
        }
        for (p,r) in reservations { clear.reserve(p,r) }
        kit.write(to:&bytes,directory:&d)
        return report
    }

    private struct Access {
        let start,step:Point
        let levels:[Double]
        func distance(_ p:Point) -> Double {
            let run = simd_dot(p-start,step)/simd_length_squared(step)
            return simd_length(p-start-step*min(max(0,run),Double(levels.count-1)))
        }
    }

    /// Fit an inclined forecourt flush with its footway. Check the entire
    /// footprint, including the corners and recesses of irregular shorelines.
    static func promenadeLot(at walk:Point, axis:Point, height:Double, use:PublicSpace.Use,
                              seed:UInt32, snowy:Bool, arid:Bool, ground:(Point)->Double,
                              blocked:(Point)->Bool) -> PublicSpace? {
        let w:Double = use == .tennis ? 48 : use == .basketball ? 42:38
        let d:Double = use == .garden ? 36:30
        let n = Point(-axis.y,axis.x)
        let center = walk+n*(d/2+2.14)
        let dx = (ground(center+axis*(w/2))-ground(center-axis*(w/2)))/w
        let dz = (ground(center+n*(d/2))+0.21-height)/d
        let sport = use == .tennis || use == .basketball
        guard hypot(dx,dz)<(sport ? 0.017:0.055) else { return nil }
        let park = PublicSpace(center:center,axis:axis,width:w,depth:d,datum:height+dz*d/2,
                               gradeX:dx,gradeZ:dz,use:use,seed:seed,town:nil,
                               snowy:snowy,arid:arid,exits:[w/2,w/2,d/2,d/2])
        for i in -4...4 {
            for j in -3...3 {
                let x = Double(i)*w/8, z = Double(j)*d/6
                let q = park.point(x,z)
                let fill = park.height(x,z)-ground(q)
                if blocked(q) || fill<0.04 || fill>0.84 { return nil }
            }
        }
        return park
    }

    private static func pavilion(_ park:PublicSpace,_ kit:inout CivicBatch) {
        // Cluster small concessions beside the fountain. Preserve the
        // central promenade axis and shade the seating with fabric awnings.
        let trim = [0x406c70,0x973f35,0xb98444][Int(park.seed%3)]
        let angle = park.yaw
        kit.add("block",park.center,park.datum-park.gradeZ*park.depth/2-1.2,angle,
                park.width,1.2,park.depth,0xbfa787,45,rise:park.gradeZ*park.depth,bank:park.gradeX*park.width)
        kit.add("drum",park.center,park.datum-0.2,angle,7,0.88,7,0xe3cfbd)
        kit.add("drum",park.center,park.datum+0.68,angle,6.3,0.07,6.3,0x589fa7)
        for x in [-12.0,12] {
            for offset in [-4.0,4] {
                let pos = park.point(x+offset,-9)
                kit.add("planter",pos,park.height(x+offset,-9),angle,2.6,0.8,2.6,0xb7ac96)
                kit.add(park.arid ? "fanpalm":"crown",pos,park.height(x+offset,-9)+0.4,angle,7.4,10,7.4,0x4e743d,9)
            }
            let q = park.point(x,7)
            let y = park.height(x,7)
            kit.add("block",q,y-0.35,angle,7.2,4.1,5.8,0xf3deb4,1)
            kit.add("hip",q,y+3.75,angle,8.6,2.0,7.1,trim)
            kit.add("block",park.point(x,3.4),y+2.8,angle,7.2,0.3,1.9,trim)
            kit.add("bench",park.point(x,-3),park.height(x,-3),angle,2.9,1.05,1,0x734935,0,1)
        }
    }

    private static func buildPier(_ p: Point,_ tip: Point,_ u: Point,_ n: Point,
                                  _ angle: Double,_ deck: Double,_ map:Landscape,
                                  _ seed: UInt32,_ kit: inout CivicBatch) {
        let run = simd_distance(p,tip)
        let center = (p+tip)/2
        let wood = 0xb78654, trim = 0xf3dec4
        kit.add("block",center,deck-0.48,angle,PierHead.entry,0.45,run,wood,4,phase:-7)
        kit.add("block",tip,deck-0.53,angle,32,0.53,15,0xc29a6b,4,phase:-7)
        PierHead.pavilion(seed:seed).emit(to:&kit,center:tip,yaw:angle,datum:deck)
        for sign in [-1.0,1] {
            let rail = center+u*(sign*4.2)+n*1.3
            kit.add("block",rail,deck,angle,0.28,0.99,run-13,trim)
            let outside = tip+u*(sign*13)
            kit.add("bench",outside,deck,angle,2.7,1.1,0.97,wood,0,1)
            kit.add("lamp",outside+n*3.4,deck,angle,2.1,5.8,1.8,trim,0,1)
            // Each pile has its own footing in the sloping bed.
            for s in [-1.0,1] {
                let at = outside+n*(s*5.7)
                let length = deck-map.ground(at)+1.3
                kit.add("drum",at,deck-length,angle,1.16,length,1.16,0x605747)
            }
            for i in stride(from:7.0,to:run-5,by:10.0) {
                let at = p-n*i+u*(sign*3.45)
                let length = deck-map.ground(at)+1.3
                kit.add("drum",at,deck-length,angle,0.93,length,0.93,0x574e44,0,1)
                kit.add("walker",at-u*sign,deck,angle+sign,0.64,1.78,0.59,0x5186ab,0,2)
            }
        }
        let mooring = tip+u*9+n*13
        if let h = map.waterLevel(mooring), h-map.ground(mooring)>2.5, h<deck-0.7 {
            kit.add("skiff",mooring,h,angle,1,1,1,0xdbd3c4)
        }
    }
}
