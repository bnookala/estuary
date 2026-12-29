import Foundation
import simd

extension Airfield {
    private static let boulevardBays = [[4,6,5],[6,4,5]]

    static func traceBoulevard(_ stroke:(Point,Point,Double)->Void) {
        stroke(Point(-237,-267),Point(237,-267),98)
        stroke(Point(-425,-431),Point(425,-431),76)
        for x in [-158.0,0,158] { stroke(Point(x,-302),Point(x,-413),x == 0 ? 53:31) }
        for side in [-1.0,1] {
            let bays = boulevardBays[side < 0 ? 0:1]
            stroke(Point(250*side,-169),Point(250*side,554),90)
            for j in 0..<3 {
                let z = (side<0 ? -14.0:-58)+240*Double(j)
                let end = (359+57*Double(bays[j]))*side
                stroke(Point(250*side,z),Point(end,z),45)
                stroke(Point(end+24*side,z-51),Point(end+24*side,z+51),bays[j]==6 ? 85:49)
            }
        }
    }

    /// An elongated public loop sits inside the six domestic headhouses.
    /// Each side has its own pier lengths and pitch origins, so that the
    /// taxi courts and positions of the terminal doors need not line up.
    func boulevardTerminals() -> [Point] {
        let west = Self.boulevardBays[0], east = Self.boulevardBays[1]
        pad(Point(0,-398),1840,452,slab,0.18)
        for side in [-1.0, 1] {
            let first = side < 0 ? -14.0 : -58
            let outer = first + 600
            pad(Point(side*608,(outer-151)/2),686,outer+215,slab,0.18)
            for j in 0..<16 {
                let x = side*(293 + Double(j)*41)
                line(Point(x,-598),Point(x,outer+18),0.42,0x757979,0.22,1)
            }
            for j in 0..<27 {
                let z = first - 480 + Double(j)*40
                line(Point(side*292,z),Point(side*942,z),0.41,0x757979,0.22,1)
            }
            // Link the finger heads to the outside bypass at both ends.
            let spine = side*862
            line(Point(spine,outer-49),Point(spine,outer-95),1.65,yellow,0.35)
            line(Point(spine,outer-95),Point(spine,-573),1.65,yellow,0.35,oneWay:true)
            for z in [-346.0, 34, 180] {
                pavement([Point(spine,z),Point(side*970,z)])
            }
            pavement([Point(side*970,207),Point(side*970,outer-95)],oneWay:true)
            pavement([Point(side*970,outer-95),Point(spine,outer-95)])
            for j in 0...3 {
                let z = first - 120 + Double(j)*240
                let turn = arc(Point(spine,z-49),Point(spine,z),Point(spine-side*49,z))
                stripe(turn)
                if j < 3 {
                    stripe(arc(Point(spine,z+49),Point(spine,z),Point(spine-side*49,z)))
                }
                line(Point(spine-side*49,z),Point(side*328,z),1.65,yellow,0.35)
            }
            // A continuous passenger gallery runs behind the six distinct
            // street fronts, closing the gaps between the public and apron sides.
            let lo = first-80, hi = first+568
            hall(Point(side*259,(lo+hi)/2),hi-lo,60,12,.pi/2)
            let link = Point(side*233,(lo-223)/2)
            hall(link,236+lo,46,11,.pi/2)
            box(Point(side*213,(lo+hi)/2),6.42,38,0.72,hi-lo,0xccc5b1)
            box(Point(side*228,(hi+650)/2),0.25,0.6,3.4,650-hi,0x677473)
            for j in 0...5 {
                let z = hi+(650-hi)*Double(j)/5
                box(Point(side*228,z),0.25,1,3.7,1,metal)
                part("fanpalm",Point(side*218,z),0.26,9,13,9,0x4d7144,0,9)
            }
            for i in 0..<3 {
                let z = first + Double(i)*240
                let bays = side < 0 ? west[i]:east[i]
                let number = side < 0 ? 3-i:5+i
                boulevardPier(side:side,z:z,bays:bays,number:number)
                boulevardBridge(side:side,z:-36+Double(i)*240)
            }
        }
        internationalHall()
        let path = circuit(-174,174,-186,640,112)
        for (a,b) in zip(path,path.dropFirst()) {
            let v = simd_normalize(b-a)
            line(a-v*2,b+v*2,32,0xc2bfb0,0.23)
            line(a-v*2,b+v*2,26,asphalt,0.26)
            line(a,b,0.44,white,0.32,1)
        }
        for side in [-1.0,1] {
            let entry = arc(Point(side*12,770),Point(side*12,640),Point(side*72,640))
            for (a,b) in zip(entry,entry.dropFirst()) {
                let v = simd_normalize(b-a)
                line(a-v,b+v,18,asphalt,0.26)
                line(a,b,0.44,white,0.32,1)
            }
            for j in 0..<20 {
                let z = -53 + Double(j)*29
                if abs(z-84)>11 && abs(z-324)>11 {
                    part("fanpalm",Point(side*154,z),0,7,11,7,0x517748,0,9)
                }
                for lane in [-6.5,6.5] {
                    let p = Point(side*(174+lane),z)
                    line(p,p+Point(0,13),0.43,white,0.32,1)
                }
            }
            for z in [84.0,324] {
                let x = side * 91
                for end in [-1.0,1] {
                    let p = Point(x,z+end*22)
                    pad(p,92,16,0x829a66,0.15,0,4)
                    for j in -3...3 {
                        part("elm",p+Point(Double(j)*13,0),0.2,9,13,9,0x537048,0,9)
                    }
                }
            }
        }
        boulevardDepartures()
        boulevardLandmark()
        boulevardSpine()
        return circuit(-170,170,-182,636,108)
    }

    /// World Way has a through route at street level and a second
    /// carriageway at the departure doors. The curb deck stays outboard
    /// of the passing lane, below the three elevated pedestrian galleries.
    private func boulevardDepartures() {
        let height = 7.0
        func deck(_ a: Point, _ b: Point, _ low: Double, _ high: Double, rail: Bool) {
            let p = (a+b)/2, run = simd_distance(a,b)
            let u = (b-a)/run, normal = Point(u.y,-u.x)
            let yaw = atan2(normal.y,normal.x)
            let y = (low+high)/2, rise = high-low
            let length = run+min(1.5,run*0.12)
            model.box(p.x,p.y,y-0.83,17,0.75,length,asphalt,0,0,yaw,rise:rise)
            model.part("surface",p.x,p.y,y,16.6,1,length,asphalt,6,0,yaw,rise:rise)
            for side in [-1.0,1] {
                let q = p+normal*(8.25*side)
                if rail || side < 0 {
                    model.box(q.x,q.y,y,0.55,0.88,length,white,0,0,yaw,rise:rise)
                }
                let r = p+normal*(side*2.8)
                model.part("surface",r.x,r.y,y+0.05,0.32,1,run,white,6,1,yaw,rise:rise)
            }
        }
        let loop = circuit(-186,186,-198,637,121)
        for (a,b) in zip(loop,loop.dropFirst()) {
            deck(a,b,height,height,rail:abs(a.x) < 186 || abs(b.x) < 186)
        }
        for side in [-1.0,1] {
            let start = Point(side*30,760)
            let approach = arc(start,Point(side*30,637),Point(side*65,637),16)
            let run = zip(approach,approach.dropFirst()).reduce(0.0) { $0+simd_distance($1.0,$1.1) }
            var y = 0.3
            for (a,b) in zip(approach,approach.dropFirst()) {
                let top = y+(height-0.3)*simd_distance(a,b)/run
                deck(a,b,y,top,rail:true)
                y = top
            }
            // The parallel ramp and surface road diverge at the cross street.
            line(Point(side*12,770),start,16,asphalt,0.26)
            for z in [668.0,704,740] {
                let t = 1-sqrt((z-637)/123)
                let h = 0.3+(760-z)*(height-0.3)/run
                box(Point(side*(30+35*t*t),z),0,4,h-0.70,2.8,metal)
            }
            for i in 0..<16 {
                let z = Double(i)*39-65
                box(Point(side*192,z),0,2,6.4,1.7,metal)
                box(Point(side*187,z),5.85,16,0.53,2.1,white)
                if i%3 != 1 {
                    part("saloon",Point(side*192,z+12),height+0.06,2,1.55,4.6,
                         i%3 == 0 ? 0xeda925 : white,0,0,1)
                }
            }
            for q in [Point(165,598),Point(120,636),Point(167,-159),Point(124,-189)] {
                box(Point(side*q.x,q.y),0,2.5,6.45,2.5,metal)
            }
        }
    }

    /// A circular observation room in a planted court. Each arch springs
    /// from two tapered feet, with the disc tucked underneath the crown.
    private func boulevardLandmark() {
        let p = Point(80,563)
        part("drum",p,0.18,105,0.27,105,0xc5bead)
        part("drum",p,0.45,96,0.15,96,0x718b50)
        part("drum",p,0.60,65,0.25,65,0xd7cfb6)
        part("drum",p,0.85,20,13,20,metal)
        part("drum",p,13.85,39,1.7,39,white)
        part("drum",p,15.55,37,5,37,0x346576)
        part("drum",p,20.55,44,1.7,44,white)
        part("drum",p,22.25,28,1.6,28,0x8ba4ae)
        for side in [-1.0,1] {
            let yaw = side*Double.pi/4
            let u = Point(-sin(yaw),cos(yaw))
            for j in -20..<20 {
                let a = Double(j)/20, b = Double(j+1)/20
                let q = p+u*((a+b)*23)
                let rise = 37*(a*a-b*b)
                let h = 37*(1-(a*a+b*b)/2)
                model.box(q.x,q.y,h,2.8,2+4*abs(a),2.34,white,0,0,yaw,rise:rise)
            }
            for j in -2...2 {
                let angle = Double(j)*0.21
                let q = p+Point(side*cos(angle),sin(angle))*41
                part("fanpalm",q,0.62,7,11,7,0x557146,0,9)
            }
        }
        line(p-Point(0,32),p-Point(0,42),9,0xd7cfb6,0.89)
        line(p-Point(0,42),p-Point(0,48),9,0xd7cfb6,0.57)
        // A curved path frames the four feet and returns to the
        // shuttle lift, just clear of the through lane on the southeast.
        let path = arc(Point(80,518),Point(15,518),Point(15,562))
        for (a,b) in zip(path,path.dropFirst()) { line(a,b,6,0xc8c0ad,0.69) }
        box(Point(13,562),0.2,11,16,10,glass,0,2)
        box(Point(13,562),16.2,13,0.8,12,white)
        box(Point(6,562),11.25,12,0.75,8,metal)
        box(Point(6,562),12,12,3.7,8,glass,0,2)
        box(Point(6,562),15.7,12,0.58,9,white)
        // The airport shuttle passes a smaller fountain on the other side.
        let basin = Point(-82,562)
        pad(basin,113,80,0xc4bdaf,0.22)
        pad(basin,98,63,0x598d92,0.26,0,62)
        for j in -3...3 {
            for end in [-1.0,1] {
                part("fanpalm",basin+Point(Double(j)*14,end*36),0.27,7,13,7,0x4d7241,0,9)
            }
        }
    }

    private func stripe(_ path:[Point]) {
        for (a,b) in zip(path,path.dropFirst()) { line(a,b,1.55,yellow,0.35) }
    }

    private func boulevardPier(side:Double,z:Double,bays:Int,number:Int) {
        let center = Point(side*250,z)
        let accent = [0x257d82,0xd07d35,0x426ea2,0x2d526f,0x9e573b,0x247678,0x536695][number-1]
        let h = 19.0 + Double(number%3)*3
        let rise = Double(bays-3)*3.5
        // Each hall is distinct, down to the span of its glazed roof.
        let length = 165.0 + Double(bays-4)*13
        box(center,0.2,88,h,length,glass,0,40)
        for y in [6.5,13,h] { box(center,y,92,1.2,length+4,white) }
        let sails = bays-2
        let width = (length+4)/Double(sails)
        for j in 0..<sails {
            let offset = (Double(j)-Double(sails-1)/2)*width
            let p = center + Point(0,offset)
            part("barrel",p,h+1,98,rise+3,width-0.5,white)
            box(p,h+rise+3,77,1.45,width*0.21,glass)
        }
        let top = h+rise+5.6
        box(center,h+1,39,top-h-1,38,glass,0,40)
        box(center,top,46,0.91,44,accent)
        mark(String(number),at:center,angle:0,level:top+1.21)
        // Curb canopies are interrupted by the raised glass transfer.
        for end in [-1.0,1] {
            let p = Point(side*198,z+end*48)
            box(p,11.2,22,1.3,72,white)
            box(p-Point(side*11,0),11.2,0.64,1.4,72,accent)
            for t in [-25.0,25] {
                box(p+Point(0,t),0,1,11.2,1,metal)
            }
        }
        let cap = 359.0 + Double(bays)*57
        let pier = Point(side*(cap+284)/2,z)
        hall(pier,cap-284,42,13)
        // A longitudinal clerestory gives the longest fingers a stepped profile.
        if bays == 6 {
            box(pier,17.7,cap-316,2.6,13,glass)
            part("barrel",pier,20.3,cap-313,4.2,16,white)
        }
        // A pair of round satellite lounges with radial parking alternate
        // with a long hammerhead, a stepped club and a low rectangular head.
        let round = number == 2 || number == 5
        let end = Point(side*(cap+24),z)
        if round {
            part("drum",end,0.20,100,19,100,0x3d6374)
            for y in [6.4,13.0,18.5] {
                part("drum",end,y,103,1.6,103,y == 18.5 ? accent:metal)
            }
            part("drum",end,20.1,106,1.6,106,white)
            part("drum",end,21.7,73,2.7,73,glass)
            part("drum",end,24.4,58,2,58,roof)
            for j in 0..<16 {
                let a = Double(j)*Double.pi/8
                let u = Point(cos(a),sin(a))
                box(end+u*36,21.7,29,1.1,2,white,a)
                box(end+u*49,0.2,2,19.9,2,metal,a)
            }
        } else {
            let span = number == 7 ? 142.0:number == 1 ? 89.0:114.0
            box(end,0.2,48,17,span,glass,0,40)
            box(end,16,51,2,span+3,accent)
            if number == 3 || number == 6 {
                for offset in [-13.0,13] {
                    part("barrel",end+Point(offset,0),18,span+5,8,25,white,.pi/2)
                }
            } else {
                part("barrel",end,18,span+5,12,52,white,.pi/2)
                box(end,29.2,10,1.3,span-12,glass)
            }
            if number == 3 {
                box(end-Point(side*39,0),0.2,30,17,82,0x516679,0,40)
                part("barrel",end-Point(side*39,0),17.2,85,6,34,white,.pi/2)
            }
        }
        for face in [-1.0,1] {
            for j in 0..<bays {
                let x = 333 + Double(j)*57
                let wall = Point(side*x,z+face*21)
                gate(wall,Point(0,face),j == bays-1 ? 1.24:1,99)
            }
            if round {
                let radial = Point(side*cos(0.43),face*sin(0.43))
                let wall = end+radial*50
                gate(wall,radial,1.25,(862-abs(wall.x))/abs(radial.x))
            } else {
                let wide=number==3 || number==7
                gate(Point(side*(cap+48),z+face*(wide ? 33:31)),Point(side,0),1.25,862-cap-48,
                     heavy:wide && face<0)
            }
        }
    }

    private func internationalHall() {
        let center = Point(0,-267)
        box(center,0.2,475,25,93,glass,0,40)
        box(center,24.5,484,2,98,metal)
        // High and low vaults alternate across the hall. The centre span
        // reaches a height of 55 m with glazed slots between its ribs.
        for i in -3...3 {
            let p = center + Point(Double(i)*69,0)
            let h = 29-Double(abs(i))*5
            part("barrel",p,26.5,110,h,68.5,white,.pi/2)
            part("barrel",p,26.5,112,h+0.7,46,glass,.pi/2)
            for dz in [-41.0,-21,0,21,41] {
                part("barrel",p+Point(0,dz),26.5,2,h+1.3,68.5,white,.pi/2)
            }
        }
        for s in [-1.0,1] {
            box(Point(s*118,-213),11.2,216,1.6,21,white)
            box(Point(s*118,-202),11.2,216,1.5,0.46,0x35647e)
            box(Point(s*112,-213),6.24,222,0.76,23,0xcac4b5)
            for j in 0..<6 {
                box(Point(s*(24+Double(j)*37),-211),0,1.2,11.2,1.2,metal)
            }
            // Ground equipment awaits the next turn off the taxi courts.
            let stores = Point(s*612,-304)
            pad(stores,216,91,0x818687,0.24)
            line(Point(s*430,-365),Point(s*801,-365),11,asphalt,0.3)
            for k in -3...3 {
                let p = stores+Point(Double(k)*29,0)
                line(p-Point(0,61),p+Point(0,34),9,asphalt,0.31)
                for j in 0..<3 {
                    let spot = p+Point(s*9,Double(j-1)*15)
                    part("van",spot,0.31,2.8,3.1,7.1,white,0,0,1)
                    box(spot-Point(s*7,0),0.35,2,1.4,4,0xccab73,0,0,1)
                }
                if k%2 == 0 {
                    box(p+Point(0,37),0,1,23,1,metal)
                    box(p+Point(0,37),23,9,1,2,white)
                }
            }
            let q = Point(s*138,-263)
            box(q,46.6,42,1,43,0x285779)
            mark("4",at:q,angle:0,level:47.72)
        }
        for x in [-158.0,0,158] { hall(Point(x,-356),117,x == 0 ? 53:31,13,.pi/2) }
        hall(Point(0,-431),850,61,19)
        // Bradley's repeated wave roofs alternate broad white shells and
        // glazed checkerboard slots. The ribs trace the same parabolic chord.
        for i in -4...4 {
            let x = Double(i)*93
            let p = Point(x,-431)
            let h = 12.0 + Double(4-abs(i))*2
            let depth = i%2 == 0 ? 96.0:78.0
            part("barrel",p,24,depth,h,91,white,.pi/2)
            for j in -2...2 {
                let q = p+Point(0,Double(j)*15)
                part("barrel",q,24.8,2.1,h,91,metal,.pi/2)
                if j != 2 {
                    for k in -2...1 where (i+j+k)%2 == 0 {
                        let a = Double(k)/4, b = Double(k+1)/4
                        let high = h*(1-(a*a+b*b)/2)
                        let y = 24.5+high
                        model.box(x+22.75*(a+b),q.y+7.5,y,11.9,0.25,10.5,
                                  0x7896a5,0,0,-.pi/2,rise:h*(a*a-b*b)*10.5/11.375)
                    }
                }
            }
        }
        for j in -6...6 {
            gate(Point(Double(j)*65,-461.5),Point(0,-1),1.46,111.5)
        }
        // Pass the international gates westbound, with a return route
        // on the field collector. Keep the links to the fingers reversible.
        line(Point(-862,-573),Point(-746,-573),1.65,yellow,0.35)
        line(Point(746,-573),Point(-746,-573),1.65,yellow,0.35,oneWay:true)
        line(Point(746,-573),Point(862,-573),1.65,yellow,0.35)
        for x in [-746.0,-410,0,410,746] { pavement([Point(x,-650),Point(x,-573)]) }
    }

    private func boulevardBridge(side:Double,z:Double) {
        // Three parking levels below the skywalk, with an open fourth
        // level reached by an end ramp. The west and east lifts line up.
        let p = Point(side*95,z)
        box(p,0.2,112,2.8,156,0x606566)
        for i in 1...3 {
            let y = 3.1*Double(i)
            box(p,y,114,0.52,158,0xdddcd4)
            if i < 3 { box(p,y+0.52,109,2.58,153,0x596067) }
        }
        for end in [-1.0,1] {
            let deck = p+Point(0,end*38)
            pad(deck,102,48,0x686c6d,9.88)
            for offset in [-21.0,-10,10,21] {
                for sign in [-1.0,1] {
                    let row = deck + Point(sign*27,offset)
                    pad(row,43.2,5,0x5e6566,9.93,0,53)
                    for j in 0..<4 where bits(4) != 0 {
                        let u = Double(j*4 + bits(4)) - 7.5
                        part("saloon",row+Point(u*2.7,0),9.95,1.92,1.54,4.5,
                             j%2 == 0 ? white : 0x475764,0,0,1)
                    }
                }
            }
            for i in -4...4 {
                box(p+Point(Double(i)*13,end*77),0,1,9.8,1.6,metal)
            }
        }
        // A one-way exterior ramp runs parallel to the elevated guideway
        // and joins the rooftop aisle beyond the last row of parked cars.
        let rampX = side*29
        model.box(rampX,z,4.53,8,0.56,138,0x777c7e,rise:9.66)
        for edge in [-1.0,1] {
            model.box(rampX+edge*4,z,5.09,0.45,1.1,138,white,rise:9.66)
        }
        for j in -2...2 {
            let offset = Double(j)*23
            box(Point(rampX,z+offset),0,4.4,4.53+offset*0.07,2,metal)
        }
        box(Point(side*62,z+71),9.34,74,0.58,12,0x696e72)
        line(Point(rampX,z-67),Point(rampX,z-120),9,asphalt,0.24)
        box(p+Point(side*47,0),0,13,17,18,glass,0,40)
        box(p+Point(side*47,0),17,14,1,19,white)
        let link = Point(side*111,z)
        box(link,11.32,199,0.68,14,white)
        box(link,12,199,4.4,13,glass,0,2)
        box(link,16.4,201,0.55,15,white)
        for j in 0..<12 {
            box(link+Point(Double(j)*16-88,0),16.95,11,0.36,7,glass,0,0,1)
        }
    }

    private func boulevardSpine() {
        line(Point(-146,-156),Point(146,-156),12,asphalt,0.24)
        for z in [84.0,324] {
            line(Point(-174,z),Point(174,z),13,asphalt,0.24)
            line(Point(-155,z),Point(155,z),0.44,white,0.3,1)
        }
        for i in 0..<22 {
            let z = -161.0 + Double(i)*39
            if [-156.0,84,324,640].allSatisfy({abs($0-z)>15}) {
                box(Point(0,z),0,5,11,4,metal)
                box(Point(0,z),10.3,20,1.14,4,white)
            }
        }
        for s in [-1.0,1] {
            let p = Point(s*4.8,204)
            box(p,11,7.5,1,540,metal)
            for off in [-1.0,1] {
                box(p+Point(off*1.45,0),12,0.32,0.32,540,0x3a4749)
            }
            for end in [-65.0,473] {
                box(Point(p.x,end),12.3,3.3,1.3,1.3,0xb73429)
            }
        }
        for z in [-36.0,204,444] {
            box(Point(0,z),10.95,38,1,81,metal)
            for s in [-1.0,1] {
                box(Point(s*13,z),11.95,8,5,81,glass,0,2)
                part("barrel",Point(s*13,z),16.95,84,4.5,12,white,.pi/2)
            }
            box(Point(0,z),18,20,0.5,82,glass)
        }
        // People arriving on the city train can cross the main carriageway
        // on a level glazed gallery to the first pair of shuttle platforms.
        let entry = Point(0,602)
        box(entry,11.25,10,0.75,236,metal)
        box(entry,12,9,3.7,236,glass,0,2)
        box(entry,15.7,10.2,0.58,236,white)
        for i in 0..<22 {
            let p = Point(0,489.25+Double(i)*10.65)
            box(p,16.28,4.5,0.15,8.7,glass,0,0,1)
            box(p+Point(0,4.6),12,9.7,3.7,0.52,metal)
        }
        for z in [-71.0,479] {
            box(Point(0,z),12,28,4.4,9,glass,0,2)
            box(Point(0,z),16.4,29,0.73,10,white)
        }
        box(Point(0,-146),11,14,1,152,white)
        box(Point(0,-146),12,13,4.4,152,glass,0,2)
        box(Point(0,-146),16.4,15,0.7,153,white)
        for j in -1...1 {
            part("railcar",Point(4.8,205+Double(j)*20.4),12.33,3.12,3.56,19.8,0x217982)
        }
    }
}
