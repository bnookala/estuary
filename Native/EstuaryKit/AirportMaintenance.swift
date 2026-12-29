import Foundation
import simd

extension Airfield {
    /// On the crossing fields the west edge belongs to aircraft. Place the
    /// maintenance ramps on the east, with the public service road *behind*
    /// the hangars. Keep the two ends of that road off the aircraft taxi lanes.
    func eastMaintenance() {
        let count = layout.hangars
        let pitch = 564.0 / Double(max(1,count-1))
        pad(Point(1710,-170),1100,430,slab,0.18)
        for j in 0..<25 {
            let x = 1182 + Double(j)*44
            line(Point(x,-383),Point(x,-173),0.34,0x737979,0.23,1)
        }
        for j in 0..<5 {
            let z = -366.0 + Double(j)*44
            line(Point(1160,z),Point(2259,z),0.34,0x737979,0.23,1)
        }
        // Enter the widebody gate row at the first hangar and leave via
        // the western feeder. Pushbacks face the same way as arrivals.
        let entry=Point(1610,-485)
        pavement([entry,Point(1170,-485)],36,oneWay:true)
        pavement([entry,Point(2280,-485)],36)
        pavement([Point(1610,-650),entry],36)
        pavement(arc(Point(1532,-650),Point(1610,-650),Point(1610,-572)),36)
        pavement(arc(Point(1610,-563),entry,Point(1532,-485)),36,oneWay:true)
        pavement([Point(2070,-650),Point(2070,-485)],36)
        pavement(arc(Point(1992,-650),Point(2070,-650),Point(2070,-572)),36)
        for side in [-1.0,1] {
            pavement(arc(Point(2070,-559),Point(2070,-485),Point(2070+side*84,-485)),36)
        }
        for i in 0..<count {
            let x = 1610.0 + Double(i)*pitch
            let broad = i == 0 || (i == count-1 && count == 4)
            maintenanceHangar(at:x,large:broad,accent:i%2==0 ? 0x426c7b:0xa26138)
            // Compact the workshops eastward, leaving the first 360 m
            // for the dedicated passenger apron. Keep the two spurs separate.
            pavement([Point(x,-485),Point(x,-366)])
            for side in [-1.0,1] {
                pavement(arc(Point(x+side*70,-485),Point(x,-485),Point(x,-413)))
                let offset = side * (broad ? 53 : 42)
                line(Point(x+offset,-339),Point(x+offset,-178),1.15,white,0.32)
                line(Point(x+offset,-339),Point(x+offset*0.8,-317),1.1,0xbf6041,0.32)
                let pole = Point(x+side*92,-206)
                box(pole,0,1,25,1,metal)
                box(pole,25,9,1.45,2,white)
                for k in 0..<3 {
                    part("van",Point(x+side*72,-226-Double(k)*11),0.26,2.7,2.9,6.1,
                         k == 0 ? 0xc08540 : white,0,0,1)
                }
            }
            line(Point(x,-375),Point(x,-177),1.65,yellow,0.39)
            line(Point(x-14,-216),Point(x+14,-216),1.45,white,0.4)
            if i != Int(plan.seed%UInt32(count)) {
                let scale = broad ? 1.63:1.16
                plane(Point(x,-216-18.85*scale),.pi/2,scale)
            }
        }
        rescueStation()
        let road = [Point(1192,22),Point(2490,22),Point(2490,770),Point(1930,770)]
        for (a,b) in zip(road,road.dropFirst()) {
            line(a,b,14,asphalt,0.27)
            line(a,b,0.55,white,0.31,1)
        }
        // Controlled airside gate on the perimeter road.
        box(Point(2479,627),0,7,4.2,18,glass,0,40)
        box(Point(2487,627),5.3,27,0.8,19,roof)
        for x in [2475.0,2499] {
            box(Point(x,627),0,0.76,5.3,1,metal)
        }
        tankFarm()
        freightTransfer()
    }

    private func maintenanceHangar(at x:Double,large:Bool,accent:Int) {
        let width = large ? 180.0 : 146
        let h = large ? 27.0 : 22
        let centre = Point(x,-109)
        box(centre,0.2,width,h,109,metal,0,13)
        part("barrel",centre,h+0.2,width+2,11,112,roof)
        for j in -2...2 {
            let offset = Double(j)*17
            let top = h+11*sqrt(1-pow(offset/56,2))
            box(centre+Point(0,offset),top-0.8,width*0.78,1.35,3.8,0x6b929c)
        }
        // Recessed door and two sliding leaves below the box truss.
        box(Point(x,-164),0.22,width-19,h-3,3,0x333e45)
        box(Point(x,-165),h-3,width+2,3,9,accent)
        for side in [-1.0,1] {
            let door = x + side*(width/2-21)
            box(Point(door,-166),0.2,28,h-3,2,0xa6aaae)
            box(Point(door,-167),h-9,27,3,0.35,glass)
        }
        // Tool shops and loading bays open onto the service road.
        box(Point(x,-39),0.2,width-12,10,31,0x70808b,0,40)
        box(Point(x,-39),10.2,width-10,0.85,33,roof)
        line(Point(x,-23),Point(x,22),12,asphalt,0.26)
        for i in -2...2 {
            box(Point(x+Double(i)*18,-23),0.2,8,6.6,1,0x656a6e)
        }
    }

    private func rescueStation() {
        let p = Point(2372,-100)
        pad(p,208,244,slab,0.19)
        line(Point(2372,-196),Point(2372,-485),15,asphalt,0.26)
        line(Point(2372,-485),Point(2275,-485),15,asphalt,0.26)
        box(p,0.2,149,11,65,0xb84734,0,13)
        box(p,11.2,151,1.2,68,roof)
        box(p+Point(54,0),12.4,34,7,35,glass,0,40)
        box(p+Point(54,0),19.4,36,1.4,37,white)
        for i in -2...2 {
            let door = p + Point(Double(i)*25,-33)
            box(door,0.2,15,8,1,0x727a7d)
            line(door,door-Point(0,48),0.85,yellow,0.32)
            if i%2 == 0 {
                let engine = door-Point(0,24)
                part("coach",engine,0.34,3.2,3.6,11.9,0xd6bd37)
                box(engine,3.95,0.72,0.5,7,white)
            }
        }
    }

    private func tankFarm() {
        pad(Point(2300,1058),308,459,0x848983,0.16)
        // Two containment cells with a separate central fire lane.
        for side in [-1.0,1] {
            let x = 2300 + side*71
            for edge in [-1.0,1] {
                box(Point(x+edge*53,1058),0.2,1.6,1.85,400,0xa5a79c)
                box(Point(x,1058+edge*200),0.2,108,1.85,1.6,0xa5a79c)
            }
            for i in 0..<4 {
                let p = Point(x,911+Double(i)*98)
                let size = Double(54+bits(17))
                part("drum",p,0.19,size,17,size,0x9eabba)
                part("drum",p,17.19,size+1,1.5,size+1,white)
                part("drum",p,18.69,size-7,0.93,size-7,metal)
                box(p+Point(-side*size/2,0),0.2,1.6,19,1.2,white)
                box(p+Point(-side*21,0),1.1,46,1,1,0xdbb256)
            }
        }
        for x in [2160.0,2300,2440] {
            line(Point(x,770),Point(x,1310),12,asphalt,0.26)
        }
        line(Point(2160,1310),Point(2440,1310),12,asphalt,0.26)
    }

    private func freightTransfer() {
        // The feeder reaches both sides of the cargo campus without sending
        // a semitrailer through the hotel district or over the runway fence.
        let (_,junction,_,freightEnd) = approachLayout
        let start = Point(freightEnd+75,junction)
        // Turn inland before reaching the angled east seawall.
        let bend = plan.family.branchExtension > 0 ? 970.0 : 1250
        let link = [start,Point(bend,start.y),Point(1500,1452),Point(2300,1452),Point(2300,1310)]
        for (a,b) in zip(link,link.dropFirst()) {
            let v = simd_normalize(b-a)
            line(a-v,b+v,17,asphalt,0.26)
            line(a,b,0.5,white,0.3,1)
        }
        for (i,x) in [1876.0,2202].enumerated() {
            pad(Point(x,1611),296,261,slab,0.17)
            let depth = i == 0 ? 117.0 : 146
            let z = 1584 + depth/2
            box(Point(x,z),0.19,258,12,depth,metal,0,13)
            box(Point(x,z),12.19,262,1.1,depth+4,roof)
            box(Point(x,1582),10,261,2.2,8,i == 0 ? 0x40768b:0xab6a36)
            for side in [-1.0,1] {
                line(Point(x+side*114,1452),Point(x+side*114,1510),13,asphalt,0.26)
            }
            for j in -6...6 {
                let u = x+Double(j)*18
                box(Point(u,z),13.29,4,0.7,depth-14,0x82a5aa)
                box(Point(u,1583),0.19,6.4,7,2,0x636b73)
                line(Point(u+8,1580),Point(u+8,1540),0.62,white,0.28,1)
                if bits(3) == 0 {
                    box(Point(u,1572),1.2,2.55,3,14,white)
                    part("van",Point(u,1562),0.19,2.65,3.55,5,0x476584,.pi,0,1)
                }
            }
        }
    }
}
