import Foundation
import simd

typealias Point = SIMD2<Double>
func blend(_ a: Double, _ b: Double, _ t: Double) -> Double { a+(b-a)*t }
func fade(_ a: Double, _ b: Double, _ x: Double) -> Double {
    let t = min(1,max(0,(x-a)/(b-a)))
    return t*t*(3-2*t)
}
extension Data {
    // Metal offsets must remain suitably aligned even after a partial patch.
    mutating func store<T>(_ values: [T]) -> Int {
        let at = count
        values.withUnsafeBytes { append(contentsOf:$0) }
        append(contentsOf:repeatElement(UInt8(0),count:(256-count%256)%256))
        return at
    }
}
extension Directory.Stop {
    var center: Point { Point(x,z) }
    func elevation(_ p: Point) -> Double { streetDatum(p) }
}

// Coordinates are east and south in metres. Every region uses the same
// height samples at its boundary. One unit of the vertex colour is 1 / 255.
final class Landscape {
    let seed: UInt32
    let phase: Double
    private(set) var sites: [Directory.Stop]
    let airport: AirportPlan?
    let creeks: [Creek]
    let cruise: CruiseColumn?
    private(set) var activeSites: [Directory.Stop]
    private let reach: [Double]
    private let side: Int, step: Double, half: Double
    private var grid: [Float]
    let hydrology: Hydrology?
    private var stages = [Float]()
    private var coast = [UInt8]()
    private var banks = [UInt8]()
    private var island = [Bool]()

    init(directory d: Directory, cruise: CruiseColumn? = nil) {
        self.cruise = cruise
        if let region = cruise, region.procedural {
            var pads = region.towns.map { i -> Hydrology.Embankment in
                let site = d.stops[i]
                return .init(center:site.center+region.origin,radius:Point(site.w,site.d)+520,yaw:0)
            }
            if let field = region.airport, field.reclamation == nil {
                pads.append(.init(center:field.center+region.origin,radius:field.halfSize+570,yaw:field.yaw))
            }
            // Deformations must have compact support inside the tile.
            // Reserve an extra diagonal for the off-tile normal stencil.
            pads.removeAll { pad in
                let q = simd_abs(pad.center-region.origin)
                return max(q.x,q.y)+simd_length(pad.radius)*1.2>14550
            }
            hydrology = Hydrology(seed:UInt32(d.seed),around:region.origin,embankments:pads)
        } else { hydrology = nil }
        if let cruise { airport = cruise.airport }
        else { airport = AirportPlan(center:Point(-7600,2380),elevation:62,yaw:Double.pi+0.12,seed:UInt32(d.seed),family:.piers) }
        seed = UInt32(d.seed)
        phase = cruise?.procedural == true ? Double(UInt32(d.seed) &* 2654435761)/4294967296*2*Double.pi : d.phase
        sites = d.stops
        activeSites = cruise?.towns.map { d.stops[$0] } ?? d.stops
        creeks = cruise?.procedural == true ? [] : Creek.network(d.stops,seed:cruise?.seed ?? UInt32(d.seed)).filter {
            cruise?.towns.contains($0.site) ?? true
        }
        reach = d.stops.map { a in
            if cruise != nil { return 3900 }
            return d.stops.filter { $0.i != a.i }.reduce(3900.0) { min($0,simd_distance(a.center,$1.center)/2) }
        }
        side = d.side
        step = Double(d.step)
        half = Double(side-1)*step/2
        grid = [Float](repeating:0,count:side*side*7)
        if hydrology != nil {
            stages = [Float](repeating:-.infinity,count:side*side)
            coast = [UInt8](repeating:0,count:side*side)
            banks = coast
        }
        for i in sites.indices where activeSites.contains(where: { $0.i == i }) {
            sites[i].relief = StreetRelief(site:sites[i],minimumDatum:cruise?.procedural == true ? 1.5:nil,sample:naturalGround)
        }
        activeSites = cruise?.towns.map { sites[$0] } ?? sites
        for j in 0..<side {
            for i in 0..<side {
                let k = (j*side+i)*7
                let x = Double(i)*step-half, z = Double(j)*step-half
                let (h,ink) = sample(x,z,record:k/7)
                grid[k] = Float(x)
                grid[k+1] = Float(h)
                grid[k+2] = Float(z)
                grid[k+6] = Float(ink)
            }
        }
        shapeChannels()
        if let airport, let works = AirportEarthworks(airport) {
            island = [Bool](repeating: false, count: side * side)
            for i in island.indices {
                let k = i * 7, p = Point(Double(grid[k]), Double(grid[k+2]))
                guard let grade = works.grade(p, bed: Double(grid[k+1])) else { continue }
                grid[k+1] = Float(grade.bed)
                island[i] = grade.pad
                stages[i] = -.infinity
                banks[i] = 0
                if grade.pad { coast[i] = 0 }
            }
            protectApproach(airport.mainland + simd_normalize(airport.mainland - airport.center) * 90)
        } else if let airport {
            let bound = simd_length(airport.halfSize) + 1180
            // Reserve one diagonal of the actual mesh beneath the full airfield.
            // Blend the embankment into undisturbed ground outside the fence.
            for j in 0..<side {
                for i in 0..<side {
                    let k = (j*side+i)*7, p = Point(Double(grid[k]),Double(grid[k+2]))
                    if simd_distance_squared(p,airport.center)>bound*bound { continue }
                    let q = simd_max(simd_abs(airport.local(p))-airport.halfSize,Point.zero)
                    let dist = simd_length(q)
                    if dist>1180 { continue }
                    let drain = riparian(p)*fade(210,360,dist)
                    let f = max(drain,fade(step*1.6+100,1180,dist))
                    grid[k+1] = Float(blend(airport.elevation,Double(grid[k+1]),f))
                    if !stages.isEmpty && f == 0 { stages[k/7] = -.infinity }
                    let old = Int(grid[k+6])
                    grid[k+6] = Float(Int(blend(118,Double(old>>16),f)) << 16 | Int(Double(old & 0xff00)*f) & 0xff00 | (old & 255))
                }
            }
            protectApproach(airport.world(Point(0,airport.halfSize.y+90)))
        }
    }

    // A fixed junction cannot climb onto an eight-metre bridge in its first
    // few metres. Bound the local fill apron before surveying approaches.
    // Keep the tide and the actual channel outside the apron unchanged.
    func protectApproach(_ gate: Point) {
        guard !stages.isEmpty else { return }
        let extent = 360.0
        let base = ground(gate)
        let cx = Int(((gate.x+half)/step).rounded()), cy = Int(((gate.y+half)/step).rounded())
        let r = Int(ceil(extent/step))
        for y in max(1,cy-r)...min(side-2,cy+r) {
            for x in max(1,cx-r)...min(side-2,cx+r) {
                let i = y*side+x
                let offset = Point(Double(x),Double(y))*step-half-gate
                let run = simd_length(offset)
                let roof = base+0.065*max(0,run-step*sqrt(2)-24)
                if run<=extent, Double(stages[i])+Alignment.inlandClearance>roof {
                    stages[i] = -.infinity
                }
            }
        }
    }

    private func normals() {
        for j in 0..<side {
            for i in 0..<side {
                let k = (j*side+i)*7
                // Use the same off-tile sample on either side of a join.
                let dx: Double
                if cruise != nil && (i==0 || i==side-1) {
                    let x = Double(i)*step-half, z = Double(j)*step-half
                    dx = Double(Float(sample(x-step,z).0))-Double(Float(sample(x+step,z).0))
                } else { dx = height(i-1,j)-height(i+1,j) }
                let dz: Double
                if cruise != nil && (j==0 || j==side-1) {
                    let x = Double(i)*step-half, z = Double(j)*step-half
                    dz = Double(Float(sample(x,z-step).0))-Double(Float(sample(x,z+step).0))
                } else { dz = height(i,j-1)-height(i,j+1) }
                let n = simd_normalize(SIMD3(dx,step*2,dz))
                grid[k+3] = Float(n.x)
                grid[k+4] = Float(n.y)
                grid[k+5] = Float(n.z)
            }
        }
    }
    // Carve into the original samples before normals, roads and the flight
    // envelope are computed. The channel bed shares the ribbon's long slope.
    private func shapeChannels() {
        for creek in creeks {
            let s = sites[creek.site]
            let end = creek.origin+creek.direction*creek.length
            func coord(_ p: Double) -> Int { min(side-1,max(0,Int((p+half)/step))) }
            let span = creek.amplitude+750
            let minX = coord(min(creek.origin.x,end.x)-span), maxX = coord(max(creek.origin.x,end.x)+span)
            let minZ = coord(min(creek.origin.y,end.y)-span), maxZ = coord(max(creek.origin.y,end.y)+span)
            for j in minZ...maxZ {
                for i in minX...maxX {
                    let k = (j*side+i)*7, p = Point(Double(grid[k]),Double(grid[k+2]))
                    if abs(p.x-s.x)<s.w+52 && abs(p.y-s.z)<s.d+52 { continue }
                    let d = creek.bankDistance(p)
                    if d>480 { continue }
                    let run = simd_dot(p-creek.origin,creek.direction)
                    let z = creek.level(run)
                    let channel = z-0.47+max(0,d-51)*0.086
                    let strength = fade(s.geo=="mountains" ? 710:465,68,d)
                    let bed = blend(Double(grid[k+1]),channel,strength)
                    grid[k+1] = Float(bed)
                    let col = Int(grid[k+6])
                    let moisture = max(col>>16,Int(194*fade(154,14,d)))
                    grid[k+6] = Float((moisture<<16) | (col & 65535))
                }
            }
        }
    }

    // The embankments occupy only part of the flat survey. Reopen tidal
    // inlets on the remaining low ground before grading regional highways.
    // Protect a full grid diagonal around the built parcels and approaches.
    func restoreMarsh(_ site: Directory.Stop,_ reserve: Clearing,_ gates: [(Point,Point)]) {
        let cx = Int((site.x+half)/step), cz = Int((site.z+half)/step)
        let r = Int(ceil(1840/step))
        for j in max(0,cz-r)...min(side-1,cz+r) {
            for i in max(0,cx-r)...min(side-1,cx+r) {
                let k = (j*side+i)*7
                let p = Point(Double(grid[k]),Double(grid[k+2]))
                if airport?.protectsLanding(p) == true { continue }
                let v = p-site.center
                let weight = fade(1590,1100,abs(v.x))*fade(1620,1140,abs(v.y))
                // Retain the dry embankment only where a road leaves town.
                // Leave enough run for a legal ramp before the first inlet.
                for (gate,outward) in gates {
                    let along = simd_dot(p-gate,outward)
                    let q = gate+outward*min(330,max(0,along))
                    let shoulder = fade(111,step,simd_distance(p,q))
                    if shoulder>0 {
                        let h = Double(grid[k+1])
                        grid[k+1] = Float(blend(h,max(h,site.y),shoulder))
                    }
                }
                if weight==0 || reserve.contains(p) { continue }
                let n = noise(p.x/320,p.y/320)+0.32*noise(p.x/88,p.y/88)
                let side = v.y>0 ? 1.0:-1.0
                let feeder = v.x-(side*380+112*sin(v.y/151+phase))
                let bay = abs(v.y)-700+187*sin(v.x/259+phase)+155*n
                let inlet = 103-abs(feeder)+49*n
                let water = max(bay,inlet*fade(256,515,abs(v.y)))
                let tidal = min(1,max(0,(water+83)/191))
                let bed = 4.6-14.5*tidal+6*n
                let original = Double(grid[k+1])
                let h = blend(original,min(original,bed),weight)
                grid[k+1] = Float(h)
                let ink = Int(grid[k+6])
                let lush = min(251,max(0,Int(151+45*n+78*fade(3.5,-3,h))))
                grid[k+6] = Float((Int(blend(Double(ink>>16),Double(lush),weight))<<16) | (ink & 65535))
            }
        }
    }

    func noise(_ x: Double, _ z: Double) -> Double {
        RegionalRelief(seed:seed).noise(x,z)
    }
    // Sample the unmodified basin before accepting a new subdivision.
    // Steep ground, large cuts and submerged parcels thin out the rim.
    func naturalGround(_ p: Point) -> Double { sample(p.x,p.y,natural:true).0 }

    func earthwork(_ site: Directory.Stop,at p: Point) -> Double {
        let h = sample(p.x,p.y,natural:true).0
        let dx = sample(p.x+55,p.y,natural:true).0-sample(p.x-55,p.y,natural:true).0
        let dz = sample(p.x,p.y+55,natural:true).0-sample(p.x,p.y-55,natural:true).0
        let slope = hypot(dx,dz)/110
        let cut = abs(h-site.elevation(p))
        return 0.14*fade(0.065,0.32,slope)+0.1*fade(25,180,cut)+0.24*fade(4,-6,h)
    }

    // Retain the drainage surface between the occupied fingers of a town.
    // One full triangle diagonal around the deepest property must remain
    // on the street datum, even on the coarser streamed mesh.
    func restoreRelief(_ site: Directory.Stop, streets: [RoadEdge], shift: Double = 0) {
        guard site.i != 0 && site.geo != "wetland" else { return }
        let island = site.geo=="islands"
        let reach = step*sqrt(2)+54
        let apron = island ? 275.0:site.geo=="plains" ? 460:830
        let limit = reach+apron
        let center = site.center+Point(shift,0)
        func coord(_ x: Double) -> Int { max(1,min(side-2,Int((x+half)/step))) }
        let rx = island ? 655:site.w+apron+220, rz = island ? 580:site.d+apron+220
        let x0 = coord(center.x-rx), x1 = coord(center.x+rx)
        let z0 = coord(center.y-rz), z1 = coord(center.y+rz)
        let cols = x1-x0+1
        var distance = [Double](repeating:limit*limit,count:cols*(z1-z0+1))
        for e in streets {
            let v = e.b-e.a, len = simd_length_squared(v)
            let left = max(x0,coord(min(e.a.x,e.b.x)-limit))
            let right = min(x1,coord(max(e.a.x,e.b.x)+limit))
            let top = max(z0,coord(min(e.a.y,e.b.y)-limit))
            let bottom = min(z1,coord(max(e.a.y,e.b.y)+limit))
            guard left<=right && top<=bottom else { continue }
            for j in top...bottom {
                for i in left...right {
                    let p = Point(Double(i)*step-half,Double(j)*step-half)-e.a
                    let q = p-v*min(1,max(0,simd_dot(p,v)/len))
                    let k = (j-z0)*cols+i-x0
                    distance[k] = min(distance[k],simd_length_squared(q))
                }
            }
        }
        for j in z0...z1 {
            for i in x0...x1 {
                let k = (j*side+i)*7
                let p = Point(Double(grid[k]),Double(grid[k+2]))
                if airport?.protectsLanding(p) == true { continue }
                let local = p-center, d = sqrt(distance[(j-z0)*cols+i-x0])
                if (site.geo=="coast" || site.geo=="beach") && local.y>0 && abs(local.x)<site.w { continue }
                if creeks.contains(where: { $0.site==site.i && $0.bankDistance(p)<105 }) { continue }
                let rim = max(abs(local.x)-rx,abs(local.y)-rz)
                let strength = fade(0,-apron*0.63,rim)
                if simd_length(local)>self.reach[site.i] { continue }
                guard strength>0 else { continue }
                let base = site.elevation(p), old = Double(grid[k+1])
                let natural = sample(p.x,p.y,natural:true).0
                let gradient = site.geo=="mountains" || site.geo=="snow" ? 0.42:0.18
                let maxChange = max(0,d-reach)*gradient
                let shift = 0.87+0.22*noise(p.x/310,p.y/310)
                let height = base+min(maxChange,max(-maxChange,natural-base))*fade(reach,reach+apron*shift,d)
                let drainage = riparian(p)*fade(reach,reach+110,d)
                grid[k+1] = Float(blend(blend(old,height,strength),natural,drainage))
                if !stages.isEmpty && d<reach { stages[k/7] = -.infinity }
            }
        }
    }

    private func sample(_ x: Double, _ z: Double, natural: Bool = false, record: Int? = nil) -> (Double,Int) {
        let pos = Point(x,z)
        if let region = cruise, region.procedural {
            let land = WorldGeography(seed:seed).sample(pos+region.origin)
            let world = pos+region.origin
            let water = hydrology!.sample(world,ground:land.level)
            var level = water.bed
            if !natural {
                // Only grade occupied land. restoreRelief releases the gaps
                // between streets once the road survey has finished.
                for site in activeSites {
                    let border = max(abs(x-site.x)-site.w,abs(z-site.z)-site.d)
                    if border < 780 {
                        let drain = water.bank*fade(120,265,border)
                        level = blend(site.elevation(pos),level,max(drain,fade(150,780,border)))
                    }
                }
            }
            if let i = record {
                banks[i] = UInt8(min(255,max(0,water.bank*255)))
                if let surface = water.stage, surface>Alignment.sea {
                    // Carry a lake's horizontal stage through the dry lip
                    // instead of stepping it at the nearest wet vertex.
                    stages[i] = Float(water.surface == nil ? min(level-0.02,surface) : surface)
                }
                if water.oceanic {
                    coast[i] = Waterfront.sand(world,map:self)>0.5 ? 1:2
                }
            }
            func byte(_ v: Double) -> Int { Int((255*min(1,max(0,v))).rounded()) }
            // Keep 4 bits for a continuous cultivation mask. Market access
            // fades independently of the municipal and streaming boundaries.
            let basin = fade(-0.48,0.69,noise(world.x/9100,world.y/8600))
            var access = basin * 0.72
            for site in activeSites {
                let q = pos-site.center
                let edge = max(abs(q.x)-site.w,abs(q.y)-site.d)
                let distance = simd_length(q)
                let local = fade(5200,1550,distance)*fade(-320,260,edge)
                access = blend(access,1,local)
            }
            let crop = access * fade(0.22,0.72,land.fertility) * (1-max(land.river,water.bank))
            let bottomland = fade(12,0,level)*land.river*(1-land.arid)
            let moisture = (byte(land.moisture+0.16*land.river+0.44*bottomland+0.38*water.bank) & 0xf0) | (byte(crop)>>4)
            let dry = byte(land.arid)
            return (level, (moisture << 16) | (dry << 8) | byte(land.snow))
        }
        var s = activeSites[0], distance = simd_distance_squared(pos,activeSites[0].center)
        for a in activeSites.dropFirst() {
            let r = simd_distance_squared(a.center,pos)
            if r < distance { distance = r; s = a }
        }
        let u = x-s.x, v = z-s.z, d = sqrt(distance)
        let easting = x+(cruise?.east ?? 0), southing = z+(cruise?.south ?? 0)
        let relief = RegionalRelief(seed:seed)
        let detail = relief.detail(easting,southing)
        let m = detail.m, q = detail.q, f = detail.f, fine = detail.fine
        let n = detail.n, crag = detail.crag
        let arid, drift, east, rim: Double
        var y: Double
        if let region = cruise {
            // This is a global field. Only the small town catchment and a
            // shared highway pass may depend on the square's local frame.
            let world = Point(easting,southing)
            let regionHeight = relief.height(world,detail,metro:region.metro)
            let hills = regionHeight.hills
            y = regionHeight.level
            let local = fade(5560,2050,d+250*n)
            arid = s.geo=="desert" ? local:0
            drift = s.geo=="snow" ? local:0
            east = (s.geo=="wetland" || s.geo=="estuary") ? local:0
            rim = 3200
            if abs(x)>half-1750 || abs(z)>half-1750 {
                var distance = simd_distance_squared(pos,x<0 ? region.westPass:region.eastPass)
                if let p = z<0 ? region.northPass:region.southPass {
                    distance = min(distance,simd_distance_squared(pos,p))
                }
                y = blend(y,75+35*hills+11*n,fade(1750,310,sqrt(distance)))
            }
        } else {
            let span = fade(8700,16500,-z)*fade(-18000,-10600,x)*fade(11300,4000,x)
            let spine = -16700-1920*sin(0.00035*x+phase*0.1)
            let ridge = span*fade(6800,0,abs(z-spine))
            arid = fade(9100,3270,hypot(x+16900,z+15400)+n*970)
            let prairie = fade(8200,3150,hypot(x+9360,z+3110))
            drift = fade(7600,2650,hypot(x+9430,z+19200)+n*1300)
            let hills = (1-prairie)*(0.5+0.5*noise(x*0.000199,z*0.000199))
            let rocky = fade(7300,2400,hypot(x+7300,z-9760))
            y = 65+n*75+hills*(255+448*n)+fade(7500,11500,-z)*155
            y += span*279+ridge*(420+785*crag)+rocky*(340+460*crag+300*n)
            if arid>0 {
                let mesa = fade(0.34,0.49,crag)*fade(0.01,0.18,m+0.14*f)
                y = blend(y,194+mesa*206+66*n+14*cos(x*0.023+5*q+z*0.003),arid)
            }
            east = fade(6000,14100,x)*fade(-8400,-500,z)
            y = blend(y,14+51*n,east)
            let roll = 590*sin(x/1230+phase)+490*sin(x/593)+n*1040
            let shore = 10800+3230*sin(x*0.000195)+roll
            y = blend(y,min(y,6+0.075*(shore-z)+26*q),fade(shore-3500,shore-300,z))
            // Preserve the authored quays through a seed change. Only the river
            // beyond the port's boundary picks up the new watershed.
            let center = 118*sin(z/505+phase*0.31)+64*sin(z/293+phase)
            let channel = center+fade(2960,6600,abs(z))*(595*sin(0.0011*z+phase)+380*m)
            let width = 124+28*sin(z/335+phase)+120*min(1,max(0,z/1300))
            let bank = abs(x-channel)-width-min(2500,max(0,z-2580))*0.48-fade(6300,10500,z)*1260
            y = blend(y,min(y,max(-42,bank*(0.17+0.08*n))),fade(-16300,-10320,z))
            // A low terrace protects the port survey. Round the unoccupied
            // corners and let the surrounding relief climb out at uneven rates.
            // Only the navigable channel needs a recessed bed. The native mesh
            // now continues under the *land* all the way to the quay.
            let dx = abs(x)-2390, dz = abs(z)-2050
            rim = hypot(max(0,dx),max(0,dz))+min(0,max(dx,dz))-910
            if rim<2000 {
                let ramp = fade(30,1670+290*q,rim)
                let cut = fade(105,5,bank)
                let terrace = -0.095-10*cut+max(0,rim)*0.009
                y = blend(terrace,y,ramp)
            }
        }
        if s.i>0 && d<3930 {
            let wiggle = 128*q+74*f+38*fine
            var local = y, buffer = 590.0
            var border = max(abs(u)-s.w,abs(v)-s.d)
            switch s.geo {
            case "plains" where cruise != nil: local = s.y+29*n+11*q
            case "desert" where cruise != nil: local = s.y+48*n+208*fade(0.38,0.59,crag)*fade(0,0.23,m)
            case "basin":
                local = max(-26,(hypot(u*0.68,(v-2250)*1.23)+wiggle-1240)*0.134)+71*n
            case "mountains":
                local = 489+max(0,abs(v+0.17*u+wiggle)-405)*(0.29+0.27*crag)+131*n
                buffer = 810
            case "snow":
                local = 639+(abs(v+wiggle)*0.18+366*crag)*fade(420,2340,abs(v))+82*n
            case "hills":
                local = 259+221*n+76*cos(0.0026*u+0.0017*v+q)
            case "valley":
                let river = abs(v-1450-128*sin(u*0.003+phase)-wiggle*0.5)
                local = max(-19,(river-115)*0.17)+58*n
            case "wetland":
                local = 3.5+24*n+5*fine-21*fade(152,35,abs(v-1320-240*sin(u*0.0037+q)))
                buffer = 175
            case "estuary":
                let mouth = 1440+0.19*u+sin(0.002*u+phase)*140
                local = min(27+53*n,(mouth-v+wiggle)*0.069)
                if v>mouth+320 { local = max(local,46*n-14+7*sin(u*0.008+v*0.005)) }
            case "beach":
                local = min(28+24*n,(1100-v+55*q+104*sin(u*0.00152+phase))*0.048)
                buffer = 175
            case "islands":
                let oval = hypot(abs(u)-814,v*1.12)
                local = min(max(-48,(746-oval+wiggle*0.46)*0.24),0.14*(abs(u)-165))
                local = max(local,(392-hypot(u-164,v+1760)+wiggle)*0.38,(400-hypot(u+1910,v-1430)+wiggle)*0.27)
                border = hypot((abs(u)-810)*0.88,v)-534
                buffer = 175
            case "coast":
                local = v>400 ? max(-56,(709-v+wiggle*0.54)*0.32) : max(36,(-v-540)*(0.37+0.29*crag)+130*n)
                if v>1600 { local = max(local,(460-hypot(u-1720,v-2160)+wiggle)*0.71) }
                buffer = v<0 ? 512 : 175
            default: break
            }
            y = blend(y,local,fade(reach[s.i],2260,d))
            if !natural { y = blend(s.elevation(pos),y,fade(0,buffer,border)) }
            if s.geo=="islands" {
                let cut = -12+20*fade(127,248,abs(u))
                y = blend(y,min(y,cut),fade(305,105,abs(v))*fade(340,245,abs(u)))
            }
        }
        if cruise==nil { y = blend(y,-85,fade(20400,24600,max(abs(x),abs(z))+n*1660)) }
        let reed = east*fade(11400,7500,z)*fade(13,1,y)
        // The authored port shelf is low, dry ground. Reserve sand for
        // actual shores instead of outlining the survey boundary in beige.
        let beach = fade(5,-1,y)*(1-reed)*fade(450,1480,rim+180*q)
        func byte(_ a: Double) -> Int { Int((min(1,max(0,a))*255).rounded()) }
        let forest = fade(285,580,y)*fade(1490,1010,y+q*120)
        let moisture = byte(0.47+n*0.38+reed*0.32+forest*0.28)
        let dry = byte(arid+beach*0.69)
        let snow = byte(max(drift,fade(1100,1430,y+q*175)))
        return (y,(moisture << 16) | (dry << 8) | snow)
    }

    private func height(_ i: Int, _ j: Int) -> Double {
        Double(grid[(min(side-1,max(0,j))*side+min(side-1,max(0,i)))*7+1])
    }
    // One cell of an adjacent region can participate in a cross-border
    // block. Sample its triangles with the same Float vertex quantization.
    func apronHeight(_ p: Point) -> Double {
        if max(abs(p.x),abs(p.y))<=half { return ground(p) }
        let x = floor(p.x/step)*step, z = floor(p.y/step)*step
        let u = (p.x-x)/step, v = (p.y-z)/step
        func h(_ x: Double,_ z: Double) -> Double { Double(Float(sample(x,z).0)) }
        let a = h(x+step,z), b = h(x,z+step)
        if u+v<=1 { return h(x,z)*(1-u-v)+a*u+b*v }
        return h(x+step,z+step)*(u+v-1)+a*(1-v)+b*(1-u)
    }

    func ground(_ p: Point) -> Double {
        let a = (p.x+half)/step, b = (p.y+half)/step
        let i = Int(floor(a)), j = Int(floor(b)), u = a-floor(a), v = b-floor(b)
        let q = height(i+1,j), r = height(i,j+1)
        if u+v<=1 { return height(i,j)*(1-u-v)+q*u+r*v }
        return height(i+1,j+1)*(u+v-1)+q*(1-v)+r*(1-u)
    }

    private func stage(_ i:Int) -> Float {
        let bed = grid[i*7+1]
        let level = stages[i]
        // Dry vertices extend the surface a short distance below the bank.
        // Keep water off engineered pads where the terrain has been raised.
        return level.isFinite ? max(level,bed-12) : bed-3
    }

    // Unclipped water mesh elevation, including its extension beneath dry
    // banks. The shoreline survey intersects this and the sea separately.
    func waterPlane(_ p:Point) -> Double {
        guard !stages.isEmpty else { return Alignment.sea }
        let a = min(Double(side-1),max(0,(p.x+half)/step))
        let b = min(Double(side-1),max(0,(p.y+half)/step))
        let x = min(side-2,Int(a)), y = min(side-2,Int(b))
        let i = y*side+x, j = i+side, u = a-Double(x), v = b-Double(y)
        let r = Double(stage(i+1)), s = Double(stage(j))
        if u+v<=1 { return Double(stage(i))*(1-u-v)+r*u+s*v }
        return Double(stage(j+1))*(u+v-1)+r*(1-v)+s*(1-u)
    }

    func waterLevel(_ p:Point) -> Double? {
        let bed = ground(p)
        let h = max(Alignment.sea,waterPlane(p))
        return h>bed ? h:nil
    }

    func riparian(_ p:Point) -> Double {
        guard !banks.isEmpty else { return 0 }
        let x = min(side-1,max(0,Int(((p.x+half)/step).rounded())))
        let y = min(side-1,max(0,Int(((p.y+half)/step).rounded())))
        return Double(banks[y*side+x])/255
    }

    /// Cultivation in the original survey, before write() packs the
    /// urban coverage and coast flags into the same vertex attribute.
    func cultivation(_ p:Point) -> Double {
        guard cruise?.procedural == true else { return 0 }
        let x = min(side-1,max(0,Int(((p.x+half)/step).rounded())))
        let y = min(side-1,max(0,Int(((p.y+half)/step).rounded())))
        return Double((Int(grid[(y*side+x)*7+6]) >> 16) & 15)/15
    }

    func isWet(_ p:Point) -> Bool { waterLevel(p) != nil }

    /// Match the interpolated sand layer of the actual ground triangle.
    /// A beach selected at the waterline may turn to rock farther inland.
    func sandyBank(_ p:Point) -> Bool {
        guard !coast.isEmpty, ground(p)<1.5 else { return false }
        let a = (p.x+half)/step, b = (p.y+half)/step
        guard a>=0, b>=0, a<Double(side-1), b<Double(side-1) else { return false }
        let x = Int(a), z = Int(b), u = a-Double(x), v = b-Double(z)
        let i = z*side+x, j = i+side
        func sand(_ index:Int) -> Double { coast[index]==1 ? 1:0 }
        if u+v<=1 { return sand(i)*(1-u-v)+sand(i+1)*u+sand(j)*v >= 0.6 }
        return sand(j+1)*(u+v-1)+sand(i+1)*(1-v)+sand(j)*(1-u) >= 0.6
    }

    func oceanShore(_ p:Point) -> Bool {
        guard let region = cruise, let hydrology, isWet(p) else { return false }
        let world = region.origin+p
        let h = WorldGeography(seed:seed).height(world)
        let kind = hydrology.sample(world,ground:h).kind
        return kind == .ocean || kind == .estuary
    }

    // Both sides of a through route must agree on the height at a pass,
    // including when a channel on the far side needs a bridge approach.
    func crossingDatum(_ p:Point) -> Double {
        guard let region = cruise, let hydrology else { return -Double.infinity }
        let terrain = WorldGeography(seed:seed)
        let axis = abs(p.x)>abs(p.y) ? Point(1,0) : Point(0,1)
        let tangent = Point(-axis.y,axis.x)
        var h = -Double.infinity
        // Bound the adjoining triangles, not just the centreline. Reserve
        // the first 110 m for one diagonal and a full 22 m deck piece.
        // Both neighbours use the same absolute survey and slope budget.
        for k in -16...16 {
            let center = region.origin+p+axis*(Double(k)*step)
            for offset in -1...1 {
                let world = center+tangent*(Double(offset)*step)
                let w = hydrology.sample(world,ground:terrain.height(world))
                var deck = w.bed<Alignment.sea+1 ? Alignment.deck : -Double.infinity
                if let level = w.surface, level>Alignment.sea {
                    deck = max(deck,level+Alignment.inlandClearance)
                }
                let run = max(0,Double(abs(k))*step-110)
                h = max(h,deck+0.15-run*0.025)
            }
        }
        return h
    }

    func write(to bytes: inout Data,directory d: inout Directory) {
        if !stages.isEmpty {
            for i in stages.indices { stages[i] = stage(i) }
            d.inlandWater = InlandWater.emit(grid,side:side,stages:stages,coast:coast,to:&bytes)
        }
        d.stops = sites
        normals()
        if let region = cruise {
            // Preserve the seven-float vertex layout. A 6/5/5 biome plus
            // eight bits of urban coverage fits exactly into a Float.
            for i in stride(from:0,to:grid.count,by:7) {
                let p = Point(Double(grid[i]),Double(grid[i+2]))
                let slope = hypot(Double(grid[i+3]),Double(grid[i+5]))/max(0.001,Double(grid[i+4]))
                let f = region.metro.sample(p+region.origin,elevation:Double(grid[i+1]),slope:slope)
                let old = Int(grid[i+6])
                // 2 marine shore bits, then humidity/crops/aridity/snow
                // in 3/4/4/3 bits, and eight bits for urban coverage.
                let biome = region.procedural ?
                    (Int(coast[i/7])<<14) | ((old>>21)<<11) | (((old>>16)&15)<<7)
                    | (((old>>12)&15)<<3) | ((old>>5)&7) :
                    ((old>>18)<<10) | (((old>>11)&31)<<5) | ((old>>3)&31)
                grid[i+6] = Float((biome<<8) | Int((255*f.density).rounded()))
            }
        }
        // Keep the signed biome mask at reclaimed shorelines only. On
        // land the shader blends by distance from the actual perimeter.
        if let airport, airport.shoreline != nil {
            for i in stride(from:0,to:grid.count,by:7) {
                let p = Point(Double(grid[i]),Double(grid[i+2]))
                if airport.contains(p,margin:55) { grid[i+6] = -max(1,grid[i+6]) }
            }
        }
        d.vertices = bytes.store(grid)
        d.vertexCount = grid.count/7
        var indices = [UInt32]()
        indices.reserveCapacity((side-1)*(side-1)*6)
        for j in stride(from:0,to:side-1,by:32) {
            for i in stride(from:0,to:side-1,by:32) {
                let start = indices.count
                for z in j..<j+32 {
                    for x in i..<i+32 {
                        if max(height(x,z),height(x+1,z),height(x,z+1),height(x+1,z+1)) < -3.5 { continue }
                        // The exact seawall and grass cap replace these cells.
                        // All surrounding bed vertices are below low tide.
                        if !island.isEmpty {
                            let i = z * side + x
                            if island[i] || island[i+1] || island[i+side] || island[i+side+1] { continue }
                        }
                        let a = UInt32(z*side+x), b = a+UInt32(side)
                        indices.append(contentsOf:[a,b,a+1,a+1,b,b+1])
                    }
                }
                let count = indices.count-start
                if count>0 {
                    d.patches.append(.init(x:Float(Double(i+16)*step-half),z:Float(Double(j+16)*step-half),
                                           start:start,len:count))
                }
            }
        }
        d.indices = bytes.store(indices)
        d.indexCount = indices.count
        if cruise != nil { return }
        for i in sites.indices {
            let c = sites[i].camera
            let h = Float(ground(Point(Double(c[0]),Double(c[2]))))+230
            d.stops[i].camera[1] = max(h,c[1])
        }
        let count = 280*sites.count
        var path = [Float]()
        for i in 0..<count { path.append(contentsOf:flight(Double(i)/280)) }
        d.tour = .init(offset:bytes.store(path),count:count)
    }

    private func stop(_ i: Int) -> Directory.Stop { sites[(i+sites.count)%sites.count] }
    private func track(_ leg: Double) -> Point {
        let i = Int(floor(leg)), u = leg-floor(leg)
        let t = u-0.68*sin(2 * .pi * u)/(2 * .pi)
        let a = stop(i-1).center, b = stop(i).center, c = stop(i+1).center, d = stop(i+2).center
        let h = 2*a-5*b+4*c-d
        let k = 3*(b-c)+d-a
        return b + (0.5*t) * ((c-a)+t*(h+t*k))
    }
    private func flight(_ leg: Double) -> [Float] {
        let p = track(leg), dir = track(leg+0.006)-track(leg-0.006)
        let i = Int(leg), t = leg-Double(i)
        let crest = pow(sin(.pi*leg),2)
        func altitude(_ s: Directory.Stop) -> Double {
            s.y + (s.i==0 ? 510 : s.geo=="coast" ? 675 : s.geo=="mountains" ? 840 : 455)
        }
        var y = blend(altitude(stop(i)),altitude(stop(i+1)),t*t*(3-2*t))+1470*crest
        for j in -20...20 {
            let a = track(leg+Double(j)*0.009)
            y = max(y,ground(a)+305-0.52*simd_distance(a,p))
        }
        let tilt = 0.54+0.26*crest+0.035*sin(leg*2 * .pi)
        return [Float(p.x),Float(y),Float(p.y),Float(atan2(dir.x,-dir.y)),Float(tilt),55]
    }
}
