import Foundation

extension SiteModel {
    static func pool(width w:Double,depth d:Double,seed:UInt32) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let deck = seed & 1 == 0 ? 0xd5c4a3:0xc2b59f
        let water = seed & 2 == 0 ? 0x299cba:0x31abba
        let shade = seed & 4 == 0 ? 0xe38a49:0x3b7286
        func basin(_ x:Double,_ z:Double,_ length:Double,_ span:Double) {
            site.plate(x,z,length+0.56,span+0.56,0xf2ebd7,6,0.11)
            site.plate(x,z,length,span,water,62,0.16)
        }
        if w<18 || d<11 {
            // Leave a broad sun terrace at one end when the garden permits.
            let side = seed & 8 == 0 ? 1.0:-1.0
            let terrace = w>=9 && d>=5 ? 2.0:0
            site.box(0,0,0,w,0.07,d,deck)
            basin(-side*terrace/2,0,w-1.6-terrace,d-1.6)
            if terrace>0 {
                let x = side*(w/2-1.25)
                site.part("parasol",x,-1,0.07,2.2,2.35,2.2,shade,0,1)
                site.box(x,1,0.07,1.95,0.32,0.76,0xf2e8d2,0,2)
            }
            site.levelOnFirstPart()
            return site
        }

        // Fixed lap lengths and 2.5 m lanes. Reserve the entry side for
        // changing rooms only once there is room for four lanes and a deck.
        let length = w>=56 ? 50.0:w>=31 ? 25.0:12.5
        let wing = d>=25 ? 9.0:0
        let lanes = min(10,Int((d-wing-6)/2.5))
        let span = Double(lanes)*2.5, z = wing/2
        let apron = min(w,length+10)
        site.box(0,z,0,apron,0.07,span+6,deck)
        basin(0,z,length,span)
        for i in 0..<lanes {
            let lane = z-span/2+2.5*Double(i)+1.25
            site.part("surface",0,lane,0.19,length-3,1,0.22,0x21658b,0,1)
            site.box(-length/2-0.52,lane,0.07,0.7,0.64,0.7,0xf4f0df,0,1)
            if i>0 {
                let rope = i==1 || i==lanes-1 ? 0xd55135:0xf7d75a
                site.box(0,lane-1.25,0.17,length,0.1,0.13,rope,0,1)
            }
        }
        let seats = max(2,Int(length/6))
        for i in 0..<seats {
            let x = (Double(i)-Double(seats-1)/2)*6
            let edge = z+span/2+1.65
            site.part("parasol",x,edge,0.07,2.5,2.6,2.5,shade,0,1)
            site.part("bench",x+2,edge,0.07,2,1,0.86,0x815945,0,1,.pi)
        }
        site.levelOnFirstPart()
        let entry = z-span/2-3
        let approach = entry+d/2
        if approach>0.01 {
            site.plate(0,entry-approach/2,3,approach,deck,52)
        }
        if w>=apron+20 && d>=34 {
            for side in [-1.0,1] {
                let x = side*(apron/2+5)
                for row in [-1.0,0,1] {
                    site.part("crown",x,row*11,0,8,10,8,0x557e45,9)
                }
            }
        }
        if wing>0 {
            let run = min(15,(apron-5)/2)
            for side in [-1.0,1.0] {
                let x = side*(run/2+2)
                site.box(x,entry-4,0,run,3.4,7,0xeee0c1,12)
                site.part("hip",x,entry-4,3.4,run+0.6,1.6,7.7,shade,3)
            }
            site.box(0,entry-4,3,4,0.24,5,0xeee0c1)
        }
        return site
    }
}
