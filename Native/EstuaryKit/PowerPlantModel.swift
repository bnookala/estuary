import Foundation

extension SiteModel {
    static func powerPlant(width w:Double, depth d:Double, seed:UInt32) -> Self {
        var plant = Self(width:w,depth:d,seed:seed)
        let front = -d/2
        // Both generation types feed the same transformer yard. Keep a
        // clear T from the gate to the service faces of the equipment.
        plant.plate(0,front+8,7,16,0x656866)
        plant.plate(0,front+19,w-4,6,0x656866)
        plant.plate(-w/4,front+9,w/2-10,12,0x918d81)
        for sign in [-1.0,1] {
            let x = -w/4+sign*(w/4-7)
            plant.box(x,front+6,0,0.52,8,0.52,0x494f50)
        }
        plant.box(-w/4,front+6,7.8,w/2-13,0.6,0.64,0x636966)
        let bays = min(5,Int((w/2-10)/10))
        for i in 0..<bays {
            let x = -w/4+(Double(i)-Double(bays-1)/2)*9.6
            plant.box(x,front+10,0,6.5,3.6,5.8,0x52605c)
            for tap in [-1.85,0,1.85] {
                plant.part("drum",x+tap,front+9,3.6,0.66,2.7,0.66,0xd2c7ae,0,1)
            }
        }
        let solar = seed%3 == 0
        let office = min(w/2-10,30)
        plant.box(6+office/2,front+9,0,office,6.8,10,0xb8b8ad,19)
        plant.part("chiller",6+office/2,front+9,6.8,5,1.5,3.8,0x687473,0,1)
        let generation = solar ? Self.solarArray(width:w-8,depth:d-26,seed:seed)
                               : Self.thermalWorks(width:w-8,depth:d-26,seed:seed)
        plant.append(generation,at:0,9)
        return plant
    }

    private static func solarArray(width w:Double,depth d:Double,seed:UInt32) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let count = min(12,Int(d/6)), pitch = d/Double(count)
        let blue = seed & 4 == 0 ? 0x294665:0x35435b
        site.plate(0,0,w,d,0x80885a,4)
        for row in 0..<count {
            let z = (Double(row)+0.5)*pitch-d/2
            // A central maintenance lane separates the two banks.
            for sign in [-1.0,1] {
                let x = sign*(w/4+1.5)
                site.box(x,z,0,w/2-9,1.56,0.47,0x69716d,0,1)
                site.box(x,z,1.5,w/2-5,0.21,4.6,blue,rise:-1.67)
                site.box(x,z,1.71,w/2-5,0.06,0.14,0x93acb0,0,1)
            }
        }
        return site
    }

    private static func thermalWorks(width w:Double,depth d:Double,seed:UInt32) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let roof = seed & 8 == 0 ? 0x667d82:0x985748
        let hall = min(w*0.49,76), h = min(25,d*0.32+7)
        let x = -w/4
        site.box(x,-d*0.17,0,hall,h,d*0.60,0xb7ab94,13)
        site.part("sawtooth",x,-d*0.17,h,hall,3.2,d*0.60,roof,3)
        let stacks = min(3,Int(hall/20))
        let top = 36+Double(seed%17)+Double(stacks)*7
        for i in 0..<stacks {
            let sx = x+hall*((Double(i)+0.5)/Double(stacks)-0.5)
            site.box(sx,d*0.22,0,7.8,6.5,d*0.22,0x857e70)
            site.part("drum",sx,d*0.32,0,4.8,top,4.8,0xd9d4c6)
            for y in [top-12,top-4] {
                site.part("drum",sx,d*0.32,y,4.93,4.01,4.93,0xb74732)
            }
            site.part("drum",sx,d*0.32,top,3.85,0.03,3.85,0x383c3c)
        }
        // A row of fan cells and a separate pair of storage tanks.
        let count = min(5,Int(w*0.4/8)), diameter = min(15,d*0.33,w*0.18)
        let cell = min(12,w*0.4/Double(count),d*0.38)
        for i in 0..<count {
            let cx = w/4+(Double(i)-Double(count-1)/2)*cell
            site.box(cx,-d*0.25,0,cell,7,cell,0x84918e)
            site.part("drum",cx,-d*0.25,7,cell*0.91,1.15,cell*0.91,0xccccbd)
            site.part("drum",cx,-d*0.25,8.15,cell*0.77,0.1,cell*0.77,0x373e41)
        }
        for sign in [-1.0,1] {
            site.part("cistern",w/4+sign*diameter*0.63,d*0.24,0,diameter,10,diameter,0xd6d2bd)
        }
        return site
    }
}
