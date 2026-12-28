import Foundation

extension SiteModel {
    /// One service lane feeds the loading doors and the spare power
    /// modules. A wider parcel can take a second independent machine hall.
    static func dataCenter(width w:Double,depth d:Double,seed:UInt32) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let front = -d/2, dark = 0x394851, drive = 0x626766
        let side = seed & 1 == 0 ? -1.0:1.0
        let trim = [0x327483,0x506783,0xc3773a][Int((seed>>1)%3)]
        let height = 9.4+Double((seed>>4)%3)*2.1
        let halls = w>=106 ? 2:1
        let pitch = (w-5)/Double(halls)
        let span = pitch-7, length = d-24
        for i in 0..<halls {
            let x = (Double(i)+0.5-Double(halls)/2)*pitch
            site.append(machineHall(width:span,depth:length,seed:seed,
                                    height:height,trim:trim),at:x,8)
        }
        if halls==2 { site.plate(0,8,6,length,drive) }
        site.plate(0,front+6,8,12,drive)
        site.plate(0,front+16,w-6,8,drive)
        let run = w/2-12
        let x = side*(6+run/2)
        site.plate(x,front+6.5,run,9,0x94958b)
        // Two transformers sit beside a bank of standby generators.
        let units = min(8,Int(run/4.2)), step = run/Double(units)
        for i in 0..<units {
            let px = x+side*((Double(i)+0.5)*step-run/2)
            if i<2 {
                site.box(px,front+6,0,3.3,3.3,5.1,0x546763)
                for k in [-1.3,0,1.3] {
                    site.part("drum",px,front+6+k,3.3,0.52,1.67,0.52,0xe0e1d7,0,1)
                }
            } else {
                site.box(px,front+6.5,0,3.2,3,7.8,0xcab995)
                site.box(px,front+8,3,2.5,0.27,3,dark)
                site.part("drum",px,front+4,3,0.62,1.7,0.62,dark,0,1)
            }
        }
        // Visitor bays and a glazed security booth face the entry barrier.
        site.plate(-side*(w/4+2),front+6,w/2-14,8,0x6f7474,53)
        for i in 0..<min(4,Int((w/2-14)/5.4)) {
            let offset = w/2-5-1.35-5.4*Double(i)
            site.part("van",-side*offset,front+4.6,0.09,2.15,2.4,4.92,0xe8e5d9,0,1)
        }
        site.box(-side*6.4,front+5,0,4.3,3.5,4.5,dark,2)
        site.box(-side*6.4,front+5,3.5,5,0.42,5.2,trim)
        site.box(0,front+4,0.96,8.3,0.18,0.22,0xe3a442,0,1)
        for sign in [-1.0,1] {
            site.box(sign*(w/2-0.5),0,0,0.25,2.2,d-1,dark,0,1)
            site.box(sign*(w/4+2),front+0.5,0,w/2-5,2.2,0.25,dark,0,1)
        }
        site.box(0,d/2-0.5,0,w-1,2.2,0.25,dark,0,1)
        return site
    }

    private static func machineHall(width w:Double,depth d:Double,seed:UInt32,
                                    height h:Double,trim:Int) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let wall = seed & 8 == 0 ? 0xaaa9a4:0xc6caca
        let intake = 0x374852
        site.box(0,0.25,0,w-0.5,h,d-0.8,wall,13)
        site.box(0,0,h-0.3,w,0.7,d,0xe0ded0)
        site.box(0,0,h+0.4,w-1.6,0.13,d-1.6,0x858e91)
        site.box(0,-d/2+0.45,h-1.4,w-0.5,1.1,0.44,trim)
        site.box(0,-d/2+0.35,0,5,4.6,0.6,intake)
        let cells = min(6,Int(w/8)), spacing = (w-5)/Double(cells)
        let diameter = min(6,spacing-0.75)
        for sign in [-1.0,1] {
            let z = sign*min(12,d*0.23)
            site.box(0,z,h+0.53,w-5,1.6,diameter+0.55,0xc7c9bb)
            for i in 0..<cells {
                let x = (Double(i)+0.5-Double(cells)/2)*spacing
                site.part("drum",x,z,h+2.13,diameter,0.25,diameter,intake)
                site.part("drum",x,z,h+2.38,diameter*0.28,0.1,diameter*0.28,0xacb4b0,0,1)
            }
            let x = sign*(w/4+1.25)
            site.box(x,-d/2+0.48,1.5,w/2-6,4,0.4,intake)
            for y in [2.5,3.5,4.5] {
                site.box(x,-d/2+0.23,y,w/2-6,0.15,0.27,0x829397,0,1)
            }
        }
        return site
    }
}
