import Foundation
import simd

/// Keep the understory out of streets, fields, farm yards and open water.
struct Clearing {
    private var cells = Set<SIMD2<Int>>()
    private func cell(_ p: Point) -> SIMD2<Int> {
        SIMD2(Int(floor(p.x/14)),Int(floor(p.y/14)))
    }
    mutating func reserve(_ p: Point,_ radius: Double) {
        let low = cell(p-radius), high = cell(p+radius)
        for x in low.x...high.x {
            for z in low.y...high.y { cells.insert(SIMD2(x,z)) }
        }
    }
    func contains(_ p: Point) -> Bool { cells.contains(cell(p)) }
}

/// Five-sided distant crowns keep a wooded ridge readable before the
/// detailed Blender conifers appear. Roots enter the slope by several metres.
enum Woodlands {
    /// Open the interiors of working fields. Retain the occasional
    /// mature tree, with more shelter along the uncultivated margins.
    static func fieldOpening(cultivation: Double, elevation: Double, grade: Double,
                             bank: Double, density: Double) -> Double {
        let lowland = fade(2,11,elevation)*fade(240,150,elevation)
        let rural = fade(0.09,0.025,density)
        let level = fade(0.085,0.025,grade)
        let dry = fade(0.20,0.025,bank)
        return 0.94*fade(0.23,0.65,cultivation)*lowland*rural*level*dry
    }

    static func firMesh() -> [Float] {
        var data = [Float]()
        for k in 0..<5 {
            let a = Double(k)*2 * .pi/5, b = Double(k+1)*2 * .pi/5
            let normal = simd_normalize(SIMD3(cos((a+b)/2),0.37,sin((a+b)/2)))
            for p in [SIMD3(cos(a)*0.5,0.06,sin(a)*0.5),SIMD3(0,1,0),SIMD3(cos(b)*0.5,0.06,sin(b)*0.5)] {
                data.append(contentsOf:[Float(p.x),Float(p.y),Float(p.z),Float(normal.x),Float(normal.y),Float(normal.z),0])
            }
        }
        return data
    }
    static func plant(map: Landscape, clear: Clearing, to bytes: inout Data, directory d: inout Directory) -> Int {
        let streaming = map.cruise != nil
        if !streaming {
            let mesh = firMesh()
            d.meshes["conifer"] = .init(offset:bytes.store(mesh),count:mesh.count/7)
        }
        var state = (map.cruise?.seed ?? map.seed) ^ 0x97f99c71
        func rand() -> Double {
            state = state &* 1664525 &+ 1013904223
            return Double(state)/4294967296
        }
        var count = 0
        // High country, the maritime range and the foothills. Use the same
        // spatial noise on both sides of a batch boundary.
        let rows = streaming ? -32...31 : -43...29
        let cols = streaming ? -32...31 : -27...23
        for j in rows {
            for i in cols {
                let x = Double(i*512), z = Double(j*512)
                let highland = z < -9400 && z > -22000 && x > -13700 && x < 11200
                let maritime = z>4300 && z<12700 && x < -3200
                if !streaming && !highland && !maritime { continue }
                let site = map.activeSites.min { simd_distance_squared($0.center,Point(x+256,z+256)) <
                                           simd_distance_squared($1.center,Point(x+256,z+256)) } ?? map.sites[0]
                let ecology = map.cruise.flatMap { tile in
                    tile.procedural ? WorldGeography(seed:map.seed).sample(tile.origin+Point(x+256,z+256)) : nil
                }
                if let land = ecology, land.level < -85 || land.arid > 0.96 { continue }
                let alpine = ecology.map { $0.level>255 || $0.river>0.55 } ?? (site.geo=="mountains" || site.geo=="snow" || site.geo=="coast")
                let spacing = ecology != nil ? (alpine ? 19.0:34.0) :
                    streaming ? (alpine ? 26.0:37.0):alpine ? 14.5:19.5
                if streaming && ecology == nil && site.geo=="desert" && simd_distance(site.center,Point(x,z))<4200 { continue }
                let rows = Int(512/spacing)
                var instances = [Float]()
                instances.reserveCapacity(rows*rows*8)
                for iz in 0..<rows {
                    for ix in 0..<rows {
                        let u = x+(Double(ix)+rand())*512/Double(rows)
                        let v = z+(Double(iz)+rand())*512/Double(rows)
                        let rim = map.activeSites.isEmpty ? 10000 : max(abs(u-site.x)-site.w,abs(v-site.z)-site.d)
                        if rim < -440 && site.geo != "mountains" { continue }
                        let p = Point(u,v), h = map.ground(p)
                        if h<(ecology == nil ? 64 : 0) || map.isWet(p) || h>1790 || clear.contains(p) || map.airport?.reserves(p,margin:48)==true { continue }
                        if d.metroRail?.near(p)==true { continue }
                        let east = u+(map.cruise?.east ?? 0)
                        let south = v+(map.cruise?.south ?? 0)
                        let n = map.noise(east/496,south/496)+0.54*map.noise(east/119,south/119)
                        let grove = ecology == nil ? fade(-0.73,0.24,n+0.26) : fade(-0.17,0.47,n+0.12)
                        let timberline = fade(1760,1200,h+n*175)
                        let high = fade(175,395,h)
                        let transition = fade(-380,210,rim+190*n)
                        let garden = site.geo=="mountains" ? 0.32:0.13
                        let wet = ecology.map { (0.39+0.89*$0.moisture)*(1-$0.arid) } ?? 1
                        let trees = wet*grove*(0.14+0.79*high+0.46*(ecology?.river ?? 0))
                        let bank = map.riparian(p)
                        let riparian = bank*(0.24+0.59*grove)
                        let cover = max(trees,riparian)*timberline*blend(garden,1,transition)
                        let sample = rand()
                        if sample>cover { continue }
                        let slope = abs(map.ground(p+Point(8,0))-h)+abs(map.ground(p+Point(0,8))-h)
                        var density = 0.0
                        if let tile = map.cruise, slope<1.4 {
                            density = tile.metro.sample(p+tile.origin,elevation:h).density
                            if density>0.35 { continue }
                        }
                        if slope>15 || (slope>9 && rand()<0.38) { continue }
                        let size = (11+rand()*15+max(0,4*n))*(0.66+0.34*transition)
                        let w = size*(0.41+0.23*rand()), foot = min(5,1.2+slope*0.49)
                        let tint = Float(0.75+0.42*rand()+0.11*n)
                        let snow = Float(max(fade(965,1340,h),ecology?.snow ?? (site.geo=="snow" ? 0.71:0)))
                        let r = (0.172+snow*0.26)*tint
                        let g = (0.328+snow*0.22)*tint
                        let b = (0.182+snow*0.32)*tint
                        let rotation = rand()
                        // Reuse the original cover draw only after the final
                        // rotation draw. Thinning one plot must not move the
                        // next tree, even outside this 512 m cell.
                        if let land = ecology, !alpine, rim>0 {
                            let thinning = fieldOpening(cultivation:map.cultivation(p),elevation:h,
                                                        grade:slope/8,bank:max(bank,land.river),density:density)
                            if sample>cover*(1-thinning) { continue }
                        }
                        let data: [Float] = [Float(u),Float(h-foot),Float(v),Float(rotation*6.28),
                          Float(w),Float(size+foot),Float(w),9,r,g,b,0,0,0,0,0]
                        // Feather the regional sampling bounds inside the
                        // last few tiles. Use a stable per-tree draw so this
                        // decision does not reshuffle neighbouring forests.
                        let edge = highland ? min(u+13700,11200-u,v+22000,-9400-v) :
                                              min(-3200-u,v-4300,12700-v)
                        let feather = streaming ? 1:fade(0,1710+750*n,edge)
                        if rotation<feather { instances.append(contentsOf:data) }
                    }
                }
                if instances.isEmpty { continue }
                count += instances.count/16
                d.draws.append(.init(x:Float(x+256),z:Float(z+256),mesh:"conifer",level:0,
                                     offset:bytes.store(instances),count:instances.count/16,global:false))
            }
        }
        return count
    }
}
