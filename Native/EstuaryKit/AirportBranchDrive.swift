import Foundation
import simd

extension Airfield {
    /// The same short-stay ramps and station bridges serve both buildings.
    /// Delta wraps the transfer hall with tight turning heads. Orchard has
    /// broad returns beyond the ends of the departures canopy.
    func branchDrive() -> [Point] {
        let delta = plan.family == .delta
        func end(_ sign:Double,_ inset:Double) -> [Point] {
            let radius = 52-inset
            let length = delta ? 321.0:386
            let reach = (delta ? 52.0:135)-inset
            return (0...24).map { i in
                let a = Double(i)*Double.pi/24
                return Point(sign*(length + reach*sin(a)),546-radius*cos(a))
            }
        }
        func path(_ inset:Double) -> [Point] {
            let right = end(1,inset)
            return right + end(-1,inset).reversed() + [right[0]]
        }
        let pavement = path(0)
        for (a,b) in zip(pavement,pavement.dropFirst()) {
            let v = simd_normalize(b-a)*2
            line(a-v,b+v,25,0xbfb8aa,0.25)
            line(a-v,b+v,20,asphalt,0.27)
            line(a,b,0.48,white,0.31,1)
        }
        let stone = 0xc9c4b4
        pad(Point(0,546),delta ? 632:786,78,stone,0.28)
        for sign in [-1.0,1] {
            let width = delta ? 105.0:193
            let x = sign*(210+width/2)
            // Two ranks of angled coach bays flanking each lift core.
            pad(Point(x,546),width,76,0x747c80,0.3)
            pad(Point(x,546),width,19,stone,0.32)
            let stops = delta ? [221.0,264,294]:[222.0,254,286,338,375]
            for (index,u) in stops.enumerated() {
                let p = Point(sign*u,546)
                box(p,0.34,4,4.5,5,glass,0,2)
                part("barrel",p,4.8,30,2.3,15,white)
                for side in [-1.0,1] {
                    let a = p+Point(-10*sign,side*10)
                    line(a,a+Point(-9*sign,side*27),0.59,white,0.34)
                    if (index%2 == 0) == (side > 0) {
                        part("coach",p+Point(0,side*24),0.32,2.7,3.2,12,liveries[index],-0.33*side*sign)
                    }
                }
            }
            // A clear route through the island joins the two zebras.
            pad(Point(sign*196,546),14,50,0xd6d0c0,0.33)
            let p = Point(sign*(delta ? 337:447),546)
            let w = delta ? 36.0:87
            part("drum",p,0.06,w,0.26,62,0x749350)
            for j in -1...1 {
                part(delta ? "crown":"fanpalm",p+Point(Double(j)*w/4,0),0.33,9,11,9,0x537a40)
            }
        }
        if delta {
            // A pair of parallel barrel-vaulted bays, lower than the
            // check-in hall, echo the transport building on the island.
            let p = Point(0,546)
            box(p,0.3,342,12,50,glass,0,2)
            for z in [533.0,559] {
                part("barrel",Point(0,z),12,346,7.2,26,white)
                box(Point(0,z),19,332,0.42,5.2,0x507b89)
            }
            for i in -9...9 {
                let q = p+Point(Double(i)*17,0)
                box(q,0.32,1.2,12,52,metal)
                for side in [-1.0,1] {
                    part("crown",q+Point(0,side*33),0.3,9,8,9,0x567549)
                }
            }
            // A covered central walk bridges the departure lanes.
            box(Point(0,494),9.8,38,1,58,metal)
            box(Point(0,494),10.8,36,5,58,glass,0,2)
            part("barrel",Point(0,494),15.8,57,4,38,white,.pi/2)
        } else {
            // Two pools frame a round prayer hall and the station walks.
            let p = Point(0,546)
            part("drum",p,0.31,59,11,59,glass,0,2)
            part("drum",p,11.3,64,2,64,white)
            part("prayerDome",p,13.3,62,18,62,0xe8e3d5)
            let tower = p+Point(-34,24)
            part("drum",tower,0.3,7,33,7,0xdacdb8)
            part("drum",tower,33.3,8,1.2,8,white)
            part("drum",tower,34.5,5,6,5,glass)
            part("drum",tower,40.5,6,1.2,6,white)
            for sign in [-1.0,1] {
                let pool = p+Point(sign*110,0)
                pad(pool,141,48,white,0.31)
                pad(pool,137,44,0x4fa3a9,0.36,0,62)
                for j in -5...5 {
                    for side in [-1.0,1] {
                        let q = pool+Point(Double(j)*12,side*31)
                        part("fanpalm",q,0.31,8,10+Double(abs(j)%3),8,0x537438)
                    }
                }
            }
        }
        return path(4)
    }
}
