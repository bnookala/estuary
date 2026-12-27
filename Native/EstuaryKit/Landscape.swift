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
    func elevation(_ p: Point) -> Double { y + (p.y-z)*grade }
}

// Coordinates are east and south in metres. Every region uses the same
// height samples at its boundary. One unit of the vertex colour is 1 / 255.
final class Landscape {
    let seed: UInt32
    let phase: Double
    let sites: [Directory.Stop]
    let creeks: [Creek]
    let cruise: CruiseColumn?
    let activeSites: [Directory.Stop]
    private let reach: [Double]
    private let side: Int, step: Double, half: Double
    private var grid: [Float]

    init(directory d: Directory, cruise: CruiseColumn? = nil) {
        self.cruise = cruise
        seed = UInt32(d.seed)
        phase = d.phase
        sites = d.stops
        activeSites = cruise?.towns.map { d.stops[$0] } ?? d.stops
        creeks = Creek.network(d.stops,seed:cruise?.seed ?? UInt32(d.seed)).filter {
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
        for j in 0..<side {
            for i in 0..<side {
                let k = (j*side+i)*7
                let x = Double(i)*step-half, z = Double(j)*step-half
                let (h,ink) = sample(x,z)
                grid[k] = Float(x)
                grid[k+1] = Float(h)
                grid[k+2] = Float(z)
                grid[k+6] = Float(ink)
            }
        }
        shapeChannels()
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
                let n = simd_normalize(SIMD3(dx,step*2,height(i,j-1)-height(i,j+1)))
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

    private func value(_ i: Int, _ j: Int) -> Double {
        var t = seed ^ UInt32(truncatingIfNeeded:i*1619) ^ UInt32(truncatingIfNeeded:j*6971)
        t = (t ^ (t >> 16)) &* 0x7feb352d
        t = (t ^ (t >> 15)) &* 0x846ca68b
        return Double(t ^ (t >> 16))/2147483648 - 1
    }
    func noise(_ x: Double, _ z: Double) -> Double {
        let i = Int(floor(x)), j = Int(floor(z))
        let u = fade(0,1,x-Double(i)), v = fade(0,1,z-Double(j))
        return blend(blend(value(i,j),value(i+1,j),u),blend(value(i,j+1),value(i+1,j+1),u),v)
    }
    private func sample(_ x: Double, _ z: Double) -> (Double,Int) {
        let pos = Point(x,z)
        var s = activeSites[0], distance = simd_distance_squared(pos,activeSites[0].center)
        for a in activeSites.dropFirst() {
            let r = simd_distance_squared(a.center,pos)
            if r < distance { distance = r; s = a }
        }
        let u = x-s.x, v = z-s.z, d = sqrt(distance)
        let easting = x+(cruise?.east ?? 0)
        let m = noise(easting*0.00047,z*0.00047), q = noise(easting*0.00129,z*0.00129)
        let f = noise(easting*0.0037,z*0.0037), fine = noise(easting*0.0094,z*0.0094)
        let n = 0.56*m+0.26*q+0.127*f+0.053*fine
        let crag = 1-abs(m+0.51*q+0.265*f+0.152*fine)
        let arid, drift, east, rim: Double
        var y: Double
        if cruise != nil {
            // Broad drainage basins and uplands are continuous in world
            // space. Local geography can influence only its own catchment.
            let belt = noise(easting/14400,z/9400)
            let hills = noise(easting/5080,z/4100)
            let ridge = fade(-0.08,0.81,belt+0.28*hills)
            y = 75+123*hills+92*n+ridge*(293+647*crag+280*n)
            let shore = 4800+7300*noise(easting/12400,19)+1480*m
            y = min(y,max(-72,0.102*(shore-z)+42*q))
            let local = fade(5560,2050,d+250*n)
            arid = s.geo=="desert" ? local:0
            drift = s.geo=="snow" ? local:0
            east = (s.geo=="wetland" || s.geo=="estuary") ? local:0
            rim = 3200
            // A shared dry saddle at the highway join keeps grade and
            // bridge decisions independent of the neighbouring builder.
            let pass = fade(1750,310,hypot(abs(x)-half,z))
            y = blend(y,75+35*hills+11*n,pass)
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
            y = blend(s.elevation(pos),y,fade(0,buffer,border))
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
    func ground(_ p: Point) -> Double {
        let a = (p.x+half)/step, b = (p.y+half)/step
        let i = Int(floor(a)), j = Int(floor(b)), u = a-floor(a), v = b-floor(b)
        let q = height(i+1,j), r = height(i,j+1)
        if u+v<=1 { return height(i,j)*(1-u-v)+q*u+r*v }
        return height(i+1,j+1)*(u+v-1)+q*(1-v)+r*(1-u)
    }

    func write(to bytes: inout Data,directory d: inout Directory) {
        normals()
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
