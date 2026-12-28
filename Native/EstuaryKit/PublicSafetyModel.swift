import Foundation

extension SiteModel {
    /// Shallow planted islands leave sightlines across an emergency exit.
    /// Keep the street end clear for the six-metre cross drive on larger sites.
    private mutating func stationBed(_ x:Double, from start:Double, to end:Double, width w:Double) {
        let d = end-start
        guard w>=2.2, d>=1.4 else { return }
        let z = (start+end)/2
        box(x,z,0,w,0.16,d,0xbeb6a4)
        box(x,z,0.15,w-0.32,0.09,d-0.32,0x799555,4)
        let count = max(1,Int(w/5))
        let pitch = (w-0.6)/Double(count)
        for i in 0..<count {
            let offset = pitch*(Double(i)+0.5-Double(count)/2)
            let dark = (seed &+ UInt32(i)) & 1 == 0
            box(x+offset,end-0.63,0.22,pitch*0.77,dark ? 0.44:0.33,0.67,
                dark ? 0x4f723e:0x618548,0,1)
        }
    }

    /// A clear run to the road dictates the apparatus hall's position.
    /// Wider plots gain truck bays before expanding the crew quarters.
    static func fire(width w:Double,depth d:Double,seed:UInt32) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let brick = seed & 1 == 0 ? 0x9f5141:0xaf7456
        let red = 0xb33226, steel = 0x43535a
        let roof = [0x395e72,0x447264,0x8a4d3e,0x873d34][Int((seed>>4)%4)]
        let bays = min(6,Int((w-20)/5.2))
        let hall = Double(bays)*5.2, side = hall/2
        let run = min(19,d*0.49), apron = min(24,d*0.43)
        let front = apron-d/2, z = front+run/2
        site.plate(0,-d/2+apron/2,hall+1,apron,0x717477)
        site.box(0,z,0,hall,6.1,run,brick,13)
        // Keep the individual skylights for halls with a level deck.
        let forms: [RoofForm?] = [nil,.monitor,.barrel,.sawtooth]
        let style = forms[Int((seed>>1)%4)]
        if let style {
            site.append(.roof(width:hall,depth:run,seed:seed,form:style,
                              color:roof,limit:2.35),at:0,z,y:6.1)
        } else {
            site.box(0,z,6.1,hall,0.52,run,steel)
        }
        for i in 0..<bays {
            let x = (Double(i)+0.5)*5.2-side
            site.box(x,front-0.06,0,4.3,4.8,0.13,red)
            site.box(x,front-0.14,2.25,4.06,0.69,0.08,steel,0,1)
            if style == nil { site.box(x,z,6.62,1.42,0.28,run*0.63,0x8eabab) }
            site.part("surface",x-2.5,front-4.5,0.1,0.13,1,9,0xead69c,0,1)
        }
        // A ladder engine on the apron, facing the exit.
        let truck = bays%2==0 ? 2.6:0.0
        site.part("van",truck,front-5,0.09,2.62,3.12,8.3,red,0,1,.pi)
        site.box(truck,front-4.6,3.2,1.0,0.29,7.7,0xddd9c9,0,1)
        let quarters = min(16,(w-hall)/2-1)
        let x = side+quarters/2
        site.box(x,z,0,quarters,7.6,run-3,brick,19)
        site.append(.roof(width:quarters,depth:run-3,seed:seed,form:seed & 8 == 0 ? .hip:.solar,
                          color:roof,limit:2.15),at:x,z,y:7.6)
        site.box(x,front+0.3,3,5.2,0.39,2.6,red)
        site.plate(x,front-1,3.4,5,0xccbdab)
        // Carry the crew entrance past the end of the planted beds.
        // Hold a service lane along the tower side for rear parking.
        let start = -d/2+6.4, end = front-3.5
        if end-start>=1.4 {
            site.plate(x,(start+end)/2,2.2,end-start,0xccbdab)
            let inner = side+2, outer = w/2-2
            let left = x-1.85, right = x+1.85
            site.stationBed((inner+left)/2,from:start,to:end,width:left-inner)
            site.stationBed((outer+right)/2,from:start,to:end,width:outer-right)
            let lane = w/2-6.5
            site.stationBed(-(inner+lane)/2,from:start,to:front-1.8,width:lane-inner)
        }
        let tower = 16+Double(seed%5)
        site.box(-side-2.6,z+2,0,5.2,tower,5.2,brick,1)
        site.box(-side-2.6,z+2,tower,5.9,0.64,5.9,0xe0d4ba)
        site.part("hip",-side-2.6,z+2,tower+0.64,5.9,1.75,5.9,red,3)
        let spare = d-apron-run-2
        if spare>=11 && w-hall>=26 {
            let lot = Self.parking(width:min(w-6,54),depth:min(spare,32),seed:seed)
            site.append(lot,at:0,d/2-1-lot.depth/2)
        }
        return site
    }

    /// The public vestibule and patrol entrance share a forecourt.
    /// The wall returns stop at the width of the central parking aisle.
    static func police(width w:Double,depth d:Double,seed:UInt32) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let blue = 0x2d5077, stone = seed & 2 == 0 ? 0xb7af9a:0xcebfaf
        let side = seed & 1 == 0 ? 1.0:-1.0
        let lot = Self.parking(width:min(w*0.38,54),depth:min(d-12,43),seed:seed)
        let gate = side*(4+lot.width/2), front = -d/2+9
        let z = front+lot.depth/2
        site.append(lot,at:gate,z)
        site.plate(gate/2,front-4.5,abs(gate)+6,9,0x686e71)
        let wall = 0x797d78
        for sign in [-1.0,1] {
            site.box(gate+sign*(lot.width/2+0.15),z,0,0.3,2.1,lot.depth,wall)
            let run = (lot.width-6)/2
            site.box(gate+sign*(3+run/2),front,0,run,2.1,0.3,wall)
        }
        site.box(gate,z+lot.depth/2,0,lot.width+0.6,2.1,0.3,wall)
        site.box(gate,front,0.96,5.9,0.22,0.2,0xe6c680,0,1)
        let span = min(44,w/2+1), length = min(30,d-11)
        let x = side*(2.5-span/2)
        let h = 7.7+Double(seed%3)*3.4
        site.box(x,front+length/2,0,span,h,length,stone,19)
        site.box(x,front-0.24,h-1,span,0.94,0.5,blue)
        site.box(0,front-1.1,0,5.6,6.1,2.3,0x527280,2)
        site.box(0,front-2.7,3.3,6.6,0.42,3.6,blue)
        site.plate(0,front-5.65,4,6.7,0xd2c3a8,52,0.1)
        // A public seat between low beds faces the street. Mirror the
        // whole waiting area with the office wing, away from the patrol gate.
        let first = 5.0, last = span-4
        if last-first>=10 {
            let seat = first+(last-first)*0.38
            let a = seat-2, b = seat+2
            site.stationBed(-side*(first+a)/2,from:front-2.7,to:front-0.8,width:a-first)
            site.stationBed(-side*(b+last)/2,from:front-2.7,to:front-0.8,width:last-b)
            site.part("bench",-side*seat,front-1.72,0.04,2.6,1,0.83,0x825d41,0,1,.pi)
        }
        // Keep the mast on a separate level service deck behind the
        // public wing, clear of both the ridge and the panel arrays.
        let cover = [0x39577b,0x376775,0x52756b,0x724d43][Int((seed>>5)%4)]
        let forms: [RoofForm] = [.monitor,.solar,.hip,.mansard]
        site.append(.roof(width:span,depth:length/2,seed:seed,form:forms[Int((seed>>2)%4)],
                          color:cover,limit:2.5),at:x,front+length/4,y:h)
        site.box(x,front+length*0.75,h,span,0.31,length/2,0xb3aa96)
        site.box(x,front+length*0.68,h+0.31,6.5,2.1,5,cover)
        site.box(x,front+length*0.68,h+2.41,0.34,9,0.34,0x575b5e)
        return site
    }
}
