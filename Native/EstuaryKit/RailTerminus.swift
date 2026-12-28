import Foundation
import simd

/// Head-on passenger stations. The street is at −Z. Each island owns
/// its platform, two buffered tracks and one branch of the approach.
enum RailTerminus: String, CaseIterable {
    case local, city, grand

    private struct Plan {
        let width, depth, setback, length, hallWidth, hallDepth, cover: Double
        // Number of cars on each face, with zero for an empty track.
        let trains: [Int]
        var islands: Int { trains.count/2 }
        var head: Double { setback-depth/2 }
        var front: Double { head-7-hallDepth }
        var end: Double { head+length }
        var side: Double { 9*Double(islands) }
    }

    private var plan: Plan {
        switch self {
        case .local: return Plan(width:88,depth:280,setback:58,length:110,
                                 hallWidth:48,hallDepth:12,cover:52,trains:[4,0])
        case .city: return Plan(width:116,depth:420,setback:72,length:180,
                                hallWidth:68,hallDepth:18,cover:92,trains:[0,7,0,8])
        case .grand: return Plan(width:166,depth:600,setback:84,length:270,
                                 hallWidth:88,hallDepth:20,cover:156,trains:[11,0,8,12,0,10,0,12])
        }
    }

    func model(seed:UInt32) -> SiteModel {
        let p = plan
        var site = SiteModel(width:p.width,depth:p.depth,seed:seed)
        forecourt(&site,p)
        flanks(&site,p)
        for i in 0..<p.islands {
            let x = 9+Double(i)*18-p.side
            island(&site,p,index:i,x:x)
        }
        if self == .grand {
            for x in [-18.0,18] {
                site.append(trainShed(length:p.cover),at:x,p.head+p.cover/2)
            }
        }
        return site
    }

    private func forecourt(_ site:inout SiteModel,_ p:Plan) {
        let street = -p.depth/2+9, plaza = street+6
        site.plate(0,street,p.width,12,0x565c60)
        site.plate(0,street-7.5,p.width,3,0xc3bca9,52)
        site.plate(0,(plaza+p.head)/2,p.width-18,p.head-plaza,0xc9c0aa,52,0.03)
        for i in -5...5 { site.plate(0,street+Double(i),5,0.52,0xfaf3d7,0,0.09) }
        for sign in [-1.0,1] {
            for x in stride(from:6.0,to:p.width/2-2,by:6) {
                site.plate(x*sign,street-1.6,3,0.15,0xf1eedf,0,0.09)
            }
        }

        let center = p.front+p.hallDepth/2
        let hall = self == .city ? cityHall(p,seed:site.seed)
            : SiteModel.station(width:p.hallWidth,depth:p.hallDepth,seed:site.seed,terminus:self == .grand,clock:false)
        // A transverse concourse links the buffer stops at platform height.
        site.box(0,(p.front+p.head)/2,0,p.hallWidth,1.03,p.head-p.front,0xbbb5a6,6)
        site.append(hall,at:0,center,y:1.03)
        for i in 0..<6 {
            site.box(0,p.front-2.2+Double(i)*0.4,0,0.4*p.hallWidth,
                     0.03+Double(i+1)/6,0.4,0xded6bf)
        }
        // The accessible approach rises one metre over sixteen.
        let ramp = 0.36*p.hallWidth
        site.box(ramp,p.front-8,-0.51,3.1,1.04,16,0xded6bf,0,0,0,rise:1)
        for sign in [-1.0,1] {
            site.box(ramp+sign*1.51,p.front-8,0.53,0.16,0.26,16,0x938f80,0,0,0,rise:1)
        }
        for i in 0..<(p.islands*4+4) {
            let offset = Double((i*13+Int(site.seed%7))%17)/17
            let z = plaza+1.4+offset*(p.front-plaza-4.5)
            let x = Double((i*7)%11-5)*0.72
            let coat = [0x9c443c,0x3e6268,0xa67a39,0x414149][i%4]
            site.part("walker",x,z,0.05,0.64,1.74,0.6,coat,0,1,i%2==0 ? 0:.pi)
        }
        if self == .grand {
            let z = center-3
            site.box(0,z,14,10,15.5,10,0xb08b68)
            for sign in [-1.0,1] {
                site.box(sign*4.6,z,16,0.84,13,10.25,0xecdcbf)
            }
            for h in [19.0,28.9] { site.box(0,z,h,11,0.6,11,0xeadfc2) }
            site.stationClock(z:z-5.1,y:24.2,size:7.4)
            site.box(0,z,29.5,8.2,3,8.2,0x48717a,40)
            site.part("hip",0,z,32.5,10,4.7,10,0x447070,3)
        }

        let buses = self == .grand ? 3 : self == .city ? 2:1
        for i in 0..<buses {
            let x = -14-Double(i)*17
            site.part("coach",x,street+4,0.1,2.58,3.25,12.3,0xb04634,0,0,.pi/2)
            site.plate(x,street+2,13.8,0.16,0xe9c471,0,0.09)
            site.box(x,plaza+2.2,0.04,9,2.8,0.15,0x62949a,40)
            site.box(x,plaza+1.55,2.84,9.4,0.28,2.85,0x32646a)
            site.part("bench",x,plaza+1.4,0.07,3,1.3,0.95,0x855a40,0,1)
        }
        for i in 0..<(buses+2) {
            let x = 9+Double(i)*6.3
            site.part("saloon",x,street+4,0.1,1.92,1.58,4.74,i%2==0 ? 0xe8ad39:0xf8edce,0,0,.pi/2)
        }
        for sign in [-1.0,1] {
            let n = Int((p.width/2-18)/10)
            for i in 0..<n {
                let x = sign*(9+10*Double(i))
                if sign>0 && abs(x-ramp)<5 { continue }
                let z = 0.5*(plaza+p.front)
                site.box(x,z,0.03,7.6,0.33,4.5,0x8c9757,4)
                site.part("crown",x,z,0.36,6.3,8,6.3,i%2==1 ? 0x57703e:0x82934c,9)
                site.part("bench",x,z+3,0.03,2.5,1.3,0.8,0x87593f,0,1)
            }
        }
    }

    /// A glazed hall with two butterfly roofs on the same centres as
    /// the city platforms, and low ticket and retail wings on either side.
    private func cityHall(_ p:Plan,seed:UInt32) -> SiteModel {
        var hall = SiteModel(width:p.hallWidth,depth:p.hallDepth,seed:seed)
        hall.box(0,1,0,36,10,15,0x598c94,2)
        hall.box(0,-7.5,4,28,0.54,3,0x21747c)
        for i in -5...5 { hall.box(Double(i)*3.4,-6.8,0,0.44,10,0.58,0xd9d7c4) }
        for sign in [-1.0,1] {
            let x = sign*26
            hall.box(x,0,0,15.8,8,16,0xbe845b,19)
            hall.box(x,0,8,16,0.66,16.6,0xddd5c0)
            hall.part("chiller",x,2,8.66,6,1.4,4,0x8b9695)
            for wing in [-1.0,1] {
                let center = sign*9+wing*4.5
                hall.box(center,0,11.3,18,0.48,9,0xe3e4d8,0,0,-.pi/2,rise:wing*2.6)
                hall.box(center,0,11.81,14,0.12,2.8,0x558c98,0,0,-.pi/2,rise:wing*2.6*2.8/9)
            }
        }
        return hall
    }

    private func island(_ site:inout SiteModel,_ p:Plan,index:Int,x:Double) {
        let mid = p.head+p.length/2
        site.box(x,mid,0,9.4,1.03,p.length,0xc7c0ad,6)
        if self != .grand {
            let roof = SiteModel.platformRoof(length:p.cover,depth:self == .local ? 8.3:11,
                                               color:0x26717b,terminus:self == .city)
            site.append(roof,at:x,p.head+p.cover/2,y:1.03,yaw:.pi/2)
        }
        for i in 0..<Int(p.length/24) {
            let z = p.head+13+Double(i)*24
            site.part("bench",x,z,1.03,2.8,1.3,0.86,0x88583d,0,1,.pi/2)
            site.part("walker",x-2.1,z+3,1.05,0.61,1.75,0.65,i%2==0 ? 0xa84331:0x306071,0,1)
            if z>p.head+p.cover {
                site.box(x,z-4,1.03,0.21,5.1,0.21,0x424b49)
                site.box(x,z-4,6.13,3.5,0.28,0.36,0xe8e2c7)
            }
        }
        let base = p.end+6
        let join = base+min(80,(p.depth/2-base)*0.72)
        for face in 0...1 {
            let sign = face==0 ? -1.0:1.0, track = x+sign*6.5
            site.plate(x+sign*4.35,mid,0.32,p.length,0xffc23d,0,1.05)
            site.plate(track,mid+3,4.64,p.length+6,0x736b60,7,0.15)
            site.box(track,p.head+1.5,0.15,3.24,1.08,1.6,0x3d4645)
            site.box(track,p.head+1.5,1.23,3.38,0.51,1.7,0xc24430)
            let signal = x+sign*2.8
            site.box(signal,p.end+2,0,0.23,3.9,0.23,0x5c6465)
            site.box(signal,p.end+2,3.9,0.68,1.63,0.46,0x222a2a)
            site.box(signal,p.end+1.73,4.1,0.28,0.28,0.09,0xe9492e)
            let slot = 2*index+face
            let color = [0xc04330,0x208a92,0xe69b2d,0x2f5193][(slot+Int(site.seed%4))%4]
            for j in 0..<p.trains[slot] {
                let z = p.head+17+Double(j)*20.1
                site.part("railcar",track,z,0.22,3.08,3.75,19.7,color)
            }
            // Lift one of the two blades very slightly where they overlap.
            curve(&site,from:Point(track,base),to:Point(x,join),y:0.17+0.02*Double(face))
        }
        // Fan out of the station into a compact set of main lines.
        let exit = x*5/18
        let tangent = self == .local ? join:p.depth/2-18
        if tangent>join { curve(&site,from:Point(x,join),to:Point(exit,tangent),y:0.14) }
        let run = p.depth/2-tangent
        site.plate(exit,(p.depth-run)/2,4.64,run,0x736b60,7,0.15)
    }

    private func curve(_ site:inout SiteModel,from a:Point,to b:Point,y:Double) {
        let n = Int(ceil((b.y-a.y)/7))
        var previous = a
        for j in 1...n {
            let t = Double(j)/Double(n)
            let next = a+(b-a)*Point(t*t*(3-2*t),t)
            let v = next-previous, q = (next+previous)/2
            site.plate(q.x,q.y,4.64,simd_length(v)+0.24,0x736b60,7,y+Double(j%2)*0.01,-atan2(v.x,v.y))
            previous = next
        }
    }

    /// Segment a 36 m clear span into shallow chords. Glazing alternates
    /// with opaque panels. Ribs follow the roof over both islands.
    private func trainShed(length:Double) -> SiteModel {
        var roof = SiteModel(width:36,depth:length,seed:0)
        let steel = 0x34585d, bays = Int(length/13)
        for i in 0..<12 {
            let x = Double(i)*3-16.5
            func height(_ x:Double) -> Double { 16.2-7.4*x*x/324 }
            let low = height(x-1.5), high = height(x+1.5)
            let color = [2,3,5,6,8,9].contains(i) ? 0x628e98:0xdedecf
            roof.box(x,0,(low+high)/2,length,0.22,3,color,0,0,-.pi/2,rise:high-low)
            for j in 0...bays {
                let z = (Double(j)/Double(bays)-0.5)*(length-0.75)
                roof.box(x,z,(low+high)/2-0.21,0.64,0.54,3,steel,0,0,-.pi/2,rise:high-low)
            }
        }
        for i in 0...bays {
            let z = (Double(i)/Double(bays)-0.5)*(length-0.75)
            for x in [-17.63,17.63] { roof.box(x,z,0,0.64,8.8,0.73,steel) }
            roof.box(0,z,8.3,35.7,0.51,0.43,steel)
        }
        return roof
    }

    /// Separate vehicle access to the station lots and signal cabin.
    /// The service streets end at turning pads before the switch fan.
    private func flanks(_ site:inout SiteModel,_ p:Plan) {
        let start = -p.depth/2+15, stop = p.end+8
        var rng = CitySurvey.Random(state:site.seed ^ 0x815c32a1)
        for sign in [-1.0,1] {
            let lane = sign*(p.width/2-5)
            site.plate(lane,(start+stop)/2,8,stop-start,0x626567)
            site.plate(lane-sign*4,stop,16,16,0x626567,6,0.075)
            let depth = p.width/2-9-p.side-3
            let run = min(p.length-56,112)
            let x = sign*(p.side+3+depth/2)
            let lot = SiteModel.streetParking(width:run,depth:depth,seed:site.seed &+ (sign>0 ? 1:2))
            site.append(lot,at:x,p.head+run/2+4,yaw:sign*Double.pi/2)
            site.plate(x,p.head+2,depth,4,0xc9c0aa,52)
            let cabin = p.end-22
            site.plate(x,cabin,depth,36,0xb9b29e,52)
            site.box(x,cabin,0.06,10,5,18,0xaa6b4a,19)
            if sign<0 {
                site.box(x,cabin,5.06,10.4,3.55,18.4,0x507883,40)
                site.box(x,cabin,8.61,11,0.66,19,0xe5e1cc)
            } else {
                site.part("gable",x,cabin,5.06,19,1.72,11,0x41666b,3,0,.pi/2)
                site.part("van",x,cabin+13,0.1,2.2,2.5,5.2,0xd9ddd3)
            }
            if self == .grand && sign>0 {
                site.append(.hotel(width:74,depth:depth,seed:site.seed),at:x,p.head+run+60,yaw:.pi/2)
            } else {
                for z in stride(from:p.head+run+10,to:cabin-21,by:10) {
                    for dx in [-5.0,5] {
                        site.part("crown",x+dx,z,0,7,7+rng.draw()*4,7,0x658347,9)
                    }
                }
            }
            for z in stride(from:stop+17,to:p.depth/2-7,by:8) {
                for j in 0..<3 where rng.draw()>0.24 {
                    let pos = p.side+5+(Double(j)+rng.draw()*0.55)*depth/3
                    let d = 5+rng.draw()*4
                    site.part("crown",sign*pos,z+rng.draw()*2,0,d,d+3,d,
                              rng.draw()>0.5 ? 0x59753b:0x788d4b,9)
                }
            }
        }
    }
}
