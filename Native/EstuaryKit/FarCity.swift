import Foundation
import simd

/// The sparse outskirts and dense centre both use the final accepted geometry.
/// Only ordinary metropolitan instances are baked. A cell has a four-bit
/// coverage and a four-bit material, so a full square costs at most 9 MiB.
struct FarCity {
    static let side = 3072
    static let cellsPerMetre: Float = Float(side) / Float(CruiseColumn.width)
    let offset: Int
    let x, z, width, height: Int
    let firstDraw, endDraw: Int

    var bounds: SIMD4<Float> {
        SIMD4(Float(x),Float(z),Float(width),Float(height))
    }

    // World.metal cityInk neutral ramp (4–9) and farRoofs (10–15).
    // The low two bits describe the deck surface, not the paint.
    private static let roofColours:[SIMD3<Float>] = [
        .init(0.369,0.359,0.344), .init(0.421,0.411,0.396), .init(0.473,0.463,0.448),
        .init(0.525,0.515,0.500), .init(0.577,0.567,0.552), .init(0.629,0.619,0.604),
        .init(0.43,0.26,0.21), .init(0.58,0.36,0.26), .init(0.29,0.425,0.36),
        .init(0.295,0.36,0.42), .init(0.38,0.346,0.31), .init(0.528,0.505,0.46)
    ]

    private static func roofInk(_ packed:UInt32) -> UInt8 {
        let rgb = SIMD3(Float(packed>>16),Float((packed>>8)&255),Float(packed&252))/255
        var best = Float.infinity, ink:UInt8 = 4
        for i in roofColours.indices {
            let distance = simd_distance_squared(rgb,roofColours[i])
            if distance<best { best = distance; ink = UInt8(4+i) }
        }
        return ink
    }

    static func bake(from first: Int, bytes: inout Data, directory d: inout Directory) {
        d.farCity = nil
        let draws = d.draws[first...]
        // A small settlement is cheaper to keep in geometry all the way out.
        var n = 0
        var lo = SIMD2<Float>(repeating:.infinity), hi = -lo
        for g in draws where g.skyline == false && !g.global {
            let p = SIMD2(g.x,g.z)
            lo = simd_min(lo,p)
            hi = simd_max(hi,p)
            n += g.count
        }
        guard n>=8192 else { return }
        // Batch centres are separated by 1,024 m. Include the half-width of
        // the batch, plus the overhang of buildings and street segments.
        let start = simd_max((lo-680)*cellsPerMetre+Float(side/2),SIMD2<Float>.zero)
        let end = simd_min((hi+680)*cellsPerMetre+Float(side/2),SIMD2<Float>(repeating:Float(side)))
        let x = Int(start.x), z = Int(start.y)
        let w = Int(ceil(end.x))-x, h = Int(ceil(end.y))-z
        guard w>0 && h>0 else { return }
        let origin = SIMD2(Float(side/2-x)-0.5,Float(side/2-z)-0.5)
        var pixels = [UInt8](repeating:0,count:w*h)
        pixels.withUnsafeMutableBufferPointer { image in
            bytes.withUnsafeMutableBytes { raw in
                for g in draws where g.skyline == false && !g.global {
                    let data = raw.baseAddress!.advanced(by:g.offset).assumingMemoryBound(to:Float.self)
                    let road = g.mesh=="surface", tree = g.mesh=="crown" || g.mesh=="conifer"
                    for i in stride(from:0,to:g.count*16,by:16) {
                        let part = data.advanced(by:i)
                        // A reserved positive tint.w value marks instances for
                        // the geometry transition in both Metal vertex passes.
                        part[11] = 8
                        let ink: UInt8
                        if road {
                            ink = part[7]==43 ? 0:1
                        } else if tree {
                            ink = part[9]<0.42 ? 2:3
                        } else {
                            // The upper six inks win ties against the
                            // supporting wall. Retain a roof's hue at range.
                            if part[7]==41 || part[7]==3 {
                                let r = part[8], g = part[9], b = part[10]
                                if r>g+0.12 { ink = r>0.63 ? 11:10 }
                                else if g>r+0.06 && g>b { ink = 12 }
                                else if b>r+0.06 { ink = 13 }
                                else { ink = g>0.50 ? 15:14 }
                            } else if part[7]==19 && part[13]<0 && part[12] <= -1048576 && part[13] >= -16777215 {
                                ink = roofInk(UInt32(-part[13]))
                            } else {
                                let hash = (part[4]*3).rounded(.down)*0.35 + (part[6]*3).rounded(.down)*0.27
                                ink = 4 + UInt8(min(5,max(0,Int((hash-floor(hash))*6))))
                            }
                        }
                        let center = SIMD2(part[0],part[2])*cellsPerMetre+origin
                        let size = SIMD2(part[4],part[6])*(cellsPerMetre*0.5)
                        paint(image,w,h,center,size,part[3],ink)
                    }
                }
            }
        }
        d.farCity = FarCity(offset:bytes.store(pixels),x:x,z:z,width:w,height:h,
                            firstDraw:first,endDraw:d.draws.count)
    }

    /// Analytic box filter in the object's frame. The projection onto
    /// each axis includes a texel's half-width, so a narrow lane cannot
    /// disappear simply because no texel centre fell inside it.
    static func paint(_ image: UnsafeMutableBufferPointer<UInt8>,_ width: Int,_ height: Int,
                      _ center: SIMD2<Float>,_ half: SIMD2<Float>,_ angle: Float,_ ink: UInt8) {
        let c = cos(angle), s = sin(angle)
        let dx = abs(c)*half.x+abs(s)*half.y+0.5
        let dz = abs(s)*half.x+abs(c)*half.y+0.5
        let left = max(0,Int(ceil(center.x-dx))), right = min(width-1,Int(floor(center.x+dx)))
        let top = max(0,Int(ceil(center.y-dz))), bottom = min(height-1,Int(floor(center.y+dz)))
        guard left<=right && top<=bottom else { return }
        let limit = simd_min(half*2,SIMD2<Float>(repeating:1))
        for z in top...bottom {
            let y = Float(z)-center.y
            for x in left...right {
                let dx = Float(x)-center.x
                let u = half.x+0.5-abs(dx*c+y*s), v = half.y+0.5-abs(y*c-dx*s)
                if u<=0 || v<=0 { continue }
                let coverage = UInt8((15*min(u,limit.x)*min(v,limit.y)+0.5).rounded(.down))
                let i = z*width+x
                // Union by maximum prevents two meeting street pieces
                // from double-darkening an intersection. Match ties by ink.
                image[i] = max(image[i],coverage<<4 | (coverage>0 ? ink:0))
            }
        }
    }
}
