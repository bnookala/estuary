import Foundation

extension SiteModel {
    static func busDepot(width:Double,depth:Double,seed:UInt32) -> Self {
        motorPool(width:width,depth:depth,seed:seed,buses:true)
    }

    static func taxiDepot(width:Double,depth:Double,seed:UInt32) -> Self {
        motorPool(width:width,depth:depth,seed:seed,buses:false)
    }

    /// Dispatch and fuelling flank the gate. The first full-width aisle
    /// stays free so returning vehicles can turn into the maintenance bays.
    private static func motorPool(width w:Double,depth d:Double,seed:UInt32,buses:Bool) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let fleet = buses ? [0xc34e36,0x247786,0x3267a2][Int(seed%3)]:0xf2b621
        let steel = 0x405262, ivory = 0xe6e0cb
        let front = -d/2, rear = d/2-1.5, side = seed & 4 == 0 ? 1.0:-1.0
        let run = buses ? 15.0:8.0, pitch = buses ? 5.6:3.9
        let doors = min(buses ? 7:5,Int(w*0.37/pitch))
        let hall = Double(doors)*pitch, eave = buses ? 6.7:4.2
        let x = side*((w-hall)/2-2), z = rear-run/2
        site.plate(0,0,w-2,d,0x626566)
        site.box(x,z,0,hall,eave,run,0xc6bba1,13)
        let cover: RoofForm = buses ? (seed & 1 == 0 ? .sawtooth:.barrel):.monitor
        let sheet = [0x497575,0x95503c,0x4a6478][Int((seed>>4)%3)]
        site.append(.roof(width:hall,depth:run,seed:seed,form:cover,color:sheet,limit:2.45),at:x,z,y:eave)
        // Each shop door opens onto a concrete service pad. The bay
        // markings stop short of the transverse turning aisle.
        let apron = buses ? 8.0:4.6
        let edgeZ = rear-run-apron/2
        site.plate(x,edgeZ,hall,apron,0xa19e92,52,0.10)
        for i in 0...doors {
            let jamb = x+Double(i)*pitch-hall/2
            site.part("surface",jamb,edgeZ,0.135,0.16,1,apron-0.4,0xedc75e,0,1)
        }
        for i in 0..<doors {
            let door = x+(Double(i)+0.5)*pitch-hall/2
            site.box(door,rear-run-0.09,0,pitch-0.7,eave-1,0.2,steel)
            site.box(door,rear-run-0.21,eave-1,pitch-0.7,0.55,0.25,fleet)
        }

        let office = min(w/2-8,buses ? 22:14)
        let dispatch = side*(6+office/2), h = buses ? 7.7:5.9
        site.box(dispatch,front+run/2+1,0,office,h,run-1,0xbec5bd,40)
        site.box(dispatch,front+run/2+1,h,office+0.5,0.55,run-0.5,fleet)
        site.box(side*5.2,front+run/2,3.2,2.2,0.3,5.3,steel)
        site.box(dispatch,front+run/2,h+0.55,0.22,7,0.22,steel,0,1)
        let pump = -side*min(w*0.28,23), canopy = buses ? 5.1:3.5
        site.box(pump,front+run/2+1,canopy,run+1,0.53,run,ivory)
        site.box(pump,front+1,canopy,run+1,0.59,0.23,fleet)
        for sign in [-1.0,1] {
            let stop = front+run/2+1+sign*run*0.28
            site.box(pump,stop,0,0.42,canopy,0.42,steel)
            site.box(pump,stop,0,1.15,1.84,1.3,fleet,0,1)
        }

        // Power the workshop from either the dispatch roof or the
        // fuelling canopy. The office mast sits in the central aisle.
        if seed & 128 == 0 {
            let roof = Self.roof(width:office-1,depth:run-2,seed:seed,
                                 form:.solar,color:0xbec2bb,limit:0.82)
            site.append(roof,at:dispatch,front+run/2+1,y:h+0.55)
        } else {
            let roof = Self.roof(width:run,depth:run-1,seed:seed,
                                 form:.solar,color:0xcacbc2,limit:0.82)
            site.append(roof,at:pump,front+run/2+1,y:canopy+0.53)
        }
        // The measured driveway is 6.1 m across. A flat crossing joins
        // the dispatch walk to the inner pump lane past the side aisles.
        let crossing = front+max(8.12,run*0.57)
        let end = crossing+1.2
        site.plate(side*5,front+(end-front)/2,2,end-front,0xc3bca7,52,0.13)
        site.plate(0,front+(run+1)/2,8,run+1,0x50565a,6,0.09)
        let pumpEdge = abs(pump)-(run+1)/2
        site.plate(-side*(4+pumpEdge)/2,crossing,pumpEdge-4,2.4,0xc3bca7,52,0.13)
        for i in -4...4 {
            site.part("surface",Double(i)*0.9,crossing,0.15,0.48,1,2.2,ivory,0,1)
        }
        site.part("surface",side*1.96,crossing-1.85,0.16,3.2,1,0.28,ivory,0,1)
        site.part("surface",0,crossing+2.5,0.16,0.17,1,2.3,0xe3bb54,0,1)
        let padWidth = run+1
        site.plate(pump,front+run/2+1,padWidth,run+1,0x9f9d94,52,0.1)
        // A planted strip screens the pump island from its neighbour.
        // Reserve the first six metres for access to a shared side lot.
        let margin = w/2-abs(pump)-padWidth/2-1.5
        if margin>5 {
            let offset = -side*(w/2-1.5-margin/2)
            let length = run-4.5
            let mid = front+6.5+length/2
            site.plate(offset,mid,margin-0.6,length,0x71834a,4,0.13)
            for sign in [-1.0,1.0] {
                let diameter = min(4.6,margin-1.1,length*0.44)
                site.part("crown",offset,mid+sign*length/4,0.1,
                          diameter,diameter*1.45,diameter,0x536f41,9,1)
            }
        }

        // Use the same fleet colour across the yard. Preserve the turning
        // radius by adding another parking row only on a deep enough lot.
        let interval = buses ? 4.2:2.85, length = buses ? 12.8:5.4
        let separation = length+(buses ? 14:8)
        let rows = 1+Int((d-(buses ? 45:28))/separation)
        let available = w-hall-8
        let count = Int(available/interval)
        let start = -side*(w/2-3)
        let occupancy = min(0.82,48/Double(rows*count))
        var rng = CitySurvey.Random(state:seed)
        for row in 0..<rows {
            let line = rear-length/2-Double(row)*separation
            let span = Double(count)*interval
            let mid = start+side*span/2
            site.plate(mid,line,span+0.34,length+0.3,0x484f54,6,0.08)
            site.part("surface",mid,line-length/2,0.12,span,1,0.16,ivory,0,1)
            for i in 0...count {
                let edge = start+side*Double(i)*interval
                site.part("surface",edge,line,0.1,0.14,1,length,ivory,0,1)
                guard i<count, i==0 || rng.draw()<occupancy else { continue }
                let spot = edge+side*interval/2
                site.part(buses ? "coach":"saloon",spot,line,0.11,buses ? 2.64:1.94,
                          buses ? 3.16:1.53,buses ? 11.8:4.65,fleet,0,1,.pi)
                if !buses { site.box(spot,line,1.62,1.13,0.28,0.46,ivory,0,1) }
            }
        }

        // The lane between the office and repair hall can take an open
        // vehicle wash once there is turning space beyond both portals.
        if d >= (buses ? 80:52) {
            let bay = side*(w/2-6.7)
            let h = buses ? 5.1:3.5
            site.plate(bay,0,8,run+5,0x859498,6,0.11)
            for sign in [-1.0,1] {
                site.box(bay+sign*3.2,0,0,0.4,h,run,0x6e979d,40)
                for z in [-run/2,run/2] {
                    site.box(bay+sign*3.2,z,0,0.5,h,0.5,steel)
                    site.part("drum",bay+sign*2.1,z*0.58,0.2,0.92,h-0.5,0.92,fleet,0,1)
                }
            }
            site.box(bay,0,h,7.4,0.45,run+1,ivory)
            site.box(bay,0,h+0.45,3.8,0.15,run-1,0x6e979d)
        }
        return site
    }
}
