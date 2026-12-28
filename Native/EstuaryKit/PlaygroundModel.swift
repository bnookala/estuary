import Foundation
import simd

extension SiteModel {
    /// Keep equipment at child scale. Extra land buys separate play zones,
    /// a second lookout and a shaded edge for carers.
    static func playground(width w:Double,depth d:Double,seed:UInt32) -> Self {
        var yard = Self(width:w,depth:d,seed:seed)
        let color = [0xce4935,0x258c97,0x356ba3][Int(seed%3)]
        let swings = w>=15 && d>=9
        let twins = w>=24 && d>=12
        let rest = swings && d>=16
        let x = swings ? -min(w*0.24,10):0
        let z = rest ? 2.4:0
        let turn = seed & 4 == 0 ? 0.0:Double.pi
        let tower = lookout(seed,color)
        yard.append(tower,at:x,z+(twins ? 2.8:0),yaw:turn)
        if twins {
            yard.append(lookout(seed,0xe49b32),at:x,z-2.8,yaw:turn)
            let bx = x-1.2*cos(turn)
            yard.box(bx,z,1.36,1.21,0.16,4.1,0xb47e50)
            for sign in [-1.0,1.0] {
                yard.box(bx+sign*0.57,z,1.52,0.1,0.67,4.1,color,0,1)
            }
        }
        if swings {
            yard.append(swingSet(seed,color),at:-x,z)
            if twins {
                yard.part("drum",0,z,0,4.7,0.24,4.7,0x975f41)
                yard.part("drum",0,z,0.24,4.25,0.03,4.25,0xe7cb90)
            }
        }
        if rest {
            let span = min(w-2,34.0), front = max(-d/2+2.4,-7.5)
            // Keep the parents' shelters near the play zone even on a
            // deep site. The middle path stops at the sandpit's rim.
            let walk = d/2+z-2.35
            yard.plate(0,(walk-d)/2,min(2.5,2*(-x-3)),walk,0xd3b995,52,0.08)
            yard.plate(0,front,span,3.6,0xd3b995,52)
            for sign in [-1.0,1.0] {
                yard.part("bench",sign*span*0.27,front,0.08,2.5,1,0.86,0x815d41,0,1)
                if d>=24 { yard.part("crown",sign*(w/2-3),d/2-3,0,5.6,7.6,5.6,0x638243,9) }
                if w>=48 && d>=32 {
                    let side = sign*min(w/2-5,22)
                    for i in [-1.0,0,1] {
                        yard.part("crown",side,i*10,0,8.5,10.5,8.5,0x507747,9)
                    }
                }
                for post in [-1.0,1.0] {
                    yard.box(sign*span*0.27+post*1.8,front,0,0.16,2.8,0.16,0x5e5350)
                }
                yard.part("hip",sign*span*0.27,front,2.8,4.4,0.9,3.1,color,3)
            }
        }
        return yard
    }

    private static func lookout(_ seed:UInt32,_ color:Int) -> Self {
        var tower = Self(width:6,depth:4,seed:seed)
        tower.plate(0,0,5.9,3.9,0xb48a62)
        for x in [-1.84,-0.56] {
            for z in [-0.64,0.64] { tower.box(x,z,0,0.13,2.95,0.13,0x895336) }
        }
        tower.box(-1.2,0,1.36,1.54,0.16,1.54,0xd39a58)
        tower.part("pyramid",-1.2,0,2.95,2.04,0.94,2.04,color,3)
        tower.box(1.04,0,0.81,0.84,0.11,3.04,0xffbf30,0,0,.pi/2,rise:1.22)
        tower.box(-2.41,0,0.74,0.72,0.13,0.97,0x865438,0,1,-.pi/2,rise:1.29)
        return tower
    }

    private static func swingSet(_ seed:UInt32,_ color:Int) -> Self {
        var frame = Self(width:6,depth:7,seed:seed)
        frame.plate(0,0,6,7,0x548783)
        for sign in [-1.0,1.0] {
            frame.box(sign*2.25,0,0,0.18,2.89,0.18,color)
            for side in [-1.0,1.0] {
                frame.box(sign+side*0.32,0,0.6,0.04,2.27,0.04,0x3c4846,0,1)
            }
            frame.box(sign,0,0.55,0.77,0.1,0.39,0xeaa936,0,1)
        }
        frame.box(0,0,2.84,4.9,0.17,0.19,color)
        return frame
    }
}
