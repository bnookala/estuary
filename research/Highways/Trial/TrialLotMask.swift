import Foundation
import simd

/// Temporary bitset over the constructed scene. Compared with PlantingMask
/// the 4 m cells omit tree growth allowances and split long, thin structures
/// along their own axis. A diagonal rail line must not claim a whole block.
struct TrialLotMask {
    private static let side = Int(CruiseColumn.width/4)
    private var bits = [UInt64](repeating:0,count:side*side/64)

    private func index(_ x: Double) -> Int {
        Int(floor(x / 4)) + Self.side/2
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
                        let u = Point(cos(angle),sin(angle))
                        let v = Point(-u.y,u.x)
                        let w = abs(size.x), h = abs(size.y)
                        let pitch = min(w,h)<13 && max(w,h)>20 ? 6.0:16.0
                        let count = max(1,Int(ceil(max(w,h)/pitch)))
                        let along = w>=h ? u*w:v*h
                        let across = w>=h ? v*h:u*w
                        let r = (simd_abs(along)/Double(count)+simd_abs(across))*0.5+1.1
                        for k in 0..<count {
                            let q = p+along*((Double(k)+0.5)/Double(count)-0.5)
                            reserve(q-r,q+r)
                        }
                    }
                }
            }
        }
    }
}
