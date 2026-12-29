import Foundation
import simd

/// The southern check-in hall has a double-curved timber roof. A shallow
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
                let radius = j == 0 ? 0.029 : 0.021
                func rim(_ k:Int,_ scale:Double,_ lift:Double) -> V {
                    let angle = Double(k%24)*Double.pi/12
                    return roof(u+cos(angle)*radius*scale,v+sin(angle)*0.077*scale,lift)
                }
                for k in 0..<24 {
                    let a = rim(k,1,0.049), b = rim(k+1,1,0.049)
                    let c = rim(k+1,0.90,0.071), e = rim(k,0.90,0.071)
                    panel(a,b,rim(k+1,1,-0.02),rim(k,1,-0.02),0)
                    panel(b,a,e,c,0)
                    triangle(roof(u,v,0.12),c,e,13)
                }
            }
        }
        d.meshes["timberCanopy"] = .init(offset:bytes.store(mesh),count:mesh.count/7)
    }
}

extension Airfield {
    // An oblique gallery steps the outer gate face away from the larger
    // hall. Use the same four survey points for gates and the flight atlas.
    private static func terraceSpine(_ side:Double) -> [Point] {
        [Point(side*490,-472),Point(side*490,-73),Point(side*534,119),Point(side*534,510)]
    }

    static func traceTerraces(_ stroke:(Point,Point,Double)->Void) {
        for side in [-1.0,1] {
            let spine = terraceSpine(side)
            for (a,b) in zip(spine,spine.dropFirst()) { stroke(a,b,66) }
        }
        for (z,end,center,width) in [(-218.0,490.0,-53.0,525.0),(237,534,59,620)] {
            stroke(Point(-end,z),Point(end,z),47)
            stroke(Point(center-width/2,z),Point(center+width/2,z),140)
        }
    }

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
            // Two capsule-shaped kerbs share a central crossover. A driver
            // can continue on the outer oval or turn back at either hall.
            for row in [-1.0,1] {
                let start = Point(s*314,8+row*66.5)
                let end = Point(s*247.5,8)
                let turn = arc(start,Point(s*314,8),end)
                for (a,b) in zip(turn,turn.dropFirst()) {
                    let v = simd_normalize(b-a)
                    line(a-v*2,b+v*2,23,0xcac5b4,0.22)
                    line(a-v*2,b+v*2,18,asphalt,0.26)
                    line(a,b,0.46,white,0.32,1)
                }
                let centre = Point(s*274,8+row*66.5)
                part("drum",centre,0.19,36,0.4,36,0xbcbeb5)
                part("drum",centre,0.59,32,0.23,32,0x7e945e)
                part("elm",centre,0.82,14,16,14,0x546d37,0,9)
            }
            for i in -1...1 {
                let x = s*(80+Double(i+1)*70)
                for row in [-1.0,1] {
                    let seed = plan.seed &+ UInt32(4*(i+1) + (row > 0 ? 9:0))
                    let garage = SiteModel.garage(width:64,depth:50,seed:seed)
                    model.append(garage,at:x,8+row*43,y:0.18,yaw:row < 0 ? .pi:0)
                    line(Point(x,8+row*8),Point(x,8+row*22),9,asphalt,0.24)
                    for j in 0..<4 {
                        part("elm",Point(x-27+Double(j)*18,8+row*88),0,12,15,12,0x627f41,0,9)
                    }
                }
            }
            line(Point(0,8),Point(s*251,8),18,asphalt,0.26)
            line(Point(0,8),Point(s*247.5,8),0.46,white,0.32,1)
            line(Point(s*21,-125),Point(s*21,141),12,asphalt,0.24)
            for i in -5...5 where i != 0 {
                let p = Point(0,8+Double(i)*18)
                if s > 0 { part("crown",p,0.25,12,13,12,0x547440,0,9) }
                let r = p+Point(s*21,0)
                line(r-Point(0,4),r+Point(0,4),0.4,white,0.31,1)
            }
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
            let end = side*(number == 1 ? 490.0:534)
            let link = Point((edge+end)/2,center.y)
            hall(link,abs(end-edge)+17,47,13)
        }
        box(center,9.8,width-22,2.2,depth*0.74,metal)
        box(center,12,width-26,h-12,depth*0.71,glass,0,40)
        box(center,h-0.85,width-20,0.85,depth*0.74,tint)
        if number == 1 {
            // The older hall has a broad folded centre vault with fine
            // ridge lights and two low eaves facing the transfer court.
            let bay = width/15
            for j in -7...7 {
                let p = center+Point(Double(j)*bay,0)
                let rise = 9.5+Double(7-abs(j))*1.48
                part("barrel",p,h,bay-0.18,rise,depth,0xe1e6e4)
                part("barrel",p,h+0.49,bay*0.42,rise,depth-4,0x54747e)
                part("barrel",p,h+0.92,1.5,rise,depth-5,white)
                for side in [-1.0,1] {
                    let q = p+Point(0,side*59)
                    box(q,0.15,1.2,h,1.5,metal)
                    box(q,h+rise*0.31,bay,0.65,1.2,white)
                }
            }
            for side in [-1.0,1] {
                box(center+Point(0,side*69),h-0.5,width,1.8,6,white)
            }
        } else {
            part("timberCanopy",center,h,width,24,depth,tint)
        }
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
        let spine = Self.terraceSpine(side)
        pad(Point(side*701,8),497,1216,slab,0.17)
        for i in 0..<12 {
            let u = side*(475+Double(i)*41)
            line(Point(u,-600),Point(u,615),0.4,0x737778,0.22,1)
        }
        for j in -14...14 {
            let z = Double(j)*42
            line(Point(side*455,z),Point(side*944,z),0.4,0x737778,0.22,1)
        }
        let lane = side*696
        // Arrivals can pass outside the row and turn in beyond the gate.
        // Released aircraft always taxi north along the stand side.
        line(Point(lane,601),Point(lane,525),1.6,yellow,0.36)
        line(Point(lane,525),Point(lane,-574),1.6,yellow,0.36,oneWay:true)
        pavement([Point(side*970,207),Point(side*970,525)],oneWay:true)
        pavement([Point(side*970,525),Point(lane,525)])
        for z in [-390.0,-128,155] {
            pavement([Point(lane,z),Point(side*970,z)])
        }
        pavement([Point(lane,-650),Point(lane,-564)])
        // Continuous blue clerestory ribbons turn with the concourses.
        // The length of every gate lead is measured to the outer taxiway.
        for (i,segment) in zip(spine,spine.dropFirst()).enumerated() {
            let (a,b) = segment
            let length = simd_distance(a,b), u = (b-a)/length
            let yaw = atan2(u.y,u.x)
            let n = Point(u.y,-u.x)*side
            let center = (a+b)/2
            let overlap = i == 1 ? 12.0:0
            hall(center,length+overlap,66,15,yaw)
            box(center,19.3,length+overlap,1.3,43,roof,yaw)
            let count = i == 1 ? 7:14
            let step = length/Double(count)
            for j in 0..<count {
                let p = a+u*((Double(j)+0.5)*step)
                for offset in [-1.0,1] {
                    box(p+n*10.5*offset,20.6,step-1.6,0.48,18.8,0x40778c,yaw)
                }
                box(p,21.1,1.2,0.34,40,white,yaw,0,1)
            }
            let stations:[[Double]] = [[-425.0,-360,-295,-230,-165,-100],[-20,45,107],[160,225,290,355,420,485]]
            for (j,z) in stations[i].enumerated() {
                let wall = a+u*((z-a.y)/u.y)+n*33
                gate(wall,n,j%3 == 0 ? 1.45:1.13,(lane-wall.x)/n.x,heavy:i==0 && j==2)
            }
        }
        for i in [1,2] {
            let hub = spine[i]-Point(side*11,0)
            part("drum",hub,0.2,86,20,86,0x496678)
            for h in [5.8,12.4,18.5] {
                part("drum",hub,h,87,0.83,87,metal)
            }
            part("drum",hub,20.2,89,1.8,89,roof)
            part("drum",hub,22,60,1.7,60,0x427587)
            part("drum",hub,23.7,37,0.68,37,white)
            for j in 0..<12 {
                let a = Double(j)*Double.pi/6
                let u = Point(cos(a),sin(a))
                box(hub+u*24.0,23.7,12.5,0.41,1.6,white,a)
                box(hub+u*42.3,0.2,1.4,20,1.8,metal,a)
            }
        }
        for (end,p) in [(-1.0,spine[0]),(1.0,spine[3])] {
            let z = end < 0 ? -574.0:601
            gate(p,Point(0,end),1.06,abs(z-p.y))
            line(Point(p.x,z),Point(lane,z),1.52,yellow,0.36)
        }
        // Baggage carts and covered service bays are grouped on the
        // outside of the taxi lane, clear of all through connections.
        for z in [-211.0,16,319] {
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
        // A single retention garden overlooks the north hall. Keep its
        // rounded ends inside the wingtip lanes at both concourse ends.
        if side < 0 {
            let p = Point(0,-386)
            box(p,0.16,573,0.45,126,0xbeb89e)
            pad(p,572,109,0x427d8a,0.68,0,62)
            for end in [-1.0,1] {
                let tip = p+Point(end*286,0)
                part("drum",tip,0.16,126,0.42,126,0xbeb89e)
                part("drum",tip,0.58,109,0.08,109,0x427d8a)
                for i in -15...15 {
                    let q = p+Point(Double(i)*19,end*72)
                    part("crown",q,0.16,12,11+Double(bits(6)),12,0x497440,0,9)
                }
            }
            for j in -2...2 {
                let q = p+Point(Double(j)*100,0)
                box(q,0.48,7,0.75,143,0xd1c8b2)
            }
        }

        // Express coaches peel off before the underpass, turn around
        // planted islands, and rejoin the approach beside the station.
        func q(_ x:Double,_ z:Double) -> Point { Point(side*x,z) }
        var loop = arc(q(13,630),q(25,549),q(142,549))
        loop += arc(q(292,549),q(392,549),q(392,448))
        loop += arc(q(392,448),q(392,351),q(292,351)).dropFirst()
        loop += arc(q(142,351),q(31,351),q(31,295))
        for (a,b) in zip(loop,loop.dropFirst()) {
            let u = simd_normalize(b-a)
            line(a-u*1.5,b+u*1.5,20,0xc5bfae,0.22)
            line(a-u*1.5,b+u*1.5,15,asphalt,0.26)
            line(a,b,0.4,white,0.31,1)
        }
        pad(q(219,450),210,164,0xbab5a6,0.19,0,52)
        pad(q(219,450),184,56,0x708d53,0.25,0,4)
        for end in [-1.0,1] {
            let z = 450+end*62
            pad(q(219,z),210,39,0x727576,0.25)
            for i in 0..<9 {
                let x = 131+Double(i)*22
                let p = q(x,z)
                line(p+q(6,-18),p+q(15,18),0.53,white,0.3,1)
                if (i%3 == 1) != (end == side) {
                    part("coach",p,0.3,2.6,3.1,12.5,liveries[(i+2)%7],-side*0.25)
                }
                let bay = q(x,z-end*27)
                box(bay,0.25,1.2,6,1.2,metal)
                part("barrel",bay,6.25,22,2.8,21,roof)
                part("crown",q(x,450+end*17),0.25,11,10+Double(i%3),11,0x496c3c,0,9)
            }
            // Aisles extend right to the adjacent feeder, under its
            // pedestrian gallery. There is no drive through the garden.
            for x in [116.0,322] {
                line(q(x,z),q(x,z+end*36),14,0x727576,0.25)
            }
        }
        let walk = q(109,449)
        box(walk,11.25,221,0.75,9,metal)
        box(walk,12,221,3.8,8.5,glass,0,2)
        box(walk,15.8,222,0.68,9.7,roof)
        for i in 1...4 { box(q(Double(i)*51,449),0.25,2,11.1,3,metal) }
        box(q(221,449),0.25,13,16,11,glass,0,2)
        box(q(221,449),16.25,15,0.95,13,roof)
        for i in 0..<10 {
            box(q(11+Double(i)*21,449),16.48,16,0.2,4.2,glass)
        }
        // The fence continues the inside wall all the way to the
        // perimeter. A planted bank separates it from the bus loop.
        box(q(447,453),0.2,0.55,3.4,394,0x626b6c)
        line(q(429,260),q(429,650),26,0x7a935f,0.25)
        for i in 0..<21 {
            let z = 267+Double(i)*18.5
            box(q(447,z),0.2,0.9,3.8,0.9,metal)
            part("crown",q(429,z),0.26,13,12,13,0x506944,0,9)
        }
        for j in 0..<15 {
            let z = -125 + Double(j)*19
            part("elm",Point(side*362,z),0,15,17,15,0x557b43,0,9)
        }
    }
}
