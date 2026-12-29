import Foundation
import simd

extension Airfield {
    /// Retain the exact gate wall on both sides. The concourse above that
    /// wall can change section, roof and ceiling height independently.
    func corePierRoof(_ pier:TerminalCore.Pier, at p:Point, yaw:Double) {
        let bay = plan.family == .radialCore
        let lake = plan.family == .midfieldCore
        let through = lake && !pier.nose
        let length = pier.length, width = pier.width, h = pier.height
        let u = (pier.b-pier.a)/length, n = Point(-u.y,u.x)
        let tint = bay ? 0x426e7b:lake ? 0x35617a:0x465861
        box(p,0.22,length,h,width,tint,yaw,40)
        for elevation in [0.24,h*0.45,h-1] {
            box(p,elevation,length+1.4,1.25,width+2,metal,yaw)
        }
        box(p,h,length+3,1.12,width+3,bay ? 0xe7e4da : 0xbcc2c3,yaw)
        if through {
            // The B and C halls have a continuous glazed barrel and
            // repeated transverse arches rather than separate roof pods.
            let w = width*0.58
            part("barrel",p,h+1.1,w,9,length,0x457184,yaw + .pi/2)
            let count = Int(length/16)
            for i in 0...count {
                let q = pier.a+u*(length*Double(i)/Double(count))
                part("barrel",q,h+1.1,w+1,9.8,i%4 == 0 ? 3.6:1.6,white,yaw + .pi/2)
            }
            box(p,h+10.1,length,0.86,4.5,metal,yaw)
            for side in [-1.0,1] {
                box(p+n*(side*w/2),h+1.1,length,1.4,3.0,white,yaw)
            }
        } else if bay {
            // Low service roofs flank a raised spine. The glazing widens
            // at the lounges as the concourse approaches its final gate.
            let bays = max(2,Int(length/73))
            let pitch = length/Double(bays)
            for i in 0..<bays {
                let q = pier.a+u*((Double(i)+0.5)*pitch)
                let w = width*(i == bays-1 ? 0.61:0.39)
                box(q,h+1.12,pitch,3.3,w,tint,yaw)
                box(q,h+4.42,pitch-0.6,1.2,w+5,white,yaw)
                for side in [-1.0,1] {
                    box(q+n*(w*0.33*side),h+5.62,pitch-5,0.45,3.2,0x6693a0,yaw)
                }
            }
        } else {
            // The three long fingers step out to a broader gate lounge.
            let bays = max(3,Int(length/56))
            let pitch = length/Double(bays)
            for i in 0..<bays {
                let q = pier.a+u*((Double(i)+0.5)*pitch)
                let high = i == bays-1 || (i == 2 && bays>6)
                let w = width*(high ? 0.83:0.55)
                let height = high ? 5.7:2.9
                box(q,h+1.12,pitch,height,w,tint,yaw,40)
                box(q,h+height+1.12,pitch+0.5,1.4,w+4,lake ? white:0xddd7c9,yaw)
                let skylight = lake ? 0x5a7989:0x818984
                box(q,h+height+2.52,pitch-5,0.9,w*0.35,skylight,yaw)
            }
        }
    }

    func coreJunctions(_ c:TerminalCore) {
        if c.international {
            let p = Point(0,-395)
            // A glazed rotunda at the fork doubles as a junction. The
            // aircraft dock on the two branches clear of its round wall.
            for (width,y,h,tint) in [(81.0,0.22,25.0,glass),(87,24.5,2.1,white),
                                     (72,26.6,2.8,metal),(52,29.4,1.9,0x507f94),(24,31.3,1.2,white)] {
                part("drum",p,y,width,h,width,tint)
            }
            for i in 0..<18 {
                let a = Double(i) * .pi/9
                let v = Point(cos(a),sin(a))
                box(p+v*32,26.65,18,3.5,1.1,white,a)
            }
        } else if c.faceted {
            // Flared shoulders join the narrower fingers to the check-in
            // buildings. Both tapered edges follow the pier bearing.
            for pier in c.piers where pier.nose {
                let u = (pier.b-pier.a)/pier.length
                let t = atan2(u.y,u.x)
                let length = 90.0
                let width = pier.width+54
                let p = pier.a+u*61
                part("concourseFlare",p,0.19,length,22.5,width,0x35617a,t)
                box(p,22.69,85,0.95,12,0x588697,t)
            }
        }
    }

    func internationalVault(_ p:Point) {
        // Long white roof stripes follow the sweep of the hall. Wide
        // overhangs keep the arrival doors shaded and leave the road free.
        for i in -4...4 {
            let depth = i == 0 ? 20.0:13
            let z = i == 0 ? 0:Double(i)*13+(i>0 ? 3.5:-3.5)
            let q = p+Point(0,z)
            let width = 545-Double(abs(i))*6
            let high = 11+Double(4-abs(i))*2
            part("barrel",q,26,depth,high,width,i == 0 ? 0x547f8f:white,.pi/2)
            if i != 0 {
                part("barrel",q,26,1.6,high+0.8,width+2,0xa8b4b9,.pi/2)
            }
        }
    }
}

extension AirportPlan {
    static func installConcourseFlare(to bytes:inout Data,directory d:inout Directory) {
        guard d.meshes["concourseFlare"] == nil else { return }
        typealias V = SIMD3<Float>
        var data = [Float]()
        func face(_ a:V,_ b:V,_ c:V,_ e:V,_ slot:Float) {
            let n = simd_normalize(simd_cross(b-a,e-a))
            for p in [a,b,c,a,c,e] { data += [p.x,p.y,p.z,n.x,n.y,n.z,slot] }
        }
        let a = V(-0.5,1,-0.5), b = V(-0.5,1,0.5)
        let c = V(0.5,1,0.25), e = V(0.5,1,-0.25)
        face(a,b,c,e,2)
        for (first,last) in [(a,b),(b,c),(c,e),(e,a)] {
            let r = V(0,0.08,0), h = V(0,1,0)
            face(last-r,first-r,first-h,last-h,0)
            face(last,first,first-r,last-r,2)
        }
        d.meshes["concourseFlare"] = .init(offset:bytes.store(data),count:data.count/7)
    }
}
