import Foundation

extension SiteModel {
    /// The vehicle entrance is opposite the residence side. Both the
    /// site survey and the model use the same position in local metres.
    static func campusDrive(width w:Double,seed:UInt32) -> Double? {
        let spare = w/2-min(w*0.25,33)-min(16,w*0.14)-5
        guard spare>=18 else { return nil }
        return (seed & 8 == 0 ? -1.0:1.0)*(w/2-2-spare/2)
    }

    /// A public walk from the street leads to the library. Short blocks
    /// can fit teaching space above the shops. On broader sites a gallery
    /// connects the upper floors of the two buildings across this walk.
    static func university(width w:Double,depth d:Double,seed:UInt32,
                           parkingAccess:Bool = true,streetFloors:Int = 0) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let brick = [0xa5654d,0xb39877,0x9d5540,0xab8367][Int(seed%4)]
        let stone = 0xe5d7bb
        let paving = 0xcab694, front = -d/2
        let inner = min(w*0.25,33), wing = min(16,w*0.14)
        let libraryDepth = min(34,d*0.36)
        let rear = d/2-2-libraryDepth
        let library = Self.library(width:2*inner-6,depth:libraryDepth,seed:seed)
        site.append(library,at:0,rear+libraryDepth/2)
        // The outer ranges follow the neighbouring cornice and step down
        // towards the library. Keep the clock gate on traditional sites.
        let contextual = streetFloors>0
        let storeys = min(7,max(2,streetFloors))
        let spare = w/2-inner-wing-5
        let short = d-libraryDepth<53
        // A court and visitor lot already occupy both street corners.
        // Keep a view into the quad where two new halls would close the
        // remaining frontage on a low mid-rise street. A single hall still
        // leaves a garden open, and taller neighbours support a full row.
        let paired = storeys>=4
        let busyCorners = spare>=18 && parkingAccess
        let retainGate = busyCorners && paired && storeys<5
        let street = !retainGate && ((short && storeys>=3) || (spare>=18 && paired))
        let metal = [0x486477,0x76534a,0x565d61,0x627366][Int((seed>>8)%4)]
        let slate = street ? metal:[0x3d586b,0x4a786e,0x90513f,0x396574][Int((seed>>2)%4)]
        let gate = front+6
        let first = street ? front+15.5:contextual ? gate+5.25:gate
        let cross = (first+rear)/2
        site.plate(0,(front+rear)/2,5,rear-front,paving,52)
        for z in [first,cross,rear-1.4] {
            site.plate(0,z,2*inner,2.8,paving,52,0.08)
        }
        let dorm = seed & 8 == 0 ? 1.0:-1.0
        for side in [-1.0,1] {
            let x = side*(inner+wing/2)
            let housing = side==dorm
            let original = housing ? 13.4+3.3*Double((seed>>4)%3):10.4
            // Dormitories share an attic profile along the quadrangle.
            // Teaching halls repeat a separate daylight or energy system.
            let teaching: [RoofForm] = [.solar,.monitor,.garden,.hip]
            let roof: RoofForm = housing ? (seed & 4 == 0 ? .hip:.mansard):teaching[Int((seed>>5)%4)]
            let length = d-12, center = 2.0
            let n = d>=88 ? 3:2
            let bay = length/Double(n)
            site.plate(side*(inner-1.6),center,3.2,length+4,paving,52)
            site.box(x,center,0,wing-5,6.8,length,0x486477,2)
            for i in 0..<n {
                let z = center+bay*(Double(i)-Double(n-1)/2)
                let run = bay-3.4
                let setback = i==n-1 && storeys>=4 ? 1:0
                let floors = storeys + (housing ? 1:0) - setback
                let upper = contextual ? 0.6+Double(floors)*3.3:original
                site.box(x,z,0,wing,upper,run,housing ? brick:stone,housing ? 19:1)
                site.box(x,z,upper,wing+0.4,0.42,run+0.4,stone)
                if contextual && floors>5 {
                    site.box(x,z,upper+0.42,wing*0.42,1.3,run*0.75,slate,40)
                } else {
                    site.append(.roof(width:wing+0.4,depth:run+0.4,seed:seed,form:roof,
                                      color:slate,limit:3.4),at:x,z,y:upper+0.42)
                }
                site.box(side*(inner-0.85),z,3.3,2,0.48,5.4,slate)
            }
            let courts = street && !housing ? [(cross+rear-1.4)/2]:[(first+cross)/2,(cross+rear-1.4)/2]
            for z in courts {
                for offset in [0.33,0.69] {
                    site.part("crown",side*inner*offset,z,0,6.8,9.4,6.8,0x527137,9)
                }
            }
            // Extend the entrance walk around the ends of the ranges to
            // reach courts and visitor parking when the site is wide enough.
            if contextual && spare<18 {
                // Small sites have room for a street-facing garden beside
                // the range. Enter from the public forecourt.
                let walk = inner+wing+2
                let end = d/2-7, start = front+1.4
                site.plate(side*walk/2,start,walk,2.2,paving,52,0.10)
                site.plate(side*walk,(start+end)/2,2.4,end-start,paving,52,0.12)
                let edge = w/2-0.75
                site.box(side*edge,center,0,0.72,1.18,length,0x526740)
                let width = edge-walk-2
                let size = min(width-0.4,streetFloors<=3 ? 7.8:5.6)
                let trees = max(2,Int(length/(size+3)))
                for j in 0..<trees {
                    let z = center+length*((Double(j)+0.5)/Double(trees)-0.5)
                    site.part("crown",side*(walk+1.4+width/2),z,0,size,1.42*size,size,
                              j%3==0 ? 0x527137:0x658549,9)
                }
                for j in 0..<n {
                    let z = center+bay*(Double(j)-Double(n-1)/2)
                    site.plate(side*(walk-1),z,2,3,paving,52,0.11)
                    site.box(side*(walk-1.85),z,0,0.42,3.2,2.55,0x435567,2)
                    site.box(side*(walk-1.1),z,3.2,1.8,0.36,3.6,slate)
                }
            }
            guard spare>=18 else { continue }
            let outer = side*(w/2-2-spare/2)
            site.plate(outer/2,front+1.4,abs(outer),contextual ? 2.2:2.6,paving,52,0.10)
            let gardenStart:Double
            if housing {
                gardenStart = 18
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
                gardenStart = front+6+parking.depth
            } else {
                gardenStart = front+d*0.64+1.5
                site.plate(outer,front+d*0.32,2.6,d*0.64,paving,52,0.12)
                site.plate(outer,front+d*0.64,spare*0.77,3,paving,52,0.12)
                for sign in [-1.0,1] {
                    for n in 1...4 {
                        site.part("crown",outer+sign*5,front+d*0.13*Double(n),0,6.8,9,6.8,0x597c42,9)
                    }
                }
            }
            // On larger plots the tennis court and the bays occupy the
            // frontage. Run a narrow path beside them to the rear garden.
            let garden = d/2-gardenStart
            if contextual && garden>=14 {
                let z = gardenStart+2.5
                let path = side*(inner+wing+1.6)
                let run = z-front-1.4
                site.plate(path,z-run/2,1.9,run,paving,52,0.12)
                site.plate((outer+path)/2,z,abs(outer-path)+1.9,2,paving,52,0.12)
                site.part("bench",outer,z+0.64,0.14,2.6,1,0.74,0x805a40,0,1,.pi)
                let rows = max(1,Int((garden-4)/10))
                let cols = max(2,Int(spare/10))
                for row in 0..<rows {
                    let depth = gardenStart+4+(garden-4)*(Double(row)+0.5)/Double(rows)
                    for col in 0..<cols {
                        let x = outer+spare*((Double(col)+0.5)/Double(cols)-0.5)
                        site.part("crown",x,depth,0,7,10,7,0x587940,9)
                    }
                }
            }
        }
        if street {
            // Keep the perimeter walk beside the ranges and the original
            // library axis. Entrances open directly onto the public walk.
            let span = inner-9
            let glass = 0x466171
            for side in [-1.0,1] {
                let x = side*(5+span/2)
                let housing = side==dorm
                if housing && !paired {
                    for offset in [-0.26,0.26] {
                        site.part("crown",x+span*offset,front+8,0,6.5,8.8,6.5,0x567442,9)
                    }
                    site.part("bench",x,first-1.1,0.09,3,1,0.8,0x805a40,0,1)
                    continue
                }
                let z = front+8.5, run = housing ? 9.0:10.5
                let edge = z-run/2
                let upper = 3.3*Double(min(4,storeys-(housing ? 2:1)))
                site.box(x,z,0,span,3.9,run,glass,2)
                site.box(x,z,3.9,span+0.25,0.34,run+0.25,stone)
                site.box(x,z,4.24,span,upper,run,housing ? brick:stone,19)
                site.box(x,z,4.24+upper,span+0.4,0.38,run+0.4,slate)
                site.box(x+side*span*0.24,z,4.62+upper,span*0.32,1.4,run*0.57,glass,40)
                let bays = Int(span/6)
                let width = span/Double(bays)
                for i in 0..<bays {
                    let door = x+width*(Double(i)+0.5-Double(bays)/2)
                    site.plate(door,(front+2.3+edge)/2,2.4,edge-front-2.3,paving,52,0.11)
                    site.box(door,edge-0.08,0,1.9,2.8,0.17,0x314354,0,1)
                    site.box(door,edge-0.64,3.02,width-0.45,0.36,1.4,housing ? 0xa24832:0xd4a15a,0,1)
                }
                if !housing {
                    // A shaded reading terrace off the public hall, with
                    // open sight lines along the central path.
                    let center = (first+cross)/2
                    site.plate(x,center,span,cross-first-2.6,paving,52,0.09)
                    for sign in [-1.0,1] {
                        let seat = x+sign*span*0.31
                        site.part("crown",seat,center,0.1,5.2,7.7,5.2,0x627b40,9)
                        site.part("bench",seat,center+2,0.1,2.6,1,0.74,0x805a40,0,1,.pi)
                    }
                }
            }
            if !short {
                site.box(0,front+8.5,5.2,10,0.45,5.2,stone)
                site.box(0,front+8.5,5.65,10,3.2,4.8,glass,2)
                site.box(0,front+8.5,8.85,10,0.45,5.4,slate)
            }
            return site
        }
        // A pair of piers leaves the full five-metre entrance open.
        for sign in [-1.0,1] {
            site.box(sign*3.45,gate,0,1.9,5,7,stone)
            site.box(sign*9.2,gate,0,9.6,5.4,5.6,brick,1)
            site.part("hip",sign*9.2,gate,5.4,9.6,2,6,slate,3)
        }
        // Move the clock, cornice and cap together. Preserve the clear
        // five-metre passage and avoid a tower looming over small houses.
        let lift = contextual ? Double(storeys-5)*2.2:0
        site.box(0,gate,5,8.8,14+lift,7,brick,1)
        site.box(0,gate,19+lift,9.4,0.78,7.6,stone)
        site.box(0,gate,19.78+lift,7.6,6.3,6.7,brick)
        for sign in [-1.0,1] {
            let z = gate+sign*3.4
            site.box(0,z,20.9+lift,4.1,4.1,0.14,stone)
            site.box(0.54,z+sign*0.1,22.85+lift,1.28,0.22,0.12,slate,0,1)
            site.box(0,z+sign*0.1,22.96+lift,0.22,1.63,0.12,slate,0,1)
        }
        site.box(0,gate,26.08+lift,8.4,0.57,7.5,stone)
        site.part("pyramid",0,gate,26.65+lift,8.4,7.7,7.5,slate,3)
        return site
    }
}
