import Foundation

extension SiteModel {
    /// The vehicle entrance is opposite the residence side. Both the
    /// site survey and the model use the same position in local metres.
    static func campusDrive(width w:Double,seed:UInt32) -> Double? {
        let spare = w/2-min(w*0.25,33)-min(16,w*0.14)-5
        guard spare>=18 else { return nil }
        return (seed & 8 == 0 ? -1.0:1.0)*(w/2-2-spare/2)
    }

    /// A walk from the clock gate crosses the lawn to the library. The
    /// teaching and residential ranges face each other across this axis.
    static func university(width w:Double,depth d:Double,seed:UInt32,parkingAccess:Bool = true) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let brick = [0xa5654d,0xb39877,0x9d5540,0xab8367][Int(seed%4)]
        let stone = 0xe5d7bb, slate = seed & 1 == 0 ? 0x487568:0x485964
        let paving = 0xcab694, front = -d/2
        let inner = min(w*0.25,33), wing = min(16,w*0.14)
        let libraryDepth = min(34,d*0.36)
        let rear = d/2-2-libraryDepth
        let library = Self.library(width:2*inner-6,depth:libraryDepth,seed:seed)
        site.append(library,at:0,rear+libraryDepth/2)
        let gate = front+6, cross = (gate+rear)/2
        site.plate(0,(front+rear)/2,5,rear-front,paving,52)
        for z in [gate,cross,rear-1.4] {
            site.plate(0,z,2*inner,2.8,paving,52,0.08)
        }
        let dorm = seed & 8 == 0 ? 1.0:-1.0
        for side in [-1.0,1] {
            let x = side*(inner+wing/2)
            let housing = side==dorm
            let upper = housing ? 13.4+3.3*Double((seed>>4)%3):10.4
            let length = d-12, center = 2.0
            let n = d>=88 ? 3:2
            let bay = length/Double(n)
            site.plate(side*(inner-1.6),center,3.2,length+4,paving,52)
            site.box(x,center,0,wing-5,6.8,length,0x486477,2)
            for i in 0..<n {
                let z = center+bay*(Double(i)-Double(n-1)/2)
                let run = bay-3.4
                site.box(x,z,0,wing,upper,run,housing ? brick:stone,housing ? 19:1)
                site.box(x,z,upper,wing+0.4,0.42,run+0.4,stone)
                if housing || seed & 1 == 0 {
                    site.part("hip",x,z,upper+0.42,run+0.6,3.4,wing+0.6,slate,3,0,.pi/2)
                } else {
                    site.box(x,z,upper+0.42,wing*0.42,1.3,run*0.75,slate,40)
                }
                site.box(side*(inner-0.85),z,3.3,2,0.48,5.4,slate)
            }
            for z in [(gate+cross)/2,(cross+rear-1.4)/2] {
                for offset in [0.33,0.69] {
                    site.part("crown",side*inner*offset,z,0,6.8,9.4,6.8,0x527137,9)
                }
            }
            // Extend the entrance walk around the ends of the ranges to
            // reach courts and visitor parking when the site is wide enough.
            let spare = w/2-inner-wing-5
            guard spare>=18 else { continue }
            let outer = side*(w/2-2-spare/2)
            site.plate(outer/2,front+1.4,abs(outer),2.6,paving,52,0.10)
            if housing {
                site.plate(outer,(front-18)/2,2.6,-front-18,paving,52,0.12)
                let rows = min(2,Int(spare/18))
                let courts = Self.tennis(width:36,depth:18*Double(rows),seed:seed)
                site.append(courts,at:outer,0,yaw:.pi/2)
            } else if parkingAccess {
                // Continue the walk to a crossing over the six-metre drive.
                // Start the marked bays beyond the pedestrian approach.
                site.plate(outer,front+3,6,6,0x555959,6,0.06)
                site.plate(outer,front+1.4,6,2.6,paving,52,0.12)
                let parking = Self.parking(width:spare,depth:min(34,d*0.4),seed:seed)
                site.append(parking,at:outer,front+6+parking.depth/2)
            } else {
                site.plate(outer,front+d*0.32,2.6,d*0.64,paving,52,0.12)
                site.plate(outer,front+d*0.64,spare*0.77,3,paving,52,0.12)
                for sign in [-1.0,1] {
                    for n in 1...4 {
                        site.part("crown",outer+sign*5,front+d*0.13*Double(n),0,6.8,9,6.8,0x597c42,9)
                    }
                }
            }
        }
        // A pair of piers leaves the full five-metre entrance open.
        for sign in [-1.0,1] {
            site.box(sign*3.45,gate,0,1.9,5,7,stone)
            site.box(sign*9.2,gate,0,9.6,5.4,5.6,brick,1)
            site.part("hip",sign*9.2,gate,5.4,9.6,2,6,slate,3)
        }
        site.box(0,gate,5,8.8,14,7,brick,1)
        site.box(0,gate,19,9.4,0.78,7.6,stone)
        site.box(0,gate,19.78,7.6,6.3,6.7,brick)
        for sign in [-1.0,1] {
            let z = gate+sign*3.4
            site.box(0,z,20.9,4.1,4.1,0.14,stone)
            site.box(0.54,z+sign*0.1,22.85,1.28,0.22,0.12,slate,0,1)
            site.box(0,z+sign*0.1,22.96,0.22,1.63,0.12,slate,0,1)
        }
        site.box(0,gate,26.08,8.4,0.57,7.5,stone)
        site.part("pyramid",0,gate,26.65,8.4,7.7,7.5,slate,3)
        return site
    }
}
