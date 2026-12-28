import Foundation
import simd

/// Temporary 8 m cells. Reserve what actually got built, including roof
/// overhangs, viaducts, station forecourts and streets with no buildings.
/// The 2 MiB bitset is released before generating the distant city texture.
struct PlantingMask {
    private static let side = Int(CruiseColumn.width/8)
    private var bits = [UInt64](repeating:0,count:side*side/64)

    private func index(_ x: Double) -> Int {
        Int(floor(x / 8)) + Self.side/2
    }
    mutating func reserve(_ lo:Point,_ hi:Point) {
        let x0 = max(0,index(lo.x)), x1 = min(Self.side-1,index(hi.x))
        let z0 = max(0,index(lo.y)), z1 = min(Self.side-1,index(hi.y))
        guard x1>=x0, z1>=z0 else { return }
        let start = UInt64.max << (x0 & 63), end = UInt64.max >> (63 - (x1 & 63))
        for z in z0...z1 {
            let row = z*(Self.side/64)
            if x0/64 == x1/64 {
                bits[row+x0/64] |= start & end
            } else {
                bits[row+x0/64] |= start
                for i in (x0/64+1)..<(x1/64) { bits[row+i] = .max }
                bits[row+x1/64] |= end
            }
        }
    }
    func contains(_ p:Point) -> Bool {
        let x = index(p.x), z = index(p.y)
        if x<0 || z<0 || x>=Self.side || z>=Self.side { return true }
        return bits[z*(Self.side/64)+x/64] & (1 << (x & 63)) != 0
    }

    // Sample the original built footprint, so planting one clump
    // cannot propagate a line of trees across an empty plain.
    func besideDevelopment(_ p:Point) -> Bool {
        guard max(abs(p.x),abs(p.y))<CruiseColumn.width/2-36, !contains(p) else { return false }
        let east = Point(30,0), south = Point(0,30)
        return contains(p+east) || contains(p-east) || contains(p+south) || contains(p-south)
    }

    mutating func protect(_ draws:[Directory.Batch],_ bytes:Data) {
        bytes.withUnsafeBytes { raw in
            for g in draws where !g.global {
                let data = raw.baseAddress!.advanced(by:g.offset).assumingMemoryBound(to:Float.self)
                for j in 0..<g.count {
                    let v = data.advanced(by:16*j)
                    let p = Point(Double(v[0]),Double(v[2]))
                    let size = Point(Double(v[4]),Double(v[6]))
                    if v[7]==39 { // field quadrilaterals use three offsets from the first corner
                        let c = Point(Double(v[13]),Double(v[14])), e = Point(Double(v[12]),Double(v[15]))
                        let lo = simd_min(simd_min(.zero,size),simd_min(c,e))
                        let hi = simd_max(simd_max(.zero,size),simd_max(c,e))
                        reserve(p+lo-3,p+hi+3)
                    } else {
                        let angle = Double(v[3])
                        let r = 0.5*(size*abs(cos(angle))+Point(size.y,size.x)*abs(sin(angle))) + 5
                        reserve(p-r,p+r)
                    }
                }
            }
        }
    }
}

/// Secondary growth in unbuilt portions of a metropolitan catchment. The
/// old forest pass stays responsible for wilderness and high mountains.
enum UrbanGroves {
    static func plant(_ tile:CruiseColumn,_ map:Landscape,_ clear:Clearing,mask initial:PlantingMask,
                      to bytes:inout Data,directory d:inout Directory) {
        guard tile.procedural, tile.metro.urbanWeight>0, (d.streetNetwork?.metroMetres ?? 0)>0 else { return }
        var mask = initial
        let biome = WorldGeography(seed:map.seed)
        for j in -16..<16 {
            for i in -16..<16 {
                let corner = Point(Double(i*1024),Double(j*1024))
                var trees = [Float]()
                for v in 0..<4 {
                    for u in 0..<4 {
                        let patch = corner + Point(Double(u*256),Double(v*256))
                        let mid = patch+128
                        // A dry floodplain can lie below the zero datum. Its
                        // water table supports trees even when the ground is
                        // too low for housing. Check actual water at each root.
                        let ground = map.ground(mid)
                        let density = tile.metro.sample(tile.origin+mid,elevation:max(ground,5)).density
                        if density<0.09 { continue }
                        let site = biome.sample(tile.origin+mid)
                        if site.arid>0.85 || site.level>565 { continue }
                        let floodplain = site.river * fade(12,0,ground)
                        let climate = (0.45+max(floodplain,site.moisture)*0.74)*(1-site.arid)
                        let potential = climate * fade(0.09,0.34,density) * fade(565,335,site.level)
                        for k in 0..<16 {
                            let cell = patch+Point(Double(k%4)*64,Double(k/4)*64)
                            var state = planKey(cell+tile.origin,map.seed ^ 0xab1683c5)
                            func draw() -> Double {
                                state = state &* 1664525 &+ 1013904223
                                return Double(state)/4294967296
                            }
                            let p = cell+Point(draw(),draw())*64
                            let world = p+tile.origin
                            if mask.contains(p) || map.isWet(p) || clear.contains(p) { continue }
                            let gradient = Point(map.ground(p+Point(24,0))-map.ground(p-Point(24,0)),
                                                 map.ground(p+Point(0,24))-map.ground(p-Point(0,24)))/48
                            let grade = simd_length(gradient)
                            let hill = fade(0.025,0.082,grade)
                            let bank = max(map.riparian(p),floodplain)
                            let patchiness = map.noise(world.x/271,world.y/211) + 0.46*map.noise(world.x/97,world.y/102)
                            let grove = fade(-0.50,0.42,patchiness+0.2*hill)
                            // Leave flat cultivated interiors open. The
                            // field mask also drives the Metal crop layer.
                            let tilled = fade(0.24,0.60,map.cultivation(p)) * (1-hill) * (1-bank)
                            let odds = potential*(1-tilled)*(0.06+0.31*grove+0.56*hill*grove+0.39*bank)
                            let sample = draw()
                            let pocket = sample>odds
                            if pocket {
                                // Spare corners between lots and streets get
                                // small groups of shade trees. Leave fields,
                                // exposed dry ground and hill groves intact.
                                guard density>0.24, density<0.78, grade<0.053,
                                      site.arid<0.58, tilled<0.4, sample<odds+0.38*climate,
                                      initial.besideDevelopment(p) else { continue }
                            }
                            // Long strips of timber survive on contours and along streams.
                            let angle = atan2(gradient.x,-gradient.y)+(draw()-0.5)*(grade>0.02 ? 0.72:6.28)
                            let axis = Point(cos(angle),sin(angle)), normal = Point(-axis.y,axis.x)
                            let reach = pocket ? 8+draw()*10:22+draw()*35, depth = pocket ? 6+draw()*5:11+draw()*15
                            let mature = pocket ? 7+2*draw():9+6*draw()+4*grove
                            let tint = 0.39+0.16*draw()-0.12*hill
                            let number = pocket ? 5:Int(6+10*grove+9*hill+8*bank)
                            for _ in 0..<number {
                                let t = draw()*6.283185, radius = sqrt(draw())
                                let dx = reach*radius*cos(t), dz = depth*radius*sin(t)
                                let q = p+axis*dx+normal*dz
                                let size = mature*(0.52+0.6*draw()), width = size*(0.61+0.29*draw())
                                let tone = tint*(0.77+0.34*draw()), yaw = draw()*6.283185
                                if mask.contains(q) || clear.contains(q) || map.isWet(q) ||
                                    map.airport?.contains(q,margin:52)==true ||
                                    d.regionalRail?.near(q)==true || d.metroRail?.near(q)==true { continue }
                                let h = map.ground(q)
                                if h < (floodplain>0.1 ? Alignment.sea+0.5:0.75) { continue }
                                let snow = site.snow*0.26
                                trees += [Float(q.x),Float(h-0.55),Float(q.y),Float(yaw),
                                          Float(width),Float(size),Float(width),9,Float(tone*0.58+snow),
                                          Float(tone+snow),Float(tone*0.45+snow),0,0,0,0,0]
                                mask.reserve(q-2,q+2)
                            }
                        }
                    }
                }
                guard !trees.isEmpty else { continue }
                d.draws.append(.init(x:Float(corner.x+512),z:Float(corner.y+512),mesh:"crown",level:0,
                    offset:bytes.store(trees),count:trees.count/16,global:false,skyline:false))
            }
        }
    }
}
