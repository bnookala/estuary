import Foundation
import simd

extension SiteModel {
    static func tennis(width:Double,depth:Double,seed:UInt32) -> Self {
        courts(width:width,depth:depth,seed:seed,tennis:true)
    }

    static func basketball(width:Double,depth:Double,seed:UInt32) -> Self {
        courts(width:width,depth:depth,seed:seed,tennis:false)
    }

    // Keep each playing rectangle and run-off at a fixed scale. A larger
    // allotment buys more courts, not wider lines or taller nets.
    private static func courts(width:Double,depth:Double,seed:UInt32,tennis:Bool) -> Self {
        var site = Self(width:width,depth:depth,seed:seed)
        let run = tennis ? 36.0:32.0
        let nx = min(2,Int(width/run)), nz = min(tennis ? 4:2,Int(depth/18))
        let paint = tennis ? (seed%3==0 ? 0xac5739:0x38729b):(seed%3==0 ? 0x688679:0xb7784c)
        let steel = 0x364952, white = 0xf9f3ea
        for i in 0..<nx {
            for j in 0..<nz {
                let x = (Double(i)+0.5-Double(nx)/2)*run
                let z = (Double(j)+0.5-Double(nz)/2)*18
                site.plate(x,z,run-0.1,17.9,paint,tennis ? 48:49)
                if tennis {
                    site.box(x,z,0.08,0.08,0.96,12.8,0x394844,0,1)
                    site.box(x,z,1.04,0.10,0.08,12.8,white,0,1)
                    for end in [-1.0,1.0] {
                        site.box(x+end*(run/2-0.14),z,3.15,0.10,0.1,17.9,steel,0,1)
                        for post in [-8.8,0,8.8] {
                            site.box(x+end*(run/2-0.14),z+post,0,0.13,3.2,0.13,steel,0,1)
                        }
                    }
                } else {
                    for end in [-1.0,1.0] {
                        site.box(x+end*14.8,z,0,0.24,3.42,0.24,steel,0,1)
                        site.box(x+end*13.8,z,3.24,2,0.15,0.23,steel,0,1)
                        site.box(x+end*12.8,z,2.95,0.15,1.08,1.8,white,0,1)
                        site.part("drum",x+end*12.42,z,3.07,0.55,0.09,0.55,0xf87e32,0,1)
                    }
                }
            }
        }
        return site
    }

    static func football(width:Double,depth:Double,seed:UInt32) -> Self {
        var site = Self(width:width,depth:depth,seed:seed)
        let w = min(105,width-0.5), d = min(68,depth-0.5)
        site.plate(0,0,w,d,seed%2==0 ? 0x458653:0x508747,46)
        for end in [-1.0,1.0] {
            let x = end*(w/2-0.16)
            for z in [-3.66,3.66] {
                site.box(x,z,0.06,0.16,2.44,0.16,0xf7f4dc,0,1)
            }
            site.box(x,0,2.5,0.16,0.15,7.48,0xf7f4dc,0,1)
            if width-w>=4 && depth-d>=3 {
                for side in [-1.0,1.0] {
                    site.floodlight(end*(w/2+0.6),side*(d/2+1),height:14)
                }
            }
        }
        return site
    }

    private mutating func floodlight(_ x:Double,_ z:Double,height:Double) {
        box(x,z,0,0.38,height,0.38,0x69716e,0,1)
        box(x,z,height,2.5,1.2,0.48,0xe9ece0,72,1)
    }

    static func baseball(width:Double,depth:Double,seed:UInt32) -> Self {
        var site = Self(width:width,depth:depth,seed:seed)
        let span = min(width,depth)-6
        let home = -0.38*span, radius = 0.65*span, front = -depth/2
        let green = seed%2==0 ? 0x245445:0x2a4753
        site.plate(0,0,span,span,0x548744,61)
        // The fence follows the same arc as the shader's warning track.
        // Its two endpoints are the foul poles.
        let step = Double.pi/24
        for i in -6..<6 {
            let angle = (Double(i)+0.5)*step
            let r = radius*cos(step/2)
            site.box(r*sin(angle),home+r*cos(angle),0,2*radius*sin(step/2)+0.06,
                     2.3,0.22,green,0,0,-angle)
        }
        for side in [-1.0,1.0] {
            let pole = radius/sqrt(2)
            site.box(side*pole,home+pole,0,0.21,10,0.21,0xffc128)
            site.floodlight(side*span*0.36,span*0.23,height:18)
            // Open-front shelters parallel to the first and third base lines.
            let roof = min(14,0.17*span), yaw = side*Double.pi/4
            let x = side*0.194*span, z = home+0.088*span
            site.box(x,z,2.52,roof,0.25,3.2,green,0,0,yaw)
            site.box(x+side,z-1,0,roof,2.52,0.24,0xb5a78b,0,0,yaw)
            site.box(x,z,0.42,roof-1,0.23,0.55,0xceae7b,0,1,yaw)

            // Small diamonds have one bank of bleachers. A longer foul
            // line admits a visiting section and shade on the home side.
            let homeSide = (seed & 16 == 0) == (side>0)
            guard span>=60, homeSide || span>=82 else { continue }
            let length = min(26,span*(homeSide ? 0.20:0.15))
            let standDepth = min(8.6,span*(homeSide ? 0.086:0.064))
            let stand = Self.grandstand(width:length,depth:standDepth,
                                        seed:homeSide ? seed & ~UInt32(4):seed | 4)
            // Measure along the foul line, then away from the diamond.
            // The front row sits outside the dugout with a clear aisle.
            func point(_ along:Double,_ out:Double) -> Point {
                Point(side*(along+out)/sqrt(2),home+(along-out)/sqrt(2))
            }
            let row = span*0.138, mid = span*0.355
            let seats = point(mid,row+standDepth/2)
            site.append(stand,at:seats.x,seats.y,y:0.06,yaw:yaw + .pi)
            let entry = span*0.14, end = mid+length/2
            let gate = point(entry,row-0.95), path = point((entry+end)/2,row-0.95)
            site.plate(path.x,path.y,end-entry,1.9,0xcebfa3,52,0.105,yaw)
            site.plate(gate.x,(gate.y+front)/2,1.9,gate.y-front,
                       0xcebfa3,52,0.12)
        }
        let back = home-0.077*span
        for post in [-1.0,0,1.0] {
            site.box(post*span*0.094,back,0,0.2,6,0.2,green,0,1)
        }
        site.box(0,back,5.9,span*0.19,0.14,0.15,green,0,1)
        site.box(0,back,0,span*0.19,0.95,0.24,green)
        return site
    }
}
