import Foundation
import simd

extension Airfield {
    /// The ring's inner elevation faces a vehicle court. Parking wings
    /// radiate from a sunlit pedestrian core. Covered walks cross above
    /// the one-way loop, independent of the kerbside drop-off traffic.
    func rotundaCourt() {
        let c = Point(0,-90)
        let sides = 112
        let step = 2*Double.pi/Double(sides)
        func q(_ angle:Double,_ inset:Double = 0) -> Point {
            c+Point(sin(angle)*(475-inset),-cos(angle)*(224-inset))
        }
        part("drum",c,0.225,1034,0.16,524,0xb8b5a4)
        part("drum",c,0.39,880,0.19,378,0x849959,0,4)
        for i in 0..<sides {
            let a = Double(i)*step
            let p = q(a), next = q(a+step)
            let v = simd_normalize(next-p)
            line(p-v,next+v,28,asphalt,0.46)
            for d in [-11.0,0,11] {
                let end = d == 0 ? 0.53:1
                line(q(a,d),q(a+step*end,d),d == 0 ? 0.53:0.9,d == 11 ? yellow:white,0.51,1)
            }
            if i%4 == 1 {
                part(i%12 == 1 ? "coach":"saloon",q(a,-5),0.49,i%12==1 ? 2.7:2,
                     i%12==1 ? 3.3:1.58,i%12==1 ? 12:4.8,liveries[i%7],atan2(-v.x,v.y))
            }
            if i%2 == 1 {
                part("fanpalm",q(a,-26),0.42,8,12,8,0x527947,a,9,1)
                if i%14>2 && i%14<12 {
                    part("elm",q(a,31),0.53,12,14,12,0x4f7841,a,9,1)
                }
            }
        }
        // Two cut-and-cover ramp mouths under the south concourse.
        for side in [-1.0,1] {
            let p = c + Point(side*210,232)
            line(p,c+Point(side*247,191),18,asphalt,0.47)
            box(p,0.39,31,7.4,25,metal)
            box(p+Point(0,-12.6),0.45,21,6.1,0.45,0x19232a)
            box(p,7.7,34,1.25,27,roof)
            box(p+Point(0,-13),6.6,22,0.95,0.5,0x27766b)
        }
        // Eight decks on radial bearings. Their widths shrink close to
        // the minor axis, keeping a view through to the planted wedges.
        for i in 0..<8 {
            let a = Double(i)*Double.pi/4
            let ray = Point(sin(a)*414,-cos(a)*161)
            let out = simd_normalize(ray), v = Point(-out.y,out.x)
            let yaw = atan2(out.y,out.x)
            let start = abs(out.x)>0.8 ? 145.0:105.0
            let length = simd_length(ray)-start-6
            let mid = c+out*(start+length/2)
            let tint = i%2 == 0 ? 0x366783:0x337b76
            box(mid,0.58,length,12.2,48,0x455558,yaw)
            for j in 1...4 {
                box(mid,0.58+Double(j)*3.1,length+3,0.68,51,0xddd9cf,yaw)
            }
            box(mid,13.68,length+1,0.2,48,0x7e807f,yaw)
            let n = Int((length-8)/5.6)
            for side in [-1.0,1] {
                box(mid+v*(side*24.4),13.65,length+2,1.15,0.75,metal,yaw)
                for j in 0..<n {
                    let p = mid + out*((Double(j)-Double(n-1)/2)*5.6) + v*(side*16)
                    if bits(10)>2 {
                        part("saloon",p,13.9,2,1.6,4.8,bits(4)==0 ? white:liveries[bits(7)],yaw,0,1)
                    }
                    line(p+out*2.7-v*3,p+out*2.7+v*3,0.31,white,13.92,1)
                }
            }
            let join = c+out*((start+74)/2)
            box(join,1,start-70,17,22,glass,yaw,2)
            box(join,18,start-69,1.4,25,tint,yaw)
            let end = c+ray-out*6
            let drive = c+out/simd_length(out/Point(475,224))
            line(end,drive,14,asphalt,0.61)
            line(end,drive,0.4,yellow,0.65)
            box(end,0.59,1.1,4,16,0x222e32,yaw)
            box(end+out*5,4.65,11.2,0.9,19,tint,yaw)
            for side in [-1.0,1] {
                let p = end+out*5+v*(side*8)
                box(p,0.58,1,4.1,1,white,yaw)
                part("crown",p+v*(side*10),0.58,11,10,11,0x52773e,yaw,9,1)
            }
            let reach = 1/simd_length(out/Point(524,267))
            let span = reach-88
            let bridge = c+out*(90+span/2)
            box(bridge,14,span,4.8,10,glass,yaw,2)
            box(bridge,18.7,span+1,0.65,12,roof,yaw)
            box(bridge,19.35,span-4,0.4,5,tint,yaw)
            let foot = c+out*(simd_length(ray)-17)
            box(foot,0.5,12,18.4,12,glass,yaw,2)
        }
        part("drum",c,0.52,176,18,176,glass,0,2)
        for j in 1...4 { part("drum",c,Double(j)*4.4,182,1.35,182,roof) }
        part("drum",c,18.9,128,6,128,glass,0,2)
        part("drum",c,24.9,132,1.7,132,white)
        part("drum",c,26.6,89,2,89,0x317e8b)
        for j in 0..<16 {
            let a = Double(j)*Double.pi/8
            let d = Point(cos(a),sin(a))
            box(c+d*23,28.6,45,0.75,1.5,white,a)
        }
    }
}
