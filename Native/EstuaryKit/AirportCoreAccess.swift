import Foundation
import simd

extension Airfield {
    /// The loop terminals meet this interchange at one footbridge.
    /// The hall spans the carriageways, leaving all the drop-offs at grade.
    func coreAccess() {
        let accent: Int
        switch plan.family {
        case .radialCore: accent = 0x167a82
        case .fanCore: accent = 0xc5763d
        case .midfieldCore: accent = 0x386295
        default: accent = 0x297354
        }
        line(Point(-905,770),Point(1930,770),18,asphalt,0.24)
        for side in [-1.0,1] {
            // Open the median before the viaduct descends. Rejoin the
            // approach road only after clearing the two portal mouths.
            let lanes = [Point(12,770),Point(12,840),Point(24,946),Point(24,1151),Point(6,1189)]
            for (p,q) in zip(lanes,lanes.dropFirst()) {
                let a = Point(side*p.x,p.y), b = Point(side*q.x,q.y)
                let dir = simd_normalize(b-a)
                line(a-dir,b+dir,18,asphalt,0.24)
                let n = Int(simd_distance(a,b)/13)
                for i in 1..<n {
                    let centre = a+(b-a)*(Double(i)/Double(n))
                    for k in [-3.0,3] {
                        let m = centre+Point(dir.y,-dir.x)*k
                        line(m-dir*3,m+dir*3,0.4,white,0.31,1)
                    }
                }
            }
            for i in 0..<11 {
                let z = 953.0 + Double(i)*19
                let x = side*48
                part("elm",Point(x,z),0,12,14+Double(i%4),12,0x557443,0,9)
                if i%2 == 0 {
                    box(Point(side*36,z),0,0.52,9,0.52,metal)
                    box(Point(side*33,z),9,7,0.5,0.64,metal)
                }
            }
            // Entrance boards stand outside the shoulder. Leave the
            // full median clear above the descending rail alignment.
            box(Point(side*36,1060),0,0.8,7,1.1,metal)
            box(Point(side*25,1060),7,23,3.8,1,accent)
            for k in -1...1 {
                let x = side*24 + Double(k)*6
                box(Point(x,1060.6),9,4.2,0.41,0.2,white,0,0,1)
                box(Point(x,1060.6),8,3,0.39,0.2,white,0,0,1)
            }
            let seed = plan.seed &+ (side < 0 ? 1847 : 2189)
            coreHotelCourt(side:side,seed:seed)
            coreParking(side:side,seed:seed)
        }
        coreStation(accent:accent)
        coreRank(accent:accent)
        coreCafe(accent:accent)
    }

    private func coreStation(accent:Int) {
        // Enclosed walkway between the terminal and the rail mezzanine.
        // Span the whole cross street without a pier in the turning lanes.
        box(Point(0,752),11.25,10,0.75,64,metal)
        box(Point(0,752),12,9,3.7,64,glass,0,2)
        box(Point(0,752),15.7,10.2,0.58,64,white)
        for i in 0..<6 {
            let z = 725.25+Double(i)*10.65
            box(Point(0,z),16.28,4.5,0.15,8.7,glass,0,0,1)
            box(Point(0,z+4.6),12,9.7,3.7,0.52,metal)
        }
        box(Point(0,796),6,73,2.05,24,metal)
        box(Point(0,796),8.05,72,9.6,24,glass,0,40)
        box(Point(0,796),11.5,74,0.5,25,white)
        box(Point(0,796),17.65,75,0.8,26,roof)
        for i in -2...2 {
            let p = Point(Double(i)*14.8,796)
            part("barrel",p,18.45,14.5,3.7,26,roof)
            box(p,21.83,11.8,0.63,5,glass)
        }
        for side in [-1.0,1] {
            // Elevator cores outside the driving lanes lead down to the
            // taxi queue and café. Both hotel lobbies have covered links.
            for x in [31.0,117] {
                box(Point(side*x,796),0,9,16.4,10,glass,0,40)
                box(Point(side*x,796),16.4,11,0.9,12,accent)
            }
            let p = Point(side*76,796)
            box(p,11.32,81,0.68,7.5,metal)
            box(p,12,81,3.6,7,glass,0,2)
            box(p,15.6,81,0.55,8,white)
            for k in 0..<7 {
                box(p+Point(Double(k-3)*11,0),16.15,9,0.19,3,glass,0,0,1)
            }
            // Frame the two ends of the long span outside the taxi loop.
            for u in [45.0,108] {
                for z in [792.0,800] {
                    box(Point(side*u,z),0.18,0.85,11.18,0.85,metal)
                }
                box(Point(side*u,796),11.16,1.25,0.5,9,metal)
            }
        }
        // The mezzanine is at 12 m. Lifts within the hall reach the
        // island at 8.05 m. The two parked trains are on level rail.
        let rail = 7.0, platform = 8.05
        let head = 808.0, tail = 904.0, portal = 1126.0
        let centre = Point(0,(head+tail)/2)
        box(centre,rail,8.8,platform-rail,tail-head,0xc6bda9)
        for i in 0..<7 {
            let p = Point(0,812+Double(i)*12)
            box(p,platform,0.82,4.9,0.82,accent)
            box(p,platform+4.65,11.6,0.44,0.6,metal)
            if i%2 == 1 {
                part("bench",p+Point(1.4,0),platform,2.3,1.1,0.8,accent,.pi/2,0,1)
            }
        }
        for i in 0..<3 {
            let p = Point(0,821+Double(i)*26)
            part("barrel",p,platform+5,25.8,2.5,12,roof,.pi/2)
            box(p,platform+7.32,3.7,0.41,21,glass)
        }
        for side in [-1.0,1] {
            let x = side*6.45
            pad(Point(side*4,centre.y),0.4,96,yellow,platform+0.04)
            box(Point(x,810),rail,3.7,1.48,1.4,0x5b6161)
            box(Point(x,810),rail+1.48,3.9,0.42,1.5,0xce5132)
            for i in 0..<4 {
                let z = 824+Double(i)*20.6+(side > 0 ? 3 : 0)
                part("railcar",Point(x,z),rail+0.08,3.04,3.78,20,side < 0 ? accent : 0xa64931)
            }
        }
        // A 6.5 m drop over 222 m. Rail, beams and parapets all use the
        // same endpoint heights, including the two ends of the slope.
        let fall = 0.5-rail
        for (start,end,rise) in [(head,tail,0.0),(tail,portal,fall)] {
            let z = (start+end)/2, run = end-start, y = rail+rise/2
            model.box(0,z,y-1.2,19.5,1.16,run,0x999c97,rise:rise)
            for side in [-1.0,1] {
                model.part("surface",side*6.45,z,y,4.1,1,run,0x626764,7,rise:rise)
                model.box(side*9.5,z,y-0.1,0.45,1.1,run,white,rise:rise)
            }
        }
        for z in stride(from:796.0,to:portal,by:27) {
            let height = z < head ? 6 : rail-1.2+min(0,fall*(z-tail)/(portal-tail))
            if height < 0.95 { break }
            box(Point(0,z),0,3.8,height,2.6,0x959a95)
            box(Point(0,z),height-0.44,16,0.47,2.6,metal)
        }
        box(Point(0,portal+11),0,22,7.1,22,0x959a95)
        box(Point(0,portal+11),7.1,23,0.68,23,0x728852)
        for side in [-1.0,1] {
            let p = Point(side*6.45,portal-0.2)
            box(p,0.46,7.4,5.87,0.36,0x1c2d35)
            box(p,6.33,8.3,0.45,1.8,white)
        }
    }

    private func coreHotelCourt(side:Double,seed:UInt32) {
        let x = side*176
        var hotel = SiteModel.hotel(width:112,depth:72,seed:seed,streetFloors:side < 0 ? 12 : 9)
        let style = FacadeStyle.make(use:.hotel,neighborhood:.downtown,seed:seed,
                                     overrides:.init(material:.stone,windows:.ribbon))
        hotel.finishWalls(style,includingGlass:false)
        pad(Point(x,834),118,92,0xc5beaf,0.18,0,52)
        model.append(hotel,at:x,840,y:0.24)
        pad(Point(side*89,796),138,10,0xc5beaf,0.19,0,52)
        for direction in [-1.0,1] {
            let u = x+direction*11
            line(Point(u,770),Point(u,811),8,asphalt,0.25)
            for i in 0..<3 {
                part("fanpalm",Point(x+direction*32,784+Double(i)*8),0.24,7,10,7,0x557442,0,9)
            }
        }
        for i in -3...3 {
            part("crown",Point(x+Double(i)*16,888),0,12,15,12,0x63844a,0,9)
        }
    }

    private func coreParking(side:Double,seed:UInt32) {
        // A loop serves both lots without cutting through the taxi rank.
        let x = side*319
        let a = side*244, b = side*397
        line(Point(a,770),Point(a,921),11,asphalt,0.23)
        line(Point(b,770),Point(b,921),11,asphalt,0.23)
        line(Point(a,916),Point(b,916),12,asphalt,0.24)
        for i in 0..<2 {
            let z = 850+Double(i)*132
            let lot = SiteModel.streetParking(width:132,depth:99,seed:seed &+ UInt32(i*37))
            model.append(lot,at:x,z,y:0.2,yaw:i == 0 ? .pi : 0)
            line(Point(x,z-65),Point(x,z-49),8,asphalt,0.25)
            line(Point(x,z+49),Point(x,z+66),8,asphalt,0.25)
        }
        line(Point(x,770),Point(x,790),8,asphalt,0.24)
        // The south exit returns to the loop along the outside edge.
        line(Point(b,916),Point(b,1053),10,asphalt,0.23)
        line(Point(b,1048),Point(x-side*4,1048),10,asphalt,0.24)
        pad(Point(side*220,904),333,5,0xc5beaf,0.21,0,52)
        for i in -2...2 {
            pad(Point(a,904+Double(i)),12,0.45,white,0.31,0,6,1)
        }
        for i in 0..<9 where i != 4 {
            let u = x+Double(i-4)*14
            part("crown",Point(u,789),0,9,13,9,0x537439,0,9)
            part("crown",Point(u,1059),0,10,12,10,0x698748,0,9)
        }
        // Landscaped pedestrian way from the car parks to the hotel lifts.
        pad(Point(side*116,851),5,112,0xc5beaf,0.22,0,52)
        for i in 0..<6 {
            part("fanpalm",Point(side*109,814+Double(i)*15),0,8,12,8,0x477346,0,9)
        }
    }

    private func coreRank(accent:Int) {
        pad(Point(44,847),29,108,0xc5beaf,0.18,0,52)
        pad(Point(78,841),49,136,asphalt,0.22)
        pad(Point(78,831),21,96,0xc6bda9,0.26,0,52)
        pad(Point(78,831),17,91,0x839953,0.28,0,4)
        for j in 0..<6 {
            part("crown",Point(78,806+Double(j)*13),0.32,9,10,9,0x547641,0,9)
        }
        for j in 0..<10 {
            let p = Point(57,806+Double(j)*7.5)
            part("saloon",p,0.26,1.87,1.56,4.65,j%3 == 0 ? white : 0xefb23b,.pi,0,1)
            line(p+Point(2,0),p+Point(2,4),0.33,white,0.31,1)
            if j%2 == 0 {
                box(p-Point(8,0),0.22,0.48,4.4,0.48,metal)
                part("bench",p-Point(12,0),0.22,2.3,1,0.8,0x986e4c,.pi/2,0,1)
            }
        }
        box(Point(50,841),4.55,12,0.52,79,white)
        box(Point(56,841),4.38,0.4,0.75,79,accent)
    }

    private func coreCafe(accent:Int) {
        pad(Point(-68,848),75,114,0xc5beaf,0.21,0,52)
        box(Point(-67,817),0.22,29,4.7,16,glass,0,2)
        box(Point(-67,819),4.92,33,0.6,23,roof)
        box(Point(-67,830),4.4,33,0.8,0.6,accent)
        part("roofplant",Point(-72,817),5.52,6,1.6,4,metal)
        box(Point(-67,865),0.22,15,0.4,57,white)
        pad(Point(-67,865),14,56,0x3f959c,0.66,0,62)
        for side in [-1.0,1] {
            for i in 0..<6 {
                let p = Point(-67+side*16,839+Double(i)*10)
                part("parasol",p,0.24,5,3.4,5,i%2 == 0 ? white : accent)
                part("bench",p+Point(0,1.4),0.24,2.4,1,0.8,0x87593f,0,0,1)
            }
            for i in 0..<8 {
                part("crown",Point(-67+side*29,810+Double(i)*12),0.23,8,10,8,0x577c43,0,9)
            }
        }
    }
}
