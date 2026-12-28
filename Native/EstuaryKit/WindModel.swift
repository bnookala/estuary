import Foundation
import simd

extension SiteModel {
    /// A horizontal-axis turbine. Place the rotor upwind of the tower and
    /// leave an entire swept disc within the allocated land.
    static func turbine(width:Double,depth:Double,seed:UInt32) -> Self {
        var site = Self(width:width,depth:depth,seed:seed)
        let span = min(width,depth)-4
        let hub = span*(0.84+Double(seed%9)*0.012)
        let white = 0xe6ebe7
        site.part("drum",0,0,0,11,0.44,11,0xaea99e)
        site.part("windTower",0,0,0.44,5.2,hub-0.44,5.2,white)
        site.box(0,1.85,hub-1.95,4.4,4.1,11.6,white)
        site.box(0,5.6,hub+2.15,3.1,0.76,3.1,0x839897,0,1)
        site.box(0,-5,hub-1.57,3.16,3.14,3.6,0xf3f3e9)
        site.part("windRotor",0,-5.9,hub-span/2,span,span,1.48,white,63)
        site.box(0,-2.58,0.44,1.31,2.57,0.21,0x526876,0,1)
        site.box(6,3,0,3.6,2.8,5.2,0x748880,0,1)
        return site
    }

    static func installWindMeshes(to bytes:inout Data,directory d:inout Directory) {
        typealias V = SIMD3<Float>
        var data = [Float]()
        func triangle(_ a:V,_ b:V,_ c:V,_ slot:Float = 0) {
            let n = simd_normalize(simd_cross(b-a,c-a))
            for p in [a,b,c] { data += [p.x,p.y,p.z,n.x,n.y,n.z,slot] }
        }
        let sides = 12
        func tower(_ i:Int,_ y:Float) -> V {
            let t = Float(i%sides)*2 * .pi/Float(sides), r = 0.5-0.21*y
            return V(cos(t)*r,y,sin(t)*r)
        }
        for i in 0..<sides {
            let a = tower(i,0), b = tower(i+1,0), c = tower(i+1,1), e = tower(i,1)
            triangle(a,e,b)
            triangle(b,e,c)
        }
        d.meshes["windTower"] = .init(offset:bytes.store(data),count:data.count/7)
        data.removeAll(keepingCapacity:true)

        // Four points per airfoil section, with a swept trailing edge
        // and a separate high-visibility tip. The pivot is (0, 0.5, 0).
        for blade in 0..<3 {
            let angle = Float(blade)*2 * .pi/3
            func section(_ radius:Float,_ x:Float,_ width:Float,_ thickness:Float) -> [V] {
                func point(_ u:Float,_ z:Float) -> V {
                    V(u*cos(angle)-radius*sin(angle),0.5+u*sin(angle)+radius*cos(angle),z)
                }
                return [point(x-width,0),point(x,-thickness),point(x+width,0),point(x,thickness)]
            }
            let rings = [section(0.008,0,0.008,0.5),section(0.105,0.007,0.022,0.45),
                         section(0.451,-0.004,0.009,0.17),section(0.499,-0.009,0.004,0.08)]
            for k in 1..<rings.count {
                let a = rings[k-1], b = rings[k], slot:Float = k==3 ? 8:0
                for i in 0..<4 {
                    let j = (i+1)%4
                    triangle(a[i],b[i],a[j],slot)
                    triangle(a[j],b[i],b[j],slot)
                }
            }
            let tip = rings.last!
            triangle(tip[0],tip[3],tip[2],8)
            triangle(tip[0],tip[2],tip[1],8)
        }
        d.meshes["windRotor"] = .init(offset:bytes.store(data),count:data.count/7)
    }
}
