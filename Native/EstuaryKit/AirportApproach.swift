import Foundation
import simd

extension Airfield {
    /// Up to four transfer lots, allowing for shared use at hubs. The same
    /// junction sets the end of the truck road and the bypass connection.
    var approachLayout: (lots:Int, junction:Double, firstDepot:Double, freightEnd:Double) {
        let count = min(4,layout.hallCount + 1)
        // Place the freight courts east of the rail portal, leaving the
        // roundabout just beyond the translated terminal boulevard.
        let extended = plan.family.branchExtension > 0
        let junction = extended ? 1870.0 : 1390 + Double(count)*76
        let first = extended ? 450.0 : 245
        return (count, junction, first, first + Double(count-1)*214)
    }

    /// The airport boulevard stays on the centre line at both ends. A
    /// distributor branches to the coach stops and hotels on the west,
    /// and the truck courts and a stormwater basin on the east.
    func airportApproach() {
        let (count,z,firstDepot,freightEnd) = approachLayout
        let extra = plan.family.branchExtension
        let hub = Point(0, z)
        let parkingEnd = 220.0 + Double(count - 1) * 162
        let parkway = 0x484f53, grass = 0x7e934f
        // A pair of gently flared carriageways either side of the planted
        // median. The four splitter islands keep truck turns off the kerbs.
        for sign in [-1.0, 1] {
            let edge = sign < 0 ? 1189 + extra : plan.halfSize.y - 1
            let bend = z + sign * 133
            let span = abs(edge - bend)
            for side in [-1.0, 1] {
                let a = Point(side * 6, edge)
                let b = Point(side * 15, bend)
                line(a, b, 16, parkway, 0.24)
                let steps = max(1,Int(span / 14))
                let step = (b-a) / Double(steps)
                for i in 0..<steps {
                    let p = a + step * Double(i)
                    line(p, p + step * 0.48, 0.44, white, 0.3, 1)
                    if i % 2 == 1 {
                        let u = p.x + side * 21
                        part("elm", Point(u,p.y), 0, 12, 15, 12, 0x5e7841, 0, 0, 1)
                    }
                }
                let road = arc(b, Point(side * 15, z + sign * 68), hub + Point(side * 30,sign * 46), 7)
                let arm = arc(hub + Point(sign * 138,side * 5), hub + Point(sign * 67,side * 5),
                              hub + Point(sign * 46,side * 30), 7)
                for (path,width) in [(road,16.0),(arm,11.0)] {
                    for (p,q) in zip(path,path.dropFirst()) {
                        let v = simd_normalize(q-p)
                        line(p-v, q+v, width, parkway, 0.24)
                        line(p, q, 0.42, white, 0.31, 1)
                    }
                }
            }
            // At the short north tie the two inner lanes already merge.
            for at in [99.0,128,157] where at < abs(edge-z)-12 {
                part("fanpalm", Point(0,z + sign * at), 0.1, 8, 12, 8, 0x4d783e, 0, 9)
            }
        }
        // Continuous circular lanes with a raised garden and fountain.
        part("drum", hub, 0, 130, 0.18, 130, parkway)
        part("drum", hub, 0.18, 89, 0.38, 89, metal)
        part("drum", hub, 0.56, 85, 0.22, 85, grass)
        part("drum", hub, 0.78, 46, 0.44, 46, white)
        part("drum", hub, 1.22, 42, 0.12, 42, 0x3594a0)
        for i in 0..<36 {
            let a = Double(i) * .pi / 18
            let direction = Point(cos(a), sin(a))
            pad(hub + direction * 54, 0.55, 5.2, white, 0.32, a, 6, 1)
            if i % 3 == 0 {
                let h = 13 + 7 * cos(a * Double(count))
                part("fanpalm", hub + direction * 33, 0.78, 10, 14, 10, 0x50763c, a, 9)
                box(hub + direction * 9, 1.34, 1.4, h, 3.8, i % 2 == 0 ? white : 0xb56d34, a + 0.56)
            }
        }
        // The west arm wraps behind the shuttle lots. Its return road
        // meets the centre aisle of each lot without cutting across a bay.
        let west = -parkingEnd-98
        let exit = z-185
        let turn = arc(Point(west+22,z),Point(west,z),Point(west,z-22))
        let rear = arc(Point(west,exit+22),Point(west,exit),Point(west+22,exit))
        let route = [Point(-135,z)] + turn + rear + [Point(-214,exit)]
        for (a,b) in zip(route,route.dropFirst()) {
            let v = simd_normalize(b-a)
            let width = a.y == z && b.y == z ? 20.0 : 13
            line(a-v,b+v,width,parkway,0.23)
        }
        // Pay lanes at the exit. Keep the centre of the carriageway clear
        // beneath the canopy by placing both columns outside the kerbs.
        let booth = Point(west,z-97)
        box(booth,5,20,0.8,12,white)
        box(booth+Point(0,6),4.85,20,0.58,0.6,0x2d776d)
        for side in [-1.0,1] {
            box(booth+Point(side*8,0),0,1,5,1,metal)
            box(booth+Point(side*5,0),0.24,2,3.2,4,glass,0,2)
        }
        line(Point(135,z), Point(freightEnd+80,z), 20, parkway, 0.23)
        for i in 0..<count {
            let key = plan.seed &+ UInt32(i * 37)
            let x = -220.0 - Double(i) * 162
            let lot = SiteModel.streetParking(width:146,depth:116,seed:key)
            model.append(lot,at:x,z-108,y:0.20,yaw:.pi)
            line(Point(x,z-51),Point(x,z),9,parkway,0.23)
            line(Point(x,z-165),Point(x,exit),7,parkway,0.23)
            // Each shaded shuttle stop faces a crossing to the hotel side.
            let stop = x + 32
            pad(Point(stop,z-31),46,38,0xbdb4a2,0.2,0,52)
            box(Point(stop,z-33),0.2,22,4,4,glass,0,2)
            part("barrel",Point(stop,z-33),4.2,28,2,10,roof)
            part("coach",Point(stop,z-20),0.2,2.6,3.12,12,0x298791,.pi/2)
            for j in -3...3 {
                pad(Point(stop-17+Double(j)*1.4,z),0.75,21,white,0.3,0,6,1)
            }
            for j in 0..<6 {
                part("crown",Point(x-65+Double(j)*10,z-38),0,8,10,8,0x657f47,0,9)
            }
            expressDepot(at:Point(firstDepot + Double(i)*214,z),index:i)
        }
        let hotels = count == 4 ? 2 : 1
        let style = FacadeStyle.make(use:.hotel,neighborhood:.downtown,seed:plan.seed,
                                     overrides:.init(material:.stone,windows:.ribbon))
        for i in 0..<hotels {
            let x = -220.0 - Double(i)*162
            var hotel = SiteModel.hotel(width:128,depth:78,seed:plan.seed &+ UInt32(i),
                                        streetFloors:i == 0 ? 10 : 8)
            hotel.finishWalls(style,includingGlass:false)
            model.append(hotel,at:x,z+79,y:0.18)
            for side in [-1.0,1] {
                line(Point(x+side*11,z),Point(x+side*11,z+46),8,parkway,0.23)
            }
        }
        let hall = -220.0 - Double(hotels)*162
        line(Point(hall,z),Point(hall,z+44),13,parkway,0.23)
        pad(Point(hall,z+73),146,94,0xbdb4a2,0.16,0,52)
        box(Point(hall,z+85),0.2,123,13,61,glass,0,40)
        box(Point(hall,z+54),5,70,1,17,metal)
        for i in -2...2 {
            let p = Point(hall+Double(i)*25,z+85)
            part("barrel",p,13,25,5,65,roof)
            box(p,17.6,7,0.92,56,glass)
        }
        // A single walk serves the passenger buildings and every shuttle crossing.
        pad(Point(-(parkingEnd+220)/2,z+17),parkingEnd-85,7,0xc0bca9,0.19,0,52)
        // The southern seawall has its own patrol lane. Use a shallower
        // basin and a tighter bank here when the boulevard extends south.
        let bankEnd = extra > 0 ? min(freightEnd,820) : freightEnd
        let basin = Point((bankEnd+245)/2,z+(extra > 0 ? 60 : 133))
        let length = bankEnd-110
        let depth = extra > 0 ? 52.0 : 155
        part("drum",basin,0.01,length+29,0.17,depth,0x819558)
        part("drum",basin,0.18,length,0.14,depth-25,0x628f92)
        // Use irregular shelterbelts on the service boundary and pond bank.
        let beltWidth = freightEnd - firstDepot + 237
        for i in 0..<(count*17) {
            let t = Double(i) / Double(count*17)
            let crown = Double(11 + bits(8))
            let points = [Point(-144-(parkingEnd-37)*t,z-207-Double(bits(26))),
                          Point(firstDepot-91+beltWidth*t,z-232-Double(bits(34))),
                          basin+Point((length+56)*0.5*cos(2 * .pi * t),(depth/2+10.5)*sin(2 * .pi * t))]
            for p in points {
                part("crown",p,0,crown,crown+3,crown,i%2 == 0 ? 0x526c3a:0x698647,0,9)
            }
        }
    }

    private func expressDepot(at p:Point,index:Int) {
        let accent = [0x316876,0xb5783d,0x476486,0x75884c][index]
        pad(p-Point(0,120),194,189,0x939690,0.17)
        box(p-Point(0,157),0.18,167,11,98,metal,0,13)
        box(p-Point(0,157),11,171,1.25,102,roof)
        box(p-Point(0,106),9,168,1.8,6,accent)
        for i in -4...4 {
            let q = p + Point(Double(i)*18,-108)
            box(q,0.2,7.2,6,1.6,0x394750)
            box(q-Point(0,48),12.25,3.4,0.6,83,0x81a3aa)
            line(q+Point(8,2),q+Point(8,39),0.58,white,0.3,1)
            if bits(4) != 0 {
                box(q+Point(0,10),1.14,2.55,3,14,i%2==0 ? white:metal)
                part("van",q+Point(0,20),0.21,2.68,3.4,5,accent,0,0,1)
            }
        }
        for side in [-1.0,1] {
            let x = p.x + side * 76
            line(Point(x,p.y),Point(x,p.y-45),13,asphalt,0.24)
            box(Point(x+9,p.y-23),0.21,5,3.5,7,glass)
            box(Point(x+9,p.y-23),3.7,7,0.56,9,white)
        }
    }
}
