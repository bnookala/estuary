import Foundation
import simd

/// A single cap for distant buildings, or a deck carrying a separate
/// assembly. All dimensions include the eaves and any equipment.
enum RoofForm: String, CaseIterable {
    case gable, hip, mansard, barrel, sawtooth
    case solar, garden, monitor

    /// Vary the rise independently of wall height. The short span sets
    /// the pitch, and the caller supplies the remaining vertical budget.
    func rise(span:Double,limit:Double,seed:UInt32) -> Double {
        let pitch: Double
        switch self {
        case .mansard: pitch = 0.32
        case .hip: pitch = 0.22
        case .gable: pitch = 0.27
        case .barrel: pitch = 0.14
        case .sawtooth: pitch = 0.10
        case .solar,.garden: return min(limit,1.1)
        case .monitor: pitch = 0.19
        }
        let factor = 0.86+Double((seed>>12)%15)*0.02
        return min(limit,span*pitch*factor)
    }
}

extension SiteModel {
    /// Fit the ridge along the long side, then turn the entire assembly
    /// back into the caller's frame. A rotated wing carries its own finish.
    static func roof(width:Double,depth:Double,seed:UInt32,form:RoofForm,color:Int,limit:Double) -> Self {
        let w = max(width,depth), d = min(width,depth)
        let h = form.rise(span:d,limit:limit,seed:seed)
        var cap = Self(width:w,depth:d,seed:seed)
        switch form {
        case .gable,.hip,.mansard,.barrel,.sawtooth:
            cap.part(form.rawValue,0,0,0,w,h,d,color,3)
        case .monitor:
            // A glazed lantern between two sloping standing-seam leaves.
            let throat = d*0.24
            cap.part("gable",0,0,0,w,h*0.54,d,color,3)
            cap.box(0,0,0,w,h*0.79,throat,0x6795a0)
            cap.part("gable",0,0,h*0.79,w,h*0.21,throat*1.15,color,3)
        case .solar,.garden:
            cap.box(0,0,0,w,h*0.29,d,color)
            let rows = min(5,max(1,Int(d/3.6)))
            let step = d/Double(rows)
            for i in 0..<rows {
                let z = step*(Double(i)+0.5)-d/2
                // Leave a clear perimeter and centre walk to service both
                // banks. Racks and planting beds occupy the same strips.
                for side in [-1.0,1] {
                    let x = side*w*0.244, length = w*0.417
                    if form == .garden {
                        cap.box(x,z,h*0.29,length,h*0.26,step*0.75,0xc6b996)
                        let plant = (seed &+ UInt32(i))%2==0 ? 0x7a994e:0x598064
                        cap.box(x,z,h*0.55,length*0.97,h*0.24,step*0.67,plant,4)
                    } else {
                        cap.box(x,z,h*0.29,length*0.85,h*0.30,step*0.26,0x566165,0,1)
                        cap.box(x,z,h*0.64,length,h*0.10,step*0.65,0x254769,66,rise:h*0.51)
                    }
                }
            }
        }
        if width>=depth { return cap }
        var turned = Self(width:width,depth:depth,seed:seed)
        turned.append(cap,at:0,0,yaw:.pi/2)
        return turned
    }

    /// Like the existing gable and hip, these are unit meshes, ready for
    /// instancing. Each face uses the calling wing's material and tint.
    static func installRoofMeshes(to bytes:inout Data,directory d:inout Directory) {
        typealias V = SIMD3<Float>
        var data = [Float]()
        func triangle(_ a:V,_ b:V,_ c:V) {
            let n = simd_normalize(simd_cross(b-a,c-a))
            for p in [a,b,c] { data += [p.x,p.y,p.z,n.x,n.y,n.z,0] }
        }
        func quad(_ a:V,_ b:V,_ c:V,_ e:V) {
            triangle(a,b,c)
            triangle(a,c,e)
        }
        func ring(_ x:Float,_ y:Float,_ z:Float) -> [V] {
            [V(-x,y,-z),V(x,y,-z),V(x,y,z),V(-x,y,z)]
        }
        let bottom = ring(0.5,0,0.5), knee = ring(0.41,0.77,0.36)
        let top = ring(0.31,1,0.19)
        for i in 0..<4 {
            let j = (i+1)%4
            quad(bottom[i],knee[i],knee[j],bottom[j])
            quad(knee[i],top[i],top[j],knee[j])
        }
        quad(top[0],top[3],top[2],top[1])
        d.meshes["mansard"] = .init(offset:bytes.store(data),count:data.count/7)
        data.removeAll(keepingCapacity:true)

        // Close both ends of the vault. A shared set of profile points
        // keeps the sun pass and the visible silhouette identical.
        func arc(_ x:Float,_ i:Int) -> V {
            let t = Float(i)/4-1
            return V(x,1-t*t,t*0.5)
        }
        for i in 0..<8 {
            let a = arc(-0.5,i), b = arc(0.5,i), c = arc(0.5,i+1), e = arc(-0.5,i+1)
            quad(a,e,c,b)
            triangle(V(-0.5,0,0),e,a)
            triangle(V(0.5,0,0),b,c)
        }
        d.meshes["barrel"] = .init(offset:bytes.store(data),count:data.count/7)
    }
}

extension RoofForm {
    /// A city block needs only one additional instance per pitched roof.
    /// Keep tall slabs flat for their lift cores and let joined grants
    /// preserve the narrower roof rhythm of the lots they replaced.
    static func urban(seed:UInt32,industrial:Bool,apartment:Bool,original:Bool,
                      height:Double) -> RoofForm? {
        if industrial {
            switch seed%6 {
            case 0,1: return .sawtooth
            case 2: return .barrel
            case 3: return .gable
            default: return nil
            }
        }
        if !apartment { return seed%4==0 ? nil:.hip }
        if height>29 || seed%10 >= (original ? 6:3) { return nil }
        if height>15 { return .mansard }
        return seed & 16 == 0 ? .hip:.gable
    }
}
