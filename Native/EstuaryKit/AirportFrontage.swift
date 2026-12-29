import Foundation
import simd

extension Airfield {
    /// The luggage hall stays at street level. Transverse vaults follow
    /// the public doors, while linear skylights follow the gate galleries.
    func checkInRoof(_ t: AirportPlan.Terminal, number:Int) {
        let center = Point(t.x,418)
        let span = t.width, h = t.height
        box(center,0.2,span,h,97,glass,0,40)
        for level in [0.0,0.47,0.94] {
            box(center,0.2+h*level,span+2,1.4,99,metal)
        }
        box(center,h,span+4,1.2,100,roof)
        let ring = plan.family.isRing
        if plan.family == .crescent || plan.family == .regional {
            // A broad, low roof widens above the central baggage hall.
            for k in -3...3 {
                let length = span+4-Double(abs(k))*8
                let lift = 13-Double(abs(k))*3
                let p = center + Point(0,Double(k)*14)
                box(p,h+1.2,length,lift,14,glass,0,2)
                part("barrel",p,h+1.2+lift,length,3,14,white)
                for i in -4...4 {
                    box(p+Point(Double(i)*length/10,0),h+lift+4.1,length/12,0.24,4,0x477384)
                }
            }
        } else {
            let count = max(4,Int(span/(ring ? 38:47)))
            let pitch = span/Double(count)
            for i in 0..<count {
                let p = Point(t.left+(Double(i)+0.5)*pitch,418)
                let t = (Double(i)+0.5)/Double(count)
                let lift = ring ? 4+8*sin(.pi*t) : (i%3==1 ? 10.0:6)
                let depth = (ring ? 96+34*sin(.pi*t):104)
                part("barrel",p-Point(0,(depth-100)/2),h+1.1,depth,lift,pitch-0.32,white,.pi/2)
                box(p,h+lift+1,ring ? 7:12,0.5,73,0x43697c)
            }
        }
        // Use the approach end of the roof for the hall number, leaving
        // the continuous spine and the station bridge unobstructed.
        let sign = t.x < 0 ? -1.0:1
        let p = center + Point(sign*(span/2-36),0)
        let high = h+(plan.family == .crescent || plan.family == .regional ? 17.5:11.7)
        box(p,h+1,42,high-h-1,45,glass)
        box(p,high,44,0.85,47,t.accent)
        mark(String(number),at:p,angle:0,level:high+1.1)
    }

    /// Integral lounges and clerestories distinguish pier ends without
    /// moving the nose stops or reducing the space available to aircraft.
    func finger(_ pier: AirportPlan.Pier, local:Bool) {
        let p = Point(pier.x,(pier.tip+377)/2), length = 377-pier.tip
        box(p,0.2,48,14,length,glass,0,40)
        for y in [1.0,6.8,13.6] { box(p,y,50,1.15,length+2,metal) }
        let cap = abs(pier.x)>400 || local
        let roofWidth = cap ? 51.0:55.0
        part("barrel",p,14.7,length+3,5.8,roofWidth,white,.pi/2)
        box(p,20.35,12,0.5,length-15,0x4e7885)
        for i in 1...pier.sideGates {
            let q = Point(p.x,pier.tip+Double(i)*61-26)
            box(q,20.85,13,0.3,1.25,metal)
        }
        let lounge = Point(p.x,pier.tip+32)
        if cap {
            part("drum",lounge,14.7,60,7,60,glass,0,2)
            part("drum",lounge,21.7,65,1.5,65,white)
            part("drum",lounge,23.2,45,1,45,0x477486)
            part("drum",lounge,24.2,30,0.9,30,white)
        } else {
            box(lounge,14.7,56,6.5,53,glass,0,2)
            part("barrel",lounge,21.2,68,6,60,white)
            box(lounge,26.9,59,0.8,11,0x4c7384)
        }
    }

    /// Rounded turnbacks leave room for short-stay vehicles. Keep coach
    /// bays clear of the lifts serving the railway and hotel bridges.
    func passengerDrive() -> [Point] {
        let half = min(577,layout.frontage/2+36)
        let turn = plan.family.isRing ? 51.0:40
        let path = circuit(-half,half,494,598,turn)
        for (a,b) in zip(path,path.dropFirst()) {
            let v = simd_normalize(b-a)*1.6
            line(a-v,b+v,25,0xb7b6ac,0.22)
            line(a-v,b+v,20,asphalt,0.25)
            line(a,b,0.5,white,0.31,1)
        }
        let end = half-60
        let bridge = AirportInterchange.bridgeOffset(plan)
        let bays = Int((end-28)/46)
        pad(Point(0,546),end*2,78,0x727878,0.23)
        pad(Point(0,546),end*2,25,0xc4bfb0,0.26)
        for s in [-1.0,1] {
            let p = Point(end*s,546)
            part("drum",p,0.22,69,0.08,74,0xbcbcb0)
            part("drum",p,0.30,59,0.12,64,0x71884a)
            for j in -1...1 {
                part("elm",p+Point(13*s,Double(j)*14),0.42,10,11,10,0x4f7237)
            }
            // The lift pad must reach across the footpath, even on the
            // smallest loop where it sits inside the head of the island.
            pad(Point(bridge*s,546),24,20,0xc4bfb0,0.45)
        }
        for j in -bays...bays {
            let x = Double(j)*46
            if abs(abs(x)-bridge)<25 { continue }
            if j.isMultiple(of:4) {
                pad(Point(x,546),38,18,0x768d52,0.29)
                for k in -1...1 {
                    part("crown",Point(x+Double(k)*12,546),0.31,9,10,9,0x436a42,0,9)
                }
            } else {
                part("barrel",Point(x,546),4.75,42,2.6,16,white)
                box(Point(x,546),0.27,4,4.5,6,glass)
            }
            for s in [-1.0,1] {
                line(Point(x+15*s,546+12*s),Point(x+22*s,546+38*s),0.72,white,0.33,1)
                if j%3 == (s>0 ? 1 : -1) {
                    part("coach",Point(x,546+s*25),0.27,2.7,3.2,12,liveries[abs(j)%7],0.26,0,1)
                }
            }
        }
        for t in layout.terminals {
            for sign in [-1.0,1] {
                let x = t.x+sign*t.width*0.26
                for i in -3...3 { pad(Point(x+Double(i)*1.7,494),0.91,19.5,white,0.33,0,6,1) }
            }
        }
        return circuit(-half+4,half-4,498,594,turn-4)
    }
}
