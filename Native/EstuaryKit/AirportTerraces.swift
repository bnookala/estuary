import Foundation
import simd

/// The same double-curved roof spans both check-in halls. A shallow
/// longitudinal wave changes phase between the two eaves. The perimeter,
/// timber soffit and oval lanterns all follow that surface.
extension AirportPlan {
    static func installTerraceMeshes(to bytes:inout Data,directory d:inout Directory) {
        guard d.meshes["timberCanopy"] == nil else { return }
        typealias V = SIMD3<Float>
        var mesh = [Float]()
        func triangle(_ a:V,_ b:V,_ c:V,_ tint:Float) {
            let n = simd_normalize(simd_cross(b-a,c-a))
            for p in [a,b,c] { mesh += [p.x,p.y,p.z,n.x,n.y,n.z,tint] }
        }
        func panel(_ a:V,_ b:V,_ c:V,_ e:V,_ tint:Float) {
            triangle(a,b,c,tint)
            triangle(a,c,e,tint)
        }
        func roof(_ u:Double,_ v:Double,_ lift:Double = 0) -> V {
            let wave = 8*Double.pi*u
            let edge = 0.46 + 0.04*cos(wave)
            let crest = cos(wave + 0.72*sin(v*Double.pi))
            let h = 0.455 + 0.25*crest + 0.13*cos(2*Double.pi*v)
            return V(Float(u),Float(h+lift),Float(2*edge*v))
        }
        let m = 96, n = 12
        let drop = V(0,0.095,0)
        for i in 0..<m {
            let u = Double(i)/Double(m)-0.5
            let next = Double(i+1)/Double(m)-0.5
            for j in 0..<n {
                let v = Double(j)/Double(n)-0.5
                let back = Double(j+1)/Double(n)-0.5
                let a = roof(u,v), b = roof(u,back)
                let c = roof(next,back), e = roof(next,v)
                // Reflective membrane, warm perimeter fascia and exposed
                // timber under the overhangs. The glass clerestory closes
                // the gap between the flat curtain wall and curved shell.
                panel(a,b,c,e,j == 0 || j == n-1 ? 0:2)
                panel(e-drop,c-drop,b-drop,a-drop,i%4 == 0 ? 5:0)
                if i == 0 { panel(b,a,a-drop,b-drop,0) }
                if i == m-1 { panel(e,c,c-drop,e-drop,0) }
                if j == 0 { panel(a,e,e-drop,a-drop,0) }
                if j == n-1 { panel(c,b,b-drop,c-drop,0) }
                if j == 1 || j == n-2 {
                    let depth:Float = j == 1 ? -0.345 : 0.345
                    let p = V(a.x,0,depth), q = V(e.x,0,depth)
                    let r = V(p.x,min(a.y,b.y)-0.04,depth)
                    let s = V(q.x,min(e.y,c.y)-0.04,depth)
                    if j == 1 { panel(p,r,s,q,3) } else { panel(q,s,r,p,3) }
                }
            }
        }
        // Raised glass lenses and timber kerbs over the concourse.
        for i in -4...4 {
            let u = Double(i)*0.106
            for j in -1...1 {
                let v = Double(j)*0.247
                let radius = j == 0 ? 0.042 : 0.029
                func rim(_ k:Int,_ scale:Double,_ lift:Double) -> V {
                    let angle = Double(k%24)*Double.pi/12
                    return roof(u+cos(angle)*radius*scale,v+sin(angle)*0.086*scale,lift)
                }
                for k in 0..<24 {
                    let a = rim(k,1,0.049), b = rim(k+1,1,0.049)
                    let c = rim(k+1,0.90,0.071), e = rim(k,0.90,0.071)
                    panel(a,b,rim(k+1,1,-0.02),rim(k,1,-0.02),0)
                    panel(b,a,e,c,0)
                    triangle(roof(u,v,0.16),c,e,j == 0 ? 13:3)
                }
            }
        }
        d.meshes["timberCanopy"] = .init(offset:bytes.store(mesh),count:mesh.count/7)
    }
}

extension Airfield {
    /// Two parallel gate buildings are tied by two offset transverse
    /// passenger halls. Drivers pass under the nearer hall into the court.
    func terraceTerminals() -> [Point] {
        for side in [-1.0,1] {
            terraceConcourse(side)
            terraceGardens(side)
        }
        terraceHall(center:Point(-53,-218),width:525,number:1)
        terraceHall(center:Point(59,237),width:620,number:2)
        terraceTransit()
        let ring = circuit(-314,314,-125,141,67)
        for (a,b) in zip(ring,ring.dropFirst()) {
            let v = simd_normalize(b-a)
            line(a-v,b+v,31,0xcac5b4,0.22)
            line(a-v,b+v,25,asphalt,0.26)
            line(a,b,0.54,white,0.32,1)
        }
        for s in [-1.0,1] {
            let entry = [Point(s*12,770),Point(s*12,634),Point(s*31,480)] +
                arc(Point(s*31,204),Point(s*31,141),Point(s*102,141))
            for (a,b) in zip(entry,entry.dropFirst()) {
                let v = simd_normalize(b-a)
                line(a-v,b+v,18,asphalt,0.25)
                line(a,b,0.45,white,0.31,1)
            }
            for i in -1...1 {
                let x = s*(83+Double(i+1)*72)
                for row in [-1.0,1] {
                    let seed = plan.seed &+ UInt32(4*(i+1) + (row > 0 ? 9:0))
                    let garage = SiteModel.garage(width:64,depth:52,seed:seed)
                    model.append(garage,at:x,8+row*35,y:0.18,yaw:row < 0 ? .pi:0)
                    for j in 0..<4 {
                        part("elm",Point(x-27+Double(j)*18,8+row*83),0,12,15,12,0x627f41,0,9)
                    }
                }
            }
            line(Point(s*43,8),Point(s*314,8),14,asphalt,0.24)
            for z in [-125.0,141] {
                for i in 0..<4 {
                    let x = s*(102+Double(i)*45)
                    let island = Point(x,z+(z>0 ? 1:-1)*23)
                    box(island,6.4,43,1,17,0x98693d)
                    box(island,7.4,43,0.52,18,roof)
                    box(island+Point(19,0),0,1,6.4,1,metal)
                    if i%2 == 0 { part("coach",island,0.22,2.7,3.1,12,0x357282,.pi/2) }
                }
            }
        }
        return circuit(-310,310,-121,137,63)
    }

    private func terraceHall(center:Point,width:Double,number:Int) {
        let h = number == 1 ? 19.0 : 23.0
        let depth = number == 1 ? 144.0 : 158
        let tint = number == 1 ? 0xb77f49 : 0xc48d52
        // A broad clear span over the road. The second-storey slab is
        // level with the public footbridge at the arrivals end.
        let left = center.x-width/2+13, right = center.x+width/2-13
        let gap = number == 1 ? 0.0 : 51
        for side in [-1.0,1] {
            let edge = side < 0 ? left:right
            let wing = Point((edge+side*gap)/2,center.y)
            box(wing,0.2,abs(edge)-gap,9.8,depth*0.71,glass,0,40)
            let link = Point((edge+side*490)/2,center.y)
            hall(link,abs(side*490-edge)+17,47,13)
        }
        box(center,9.8,width-22,2.2,depth*0.74,metal)
        box(center,12,width-26,h-12,depth*0.71,glass,0,40)
        box(center,h-0.85,width-20,0.85,depth*0.74,tint)
        part("timberCanopy",center,h,width,number == 1 ? 19 : 24,depth,tint)
        for side in [-1.0,1] {
            let at = center.y+side*depth*0.383
            for j in -9...9 {
                let x = center.x+Double(j)*(width-40)/18
                if number == 2 && abs(x)<51 { continue }
                box(Point(x,at),0,1.5,h+0.5,1.6,0x996536)
            }
            let badge = Point(side*407,center.y)
            box(badge,18.5,39,1,39,number == 1 ? 0x246d7b:0x386393)
            mark(String(number),at:badge,angle:0,level:19.72)
        }
    }

    private func terraceConcourse(_ side:Double) {
        let x = side*490
        pad(Point(side*701,8),497,1216,slab,0.17)
        for i in 0..<12 {
            let u = side*(475+Double(i)*41)
            line(Point(u,-600),Point(u,615),0.4,0x737778,0.22,1)
        }
        for j in -14...14 {
            let z = Double(j)*42
            line(Point(side*455,z),Point(side*944,z),0.4,0x737778,0.22,1)
        }
        let lane = side*684
        line(Point(lane,-574),Point(lane,601),1.6,yellow,0.36)
        for z in [-390.0,-128,155] {
            pavement([Point(lane,z),Point(side*970,z)])
        }
        pavement([Point(lane,-650),Point(lane,-564)])
        hall(Point(x,23),990,66,15,.pi/2)
        for j in 0..<15 {
            let z = -425 + Double(j)*65
            gate(Point(x+side*33,z),Point(side,0),j%3 == 0 ? 1.45:1.13,161)
            if j%3 == 1 {
                let p = Point(x,z)
                box(p,20,68,1,123,0xa77649)
                part("barrel",p,21,124,10,66,roof,.pi/2)
                box(p,30.1,13,1.45,108,glass)
            }
        }
        for end in [-1.0,1] {
            let wall = 23+end*495
            let z = end < 0 ? -574.0:601
            gate(Point(x,wall),Point(0,end),1.08,abs(z-wall))
            line(Point(x,z),Point(lane,z),1.52,yellow,0.36)
        }
        // Baggage carts and covered service bays are grouped on the
        // outside of the taxi lane, clear of all through connections.
        for z in [-272.0,16,319] {
            let hub = Point(side*813,z)
            pad(hub,141,103,0x818789,0.22)
            box(hub,0.25,102,5,27,metal,0,13)
            box(hub,5.25,112,0.64,32,white)
            for j in -3...3 {
                part("van",hub+Point(Double(j)*14,28),0.26,2.7,3.1,6.4,white,0,0,1)
            }
        }
    }

    private func terraceTransit() {
        // Twin-track elevated shuttle along the western side of the court.
        for s in [-1.0,1] {
            let x = -403 + s*5
            box(Point(x,8),11,7.3,1,446,metal)
            for r in [-1.0,1] { box(Point(x+r*1.5,8),12,0.35,0.28,446,0x3e4d52) }
        }
        for i in -4...4 {
            box(Point(-403,8+Double(i)*34),0,5,11,4,metal)
        }
        for j in -1...1 {
            part("railcar",Point(-398,20+Double(j)*20.4),12.3,3.12,3.56,19.8,0x297683)
        }
        // A level gallery crosses the approach at the rail mezzanine.
        box(Point(0,503),11.25,10,0.75,434,metal)
        box(Point(0,503),12,9,3.7,434,glass,0,2)
        box(Point(0,503),15.7,10.2,0.58,434,white)
        for i in 0..<9 {
            box(Point(0,316+Double(i)*46),0,4,11.25,4,metal)
        }
        for i in 0..<34 {
            box(Point(0,294+Double(i)*12.45),16.28,4.6,0.21,9.2,glass,0,0,1)
        }
    }

    private func terraceGardens(_ side:Double) {
        // Retain the central water courts between the glass connectors
        // and let broad terraces step down toward the station approach.
        for end in [-1.0,1] {
            let z = end < 0 ? -374.0 : 440
            let p = Point(side*224,z)
            pad(p,293,129,0xbdb497,0.14,0,52)
            box(p,0.17,257,0.48,93,0xc6c6ac)
            pad(p,244,82,0x438590,0.72,0,62)
            for i in -8...8 {
                let x = p.x+Double(i)*16
                for s in [-1.0,1] {
                    let q = Point(x,z+s*56)
                    part("crown",q,0.16,11,12+Double(bits(6)),11,0x497440,0,9)
                    if i%3 == 0 { part("bench",q+Point(0,s*5),0.24,2.1,1,0.8,0x97633d,0,0,1) }
                }
            }
        }
        for j in 0..<15 {
            let z = -125 + Double(j)*19
            part("elm",Point(side*362,z),0,15,17,15,0x557b43,0,9)
        }
    }
}
