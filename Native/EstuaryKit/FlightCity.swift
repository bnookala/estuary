import Foundation
import simd

/// The only retained products of the aerial city survey. The texture has
/// 32 m texels, row zero at the northwest corner, premultiplied RGBA
/// in the cityInk palette.
struct FlightCity {
    static let side = 1024
    static let maxTowers = 1024

    struct Tower: Equatable {
        let origin: SIMD4<Float>  // local east, elevation, local south, yaw
        let size: SIMD4<Float>    // width, height, depth, unused
        let color: SIMD4<Float>   // RGB and window intensity
    }

    /// One lane of each vector per strip, in tile coordinates. Store the
    /// actual heading of crosswind runways as well as the parallel pairs.
    /// Unused lanes have zero width. Matches Flight.metal's Airfield.
    struct Airfield {
        var x = SIMD4<Float>.zero, z = SIMD4<Float>.zero
        var axisX = SIMD4<Float>.zero, axisZ = SIMD4<Float>.zero
        var halfLength = SIMD4<Float>.zero, halfWidth = SIMD4<Float>.zero

        init(_ plan: AirportPlan? = nil) {
            guard let plan else { return }
            let strips = plan.runways
            precondition(strips.count <= 4)
            for (i,r) in strips.enumerated() {
                let p = plan.world(Point(r.x,r.z))
                x[i] = Float(p.x)
                z[i] = Float(p.y)
                axisX[i] = Float(cos(plan.yaw+r.angle))
                axisZ[i] = Float(sin(plan.yaw+r.angle))
                halfLength[i] = Float(r.length/2)
                halfWidth[i] = Float(r.width/2)
            }
        }
    }

    let airfield: Airfield
    private(set) var pixels: [SIMD4<UInt8>]
    let towers: [Tower]
    let lots: FlightLots?

    /// Upload a completed atlas directly from the city worker. The next
    /// premultiplied level fits over the already consumed rows. No staging
    /// allocation, second Metal command queue or GPU fence is needed.
    mutating func consumeMipmaps(_ visit: (Int, Int, UnsafeRawPointer) -> Void) {
        guard !pixels.isEmpty else { return }
        pixels.withUnsafeMutableBufferPointer { data in
            let p = data.baseAddress!
            var side = Self.side, level = 0
            while true {
                visit(level,side,UnsafeRawPointer(p))
                if side == 1 { break }
                let half = side/2
                for y in 0..<half {
                    let row = p.advanced(by:y*2*side)
                    for x in 0..<half {
                        let a = row.advanced(by:x*2)
                        let total = SIMD4<UInt16>(truncatingIfNeeded:a[0]) &+ SIMD4<UInt16>(truncatingIfNeeded:a[1])
                            &+ SIMD4<UInt16>(truncatingIfNeeded:a[side]) &+ SIMD4<UInt16>(truncatingIfNeeded:a[side+1])
                        p[y*half+x] = SIMD4<UInt8>(truncatingIfNeeded:(total &+ 2) &>> 2)
                    }
                }
                side = half
                level += 1
            }
        }
        pixels.removeAll(keepingCapacity:false)
    }

    init(seed: UInt32, origin: Point, metro: MetroScale, basins: Hydrology, directory: Directory,
         foregroundLots: Bool = false) {
        var sites = directory
        let key = EstuaryCruise.index(origin)
        let tile = CruiseColumn(key.x, row:key.y, directory:&sites, procedural:true, basins:basins)
        var atlas = Atlas(lots:foregroundLots ? FlightLots() : nil)
        let nearest = simd_max(.zero,simd_abs(metro.center-origin)-CruiseColumn.width/2)
        let urban = metro.urbanWeight > 0 && simd_length(nearest) < 76_000
        airfield = Airfield(tile.airport)
        if urban || !tile.towns.isEmpty {
            let survey = Survey(seed:seed, origin:origin, basins:basins, airport:tile.airport)
            if urban {
                let u = Point(cos(metro.angle),sin(metro.angle))
                _ = CitySurvey(metro:metro, origin:origin, worldSeed:seed, procedural:true,
                               height:survey.height) { block, roads in
                    atlas.draw(block, roads, tile:tile, survey:survey, axis:u)
                }
            }
            for i in tile.towns {
                let site = sites.stops[i]
                atlas.town(site.center, population:tile.populations[site.name] ?? 0, seed:tile.seed)
            }
            if !tile.towns.isEmpty { atlas.links(tile, survey:survey) }
            if let airport = tile.airport { atlas.airfield(airport) }
        }
        pixels = atlas.pixels
        towers = atlas.towers
        lots = atlas.lots
    }
}

private extension FlightCity {
    /// The ungraded 64 m Landscape triangles. Cache only probes used by
    /// streets, including the common survey apron on both sides of a seam.
    final class Survey {
        static let radius = 268
        static let stride = radius * 2 + 1
        let world: WorldGeography
        let origin: Point
        let basins: Hydrology
        let works: AirportEarthworks?
        private var levels = [SIMD2<Float>](repeating: .init(.nan, .nan), count:stride*stride)

        init(seed: UInt32, origin: Point, basins: Hydrology, airport: AirportPlan?) {
            world = WorldGeography(seed:seed)
            self.origin = origin
            self.basins = basins
            works = AirportEarthworks(airport)
        }

        func sample(_ p: Point) -> Hydrology.Sample {
            let q = p+origin
            let water = basins.sample(q,ground:world.height(q))
            guard let grade = works?.grade(p,bed:water.bed) else { return water }
            return Hydrology.Sample(bed: grade.bed, surface: grade.surface, stage: grade.surface,
                                    kind: grade.surface == nil ? .dry : .ocean, flow: 0, bank: 0,
                                    oceanic: grade.surface != nil)
        }

        func level(_ x: Int, _ y: Int) -> SIMD2<Float> {
            let i = abs(x)<=Self.radius && abs(y)<=Self.radius ?
                (y+Self.radius)*Self.stride+x+Self.radius : -1
            if i>=0 && !levels[i].x.isNaN { return levels[i] }
            let s = sample(Point(Double(x),Double(y))*64)
            let h = SIMD2<Float>(Float(s.bed), Float(s.surface ?? -.infinity))
            if i>=0 { levels[i] = h }
            return h
        }

        func height(_ p: Point) -> Double { interpolate(p, step:1) }

        // Anchor the silhouette on the inner 128 m flight triangles.
        func base(_ p: Point) -> Double { interpolate(p, step:2) }

        private func interpolate(_ p: Point, step: Int) -> Double {
            let q = p/Double(64*step), x = Int(floor(q.x)), y = Int(floor(q.y))
            let u = q.x-Double(x), v = q.y-Double(y)
            func h(_ x: Int, _ y: Int) -> Double {
                let pair = level(x*step,y*step)
                return Double(step == 2 ? max(pair.x,pair.y):pair.x)
            }
            let a = h(x+1,y), b = h(x,y+1)
            if u+v<=1 { return h(x,y)*(1-u-v)+a*u+b*v }
            return h(x+1,y+1)*(u+v-1)+a*(1-v)+b*(1-u)
        }

        func water(_ p: Point) -> Double? {
            let stage = level(Int((p.x/64).rounded()),Int((p.y/64).rounded())).y
            return stage.isFinite ? Double(stage):nil
        }
    }

    struct Atlas {
        typealias Ink = SIMD3<Float>
        static let roofs: [Ink] = [.init(110,66,54), .init(148,92,66), .init(74,108,92),
                                  .init(75,92,107), .init(97,88,79), .init(135,129,117)]
        var pixels = [SIMD4<UInt8>]()
        var towers = [Tower]()
        var lots: FlightLots?

        /// Integrate narrow strips in their own frame so a street much
        /// thinner than one texel still contributes to the mip chain.
        mutating func paint(_ p: Point, axis: Point, length: Double, width: Double,
                            ink: Ink, opacity: Float = 1) {
            let step = CruiseColumn.width/Double(side)
            let c = p/step + Double(side-1)/2
            let n = Point(-axis.y,axis.x)
            let half = Point(length,width)/(step*2)
            let extent = simd_abs(axis)*half.x+simd_abs(n)*half.y+0.5
            let x0 = max(0,Int(ceil(c.x-extent.x))), x1 = min(side-1,Int(floor(c.x+extent.x)))
            let y0 = max(0,Int(ceil(c.y-extent.y))), y1 = min(side-1,Int(floor(c.y+extent.y)))
            guard x0<=x1 && y0<=y1 else { return }
            if pixels.isEmpty { pixels = .init(repeating:.zero, count:side*side) }
            let limit = simd_min(half*2, Point(repeating:1))
            let rgba = SIMD4(ink,255)
            for y in y0...y1 {
                for x in x0...x1 {
                    let d = Point(Double(x),Double(y))-c
                    let u = half.x+0.5-abs(simd_dot(d,axis))
                    let v = half.y+0.5-abs(simd_dot(d,n))
                    guard u>0 && v>0 else { continue }
                    let coverage = opacity*Float(min(u,limit.x)*min(v,limit.y))
                    let i = y*side+x
                    let old = SIMD4<Float>(pixels[i])
                    pixels[i] = .init(old+(rgba-old)*coverage+0.5)
                }
            }
        }

        mutating func draw(_ block: CitySurvey.Block, _ roads: [CitySurvey.Road],
                           tile: CruiseColumn, survey: Survey, axis: Point) {
            let p = block.center, field = block.field
            if tile.airport?.reserves(p,margin:0) == true || survey.water(p) != nil { return }
            var rng = CitySurvey.Random(state:block.seed)
            let family = Self.roofs[Int(block.style % UInt32(Self.roofs.count))]
            let tint = block.industry ? Ink(145,149,147):family
            var a = block.outline.last!.p
            var radius = Double.infinity
            for (index,edge) in block.outline.enumerated() {
                let b = edge.p, road = roads[edge.incoming]
                let length = simd_distance(a,b)
                guard length>0 else { continue }
                let u = (b-a)/length, n = Point(-u.y,u.x)
                let mid = (a+b)*0.5
                let depth = simd_dot(p-mid,n)-road.width/2
                radius = min(radius,depth)
                // Roof rows follow actual street frontages. Approximate the
                // subpixel lot divisions with varying setbacks and tint.
                let facing = abs(simd_dot(u,block.direction))>0.90
                if !block.park && depth>10 && (facing || rng.draw()<field.density) {
                    let width = min(depth,block.industry ? 48:18+field.density*18)
                    let color = tint*Float(0.84+0.35*rng.draw())+Float(27*field.jobs)
                    let offset = width/2+road.width/2+2+6*rng.draw()
                    paint(mid+n*offset,axis:u,length:max(8,length-14),width:width,
                          ink:color,opacity:Float(0.44+field.density*0.55))
                    lots?.row(mid+n*offset,axis:u,length:length-14,width:width,
                              seed:planKey(Point(Double(index),-1),block.seed),
                              density:field.density,industry:block.industry)
                }
                lots?.mark(mid,axis:u,length:length+5,width:max(9,road.width+3),
                           material:.road)
                paint(mid,axis:u,length:length,width:road.width+3,
                      ink:road.width>10 ? Ink(80,84,87):Ink(94,97,97))
                a = b
            }
            guard !block.park, !block.industry, field.jobs>0.28, radius>=17,
                  towers.count<maxTowers, max(abs(p.x),abs(p.y))<CruiseColumn.width/2 else { return }
            let metro = tile.metro, cross = Point(-axis.y,axis.x)
            let peak = UrbanFabric.skyline(metro,tile.origin+p,axis,cross)*metro.urbanWeight
                * fade(0.28,0.9,field.jobs)
            guard rng.draw()<peak*0.57, survey.sample(p).surface == nil else { return }
            let width = min(1.4*radius,32+28*rng.draw())
            let depth = min(1.4*radius,26+23*rng.draw())
            let top = [386.0,294,302,276,255,216,287,304,437][metro.profile]
            let y = survey.base(p)-3
            var h = 46+pow(rng.draw(),2.28)*(top-46)*(0.28+0.72*peak)
            let u = block.direction
            if let airport = tile.airport {
                let limit = UrbanFabric.approachLimit(airport,center:p,dx:u*(width/2),
                                                       dz:Point(-u.y,u.x)*(depth/2))
                h = min(h,limit-y)
            }
            guard h>50 else { return }
            let grey = Float(0.39+0.22*rng.draw())
            towers.append(.init(origin:.init(Float(p.x),Float(y),Float(p.y),Float(atan2(u.y,u.x))),
                                size:.init(Float(width),Float(h),Float(depth),0),
                                color:.init(grey,grey+0.02,grey+0.035,Float(rng.draw()))))
        }

        /// Smaller settlements retain the settlement plan's centres and
        /// population. Their local streets resolve as irregular roof bands.
        mutating func town(_ p: Point, population: Int, seed: UInt32) {
            var rng = CitySurvey.Random(state:planKey(p,seed))
            let radius = min(2250, max(450,sqrt(Double(population))*13))
            let angle = (rng.draw()-0.5)*0.7
            let u = Point(cos(angle),sin(angle)), v = Point(-u.y,u.x)
            let family = Self.roofs[Int(rng.draw()*Double(Self.roofs.count))]
            let rows = Int(radius/115)
            for i in -rows...rows {
                let z = Double(i)*96
                let reach = sqrt(radius*radius-z*z)*(0.6+0.4*rng.draw())
                paint(p+v*z,axis:u,length:reach*2,width:i==0 ? 18:9,ink:Ink(84,85,88))
                lots?.mark(p+v*z,axis:u,length:reach*2,width:i==0 ? 18:9,material:.road)
                let count = Int(reach/125)
                for j in -count...count {
                    let x = Double(j)*125
                    if rng.draw() > 1-0.52*(x*x+z*z)/(radius*radius) { continue }
                    let roof = family*Float(0.85+0.37*rng.draw())
                    paint(p+u*x+v*(z+38),axis:u,length:92,width:41,ink:roof,opacity:0.8)
                    lots?.row(p+u*x+v*(z+38),axis:u,length:92,width:34,seed:rng.state,
                              density:0.45,industry:false)
                }
            }
            paint(p,axis:v,length:radius*1.8,width:17,ink:Ink(84,85,88))
            lots?.mark(p,axis:v,length:radius*1.8,width:17,material:.road)
        }

        /// Use the same border passes and junctions as the road planner.
        /// Price a few bends by grade and wet length. The ungraded survey
        /// cannot demand exact junction elevations here: those depend on
        /// the ground-level earthworks and could erase one end of a link.
        mutating func links(_ tile: CruiseColumn, survey: Survey) {
            let half = CruiseColumn.width/2
            func approach(_ p: Point) -> Point {
                if abs(p.x)==half { return p-Point(p.x/half*128,0) }
                if abs(p.y)==half { return p-Point(0,p.y/half*128) }
                return p
            }
            func price(_ path: [Point]) -> Double {
                var cost = 0.0
                for (a,b) in zip(path,path.dropFirst()) {
                    let run = simd_distance(a,b)
                    let count = max(1,Int(ceil(run/64)))
                    let step = run/Double(count)
                    var h = survey.height(a)
                    for i in 1...count {
                        let p = a+(b-a)*(Double(i)/Double(count))
                        let next = survey.height(p)
                        let climb = abs(next-h)
                        cost += step+climb+20*max(0,climb-step*Alignment.road.grade)
                        if survey.water(p) != nil || tile.airport?.contains(p) == true {
                            cost += step*Alignment.structureCost
                        }
                        h = next
                    }
                }
                return cost
            }
            var path = tile.townCenters
            if let west = tile.roadWest { path.insert(west,at:0) }
            if let east = tile.roadEast { path.append(east) }
            var links = Array(zip(path,path.dropFirst()))
            for p in [tile.northPass,tile.southPass,tile.airport?.mainland].compactMap({$0}) {
                if let q = tile.townCenters.min(by:{simd_distance_squared(p,$0)<simd_distance_squared(p,$1)}) {
                    links.append((p,q))
                }
            }
            for (start,end) in links {
                // Both tiles meet the crossing on the same normal.
                let a = approach(start), b = approach(end)
                let d = b-a, n = Point(-d.y,d.x)
                var best = [Point](), cost = Double.infinity
                for bend in [0.0,0.05,-0.05,0.12,-0.12] {
                    var points = start==a ? [a]:[start,a]
                    for j in 1..<8 {
                        let t = Double(j)/8
                        points.append(a+d*t+n*(bend*sin(.pi*t)))
                    }
                    points.append(b)
                    if b != end { points.append(end) }
                    if points.contains(where:{ max(abs($0.x),abs($0.y))>half }) { continue }
                    let candidate = price(points)
                    if candidate<cost {
                        cost = candidate
                        best = points
                    }
                }
                for (x,y) in zip(best,best.dropFirst()) {
                    paint((x+y)*0.5,axis:simd_normalize(y-x),length:simd_distance(x,y)+4,
                          width:21,ink:Ink(80,84,87))
                }
            }
        }

        /// Project the built site once, on the city worker. Only the atlas
        /// survives. A runway, hotel or parking court keeps its actual yaw,
        /// and new service districts need no second set of coordinates here.
        mutating func airfieldFacilities(_ field: AirportPlan) {
            for part in field.model().parts where part.level == 0 && part.y >= 0 {
                let p = field.world(part.position)
                let angle = field.yaw+part.yaw
                let u = Point(cos(angle),sin(angle))
                let v = Point(-u.y,u.x)
                if part.mesh == "airliner" {
                    // Preserve fractional cover of pale fuselages and wings.
                    paint(p,axis:u,length:38*part.width,width:7*part.width,ink:Ink(239,239,231))
                    paint(p,axis:v,length:35*part.width,width:8*part.width,ink:Ink(214,218,217))
                    continue
                }
                guard min(part.width,part.depth) >= 8 else { continue }
                let c = part.color
                let ink = Ink(Float((c>>16)&255),Float((c>>8)&255),Float(c&255))
                if part.mesh == "surface", part.wall != .zero {
                    // At oblique junctions the far edge of a clipped surface
                    // can shift sideways. Preserve both endpoints in the atlas.
                    let start = p-v*(part.depth/2), end = p+v*(part.depth/2)
                    let half = part.width/2
                    let corners = [start-u*half,start+u*half,
                                   end+u*(half+Double(part.wall.y)),end+u*(Double(part.wall.x)-half)]
                    let pitch = CruiseColumn.width/Double(side)
                    FlightShoreline.scan(corners.map { $0/pitch-0.5 }) { row,left,right in
                        let at = Point((left+right+1)/2,Double(row)+0.5)*pitch
                        paint(at,axis:Point(1,0),length:(right-left)*pitch,width:pitch,ink:ink)
                    }
                    continue
                }
                switch part.mesh {
                case "surface","block","barrel","gable","hip","sawtooth":
                    paint(p,axis:u,length:part.width,width:part.depth,ink:ink)
                case "drum":
                    // Elliptical stormwater cells, roundabouts and tank roofs.
                    let rows = max(1,Int(part.depth/38))
                    let step = part.depth/Double(rows)
                    for i in 0..<rows {
                        let t = (Double(i)+0.5)*2/Double(rows)-1
                        paint(p+v*(t*part.depth/2),axis:u,length:part.width*sqrt(1-t*t),
                              width:step+2,ink:ink)
                    }
                default: break
                }
            }
        }

        mutating func airfield(_ field: AirportPlan) {
            let u = Point(cos(field.yaw),sin(field.yaw))
            let shoreline = field.shoreline
            let grass = Ink(79,96,61)
            if let shoreline {
                // Rasterize the reclaimed lawns in atlas rows. Leave the
                // tidal channel and the notches in the apron transparent.
                let step = CruiseColumn.width/Double(side)
                for polygon in shoreline.contours {
                    let points = polygon.map { field.world($0)/step-0.5 }
                    FlightShoreline.scan(points) { row, left, right in
                        let center = Point((left+right)*0.5+0.5,Double(row)+0.5)*step
                        paint(center,axis:Point(1,0),length:(right-left)*step,width:step,
                              ink:grass,opacity:0.83)
                    }
                }
            } else {
                paint(field.center,axis:u,length:field.halfSize.x*2,width:field.halfSize.y*2,
                      ink:grass,opacity:0.83)
            }
            let detailed = shoreline != nil || field.family.branchExtension > 0
            if detailed {
                airfieldFacilities(field)
            } else {
                let strips = field.runways
                for r in strips {
                    let along = Point(cos(field.yaw+r.angle),sin(field.yaw+r.angle))
                    paint(field.world(r.point(r.x,offset:173)),axis:along,length:r.length-160,width:30,ink:Ink(132,132,127))
                    for i in 0..<r.exits {
                        let at = r.start+80+(r.length-160)*Double(i)/Double(r.exits-1)
                        paint(field.world(r.point(at,offset:86.5)),axis:Point(-along.y,along.x),
                              length:173,width:27,ink:Ink(129,130,125))
                    }
                }
                for r in strips {
                    let axis = Point(cos(field.yaw+r.angle),sin(field.yaw+r.angle))
                    paint(field.world(Point(r.x,r.z)),axis:axis,length:r.length,width:r.width,ink:Ink(74,77,79))
                }
            }
            if field.family.largeSite {
                let core = field.family.hasCore
                if !detailed {
                    let v = Point(-u.y,u.x)
                    paint(field.world(Point(0,core ? 0:-90)),axis:u,length:1940,width:core ? 1240:1068,ink:Ink(145,146,143))
                    paint(field.world(Point(445,-650)),axis:u,length:3250,width:31,ink:Ink(119,122,119))
                    paint(field.world(Point(0,1270)),axis:v,length:1650,width:40,ink:Ink(72,77,76))
                    paint(field.world(Point(1710,30)),axis:u,length:1060,width:1030,ink:Ink(139,141,142))
                    for z in [-86.0,496] {
                        paint(field.world(Point(1660,z)),axis:u,length:775,width:104,ink:Ink(199,201,198))
                    }
                }
                if field.family.isRing {
                    for hall in field.layout.terminals {
                        paint(field.world(Point(hall.x,418)),axis:u,length:hall.width,width:97,ink:Ink(196,201,200))
                    }
                }
                field.family.traceTerminalRoofs { a,b,width in
                    let first = field.world(a), last = field.world(b)
                    paint((first+last)/2,axis:simd_normalize(last-first),length:simd_distance(first,last)+8,
                          width:width,ink:field.family == .starfish ? Ink(217,168,119):Ink(217,224,219))
                }
                for (center,radii) in field.family.ringFootprints {
                    let width = radii.y*0.23
                    let r = radii-width/2
                    let n = 40
                    func at(_ i:Int) -> Point {
                        let a = Double(i)*2*Double.pi/Double(n)
                        return field.world(center+Point(sin(a),cos(a))*r)
                    }
                    for i in 0..<n {
                        let a = at(i), b = at(i+1)
                        paint((a+b)/2,axis:simd_normalize(b-a),length:simd_distance(a,b)+10,
                              width:width,ink:Ink(217,224,219))
                    }
                }
                return
            }
            let span = field.family == .regional ? 900.0 : 1940
            paint(field.world(Point(0,151)),axis:u,length:span,width:590,ink:Ink(145,146,143))
            field.traceCompactTerminal { a,b,width in
                let p = field.world(a), q = field.world(b)
                paint((p+q)/2,axis:simd_normalize(q-p),length:simd_distance(p,q)+4,
                      width:width,ink:Ink(217,224,219))
            }
        }
    }
}
