import Foundation

extension SiteModel {
    /// The front drive splits before arrivals. Ambulances turn towards
    /// the emergency tower, visitors pass the lobby to reach parking.
    static func hospital(width w:Double,depth d:Double,seed:UInt32,lowRise:Bool = false,
                         streetFloors:Int = 0) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let stone = seed & 1 == 0 ? 0xe3e1d2:0xd6d0bf
        let steel = 0x476b78, white = 0xf8f4e7, orange = 0xd75727
        let front = -d/2, left = -w/2+3
        let lot = max(14,min(56,w*0.34-8)), right = w/2-7-lot
        let arrival = front+min(28,0.35*d+2)
        let back = d/2-3, run = back-arrival
        let ward = min(29,0.55*(right-left)), emergency = left+ward/2
        // A neighbourhood hospital keeps its clinical footprint, but
        // the ward steps down and parking stays at street level.
        let proposed = lowRise ? 12.2+Double(seed%2)*3.3:17+Double(seed%3)*3.5+(w>108 ? 10.5:0)
        // Allow two clinical storeys above the street. A regional ward
        // still needs four floors even among single-storey homes.
        let limit = 4.4+3.7*Double(max(3,streetFloors+1))
        let height = streetFloors>0 ? min(proposed,limit):proposed
        let drive = front+6, visitor = w/2-3-lot/2
        let asphalt = 0x606566

        // Preserve the full emergency bay and helicopter deck, then step
        // the long rear elevation down toward adjoining gardens.
        let terrace = streetFloors>0 && streetFloors<=5 && run>=ward+14
        let head = terrace ? ward+2:run
        site.box(emergency,terrace ? arrival+head/2:(arrival+back)/2,0,ward,height,head,stone,40)
        if terrace {
            let tail = run-head, z = back-tail/2
            let lower = height-(height>=19 ? 7.4:3.7)
            site.box(emergency,z,0,ward,lower,tail,stone,40)
            site.box(emergency,z,lower,ward-1,0.18,tail-1,0xb9b4a8)
            site.box(emergency,z,lower+0.18,ward-4,0.24,tail-4,0x779259)
            site.box(emergency,z,lower+0.42,2.6,0.08,tail-4,0xdecfaf)
        }
        let clinic = right-left-ward-9, center = right-clinic/2
        let labs = min(run-3,24+run*0.3)
        let labRoof = lowRise ? 8.3:11.2
        let residential = streetFloors>0 && (lowRise || streetFloors<=3)
        if streetFloors>0 {
            site.outpatients(at:center,front:arrival,width:clinic,depth:labs,roof:labRoof,
                             stone:stone,residential:residential)
        } else {
            site.box(center,arrival+labs/2,0,clinic,labRoof,labs,stone,19)
            // Keep the entire emergency wing and helicopter approach clear.
            site.append(.roof(width:clinic,depth:labs,seed:seed,form:seed & 1 == 0 ? .solar:.garden,
                              color:0xd8d1b8,limit:1.1),at:center,arrival+labs/2,y:labRoof)
        }
        site.box(left+ward+4.5,arrival+labs/2,0,9,lowRise ? 7.5:8.3,labs-3,steel,2)
        if run-labs>=17 {
            let extensionDepth = run-labs-5
            let annex = residential ? labRoof:lowRise ? 11.2:14.8
            site.box(center,back-extensionDepth/2,0,clinic,annex,extensionDepth,stone,40)
            site.box(center,labs+arrival+2.5,4,5,3.4,5,steel,2)
        }
        // Ambulance bays have a high protective canopy and a direct lift
        // to the circular landing deck. Keep the cross drive unobstructed.
        site.plate((emergency+visitor)/2,drive,visitor-emergency+8,6,asphalt)
        site.plate(0,front+1.5,6,3,asphalt)
        site.plate(emergency,(drive+3+arrival)/2,16,arrival-drive-3,asphalt)
        site.box(emergency,arrival-2.6,4.3,17,0.65,5.2,orange)
        for sign in [-1.0,1] {
            site.box(emergency+sign*7.5,arrival-4.7,0,0.46,4.3,0.46,steel,0,1)
            let x = emergency+sign*3.5
            site.part("van",x,arrival-6.3,0.08,2.32,2.65,5.67,white,0,1)
            site.box(x,arrival-7.8,2.68,1.84,0.18,0.48,0x3088bf,0,1)
        }
        let lobby = left+ward+4.5
        site.plate(lobby,(arrival+drive+3)/2,6,arrival-drive-3,0xe3d2ae,52)
        site.box(lobby,arrival-1,3.6,10,0.43,5,steel)
        site.box(lobby,arrival+1,0,6,3.6,1,0x37505a,0,1)
        let z = arrival+ward/2
        site.part("drum",emergency,z,height,21,0.75,21,white)
        site.part("drum",emergency,z,height+0.75,19.6,0.08,19.6,0x357578)
        for sign in [-1.0,1] {
            site.box(emergency+sign*3,z,height+0.83,1.9,0.06,10,white)
        }
        site.box(emergency,z,height+0.83,4.1,0.06,1.9,white)
        // A tall parking deck would undo the transition to the houses.
        let parking:Self = {
            if !lowRise && lot>=38 && d>=60 {
                let garage = Self.garage(width:lot,depth:min(d-15,60),seed:seed)
                if streetFloors==0 || garage.parts.allSatisfy({ $0.y+$0.height<=height }) {
                    return garage
                }
            }
            return Self.parking(width:lot,depth:min(d-15,48),seed:seed)
        }()
        let depth = parking.depth
        site.plate(visitor,drive+4.5,6,3,asphalt)
        site.append(parking,at:visitor,drive+6+depth/2)
        // Walk from the site entrance alongside the vehicle lane, cross
        // the arrivals road, then follow the shaded path to the lobby
        // or the edge of the parking area. Leave the ambulance apron open.
        let path = 0xe3d2ae, gate = 4.3, walk = drive+4.5
        let start = min(lobby-3,gate-1), end = right+2.75
        site.plate(gate,front+1.5,2,3,path,52,0.1)
        for i in 0..<6 {
            site.plate(gate,drive-2.5+Double(i),2.3,0.52,white,6,0.12)
        }
        site.plate((start+end)/2,walk,end-start,2.6,path,52,0.1)
        site.plate(end,(walk+arrival)/2,2.5,arrival-walk,path,52,0.1)
        site.plate((lobby+end)/2,arrival-1.4,end-lobby,2.6,path,52,0.11)
        // Small courts between the walks and along the residential
        // edges screen both the ambulance bays and the car park.
        func garden(_ x0:Double,_ x1:Double,_ z0:Double,_ z1:Double) {
            let a = x1-x0, b = z1-z0
            guard min(a,b)>3.5 else { return }
            site.plate((x0+x1)/2,(z0+z1)/2,a,b,0x82975e,4,0.12)
            let n = max(1,min(8,Int(max(a,b)/8)))
            let diameter = min(6.6,min(a,b)-0.4)
            for i in 0..<n {
                let t = (Double(i)+0.5)/Double(n)
                let x = x0+a*(a>b ? t:0.5), z = z0+b*(a>b ? 0.5:t)
                site.part("crown",x,z,0.12,diameter,diameter*1.32,diameter,
                          i%2==0 ? 0x557845:0x66884b,9)
            }
        }
        garden(lobby+5.4,right,walk+1.8,arrival-3.3)
        garden(-w/2+0.6,emergency-9.1,front+0.6,arrival-0.6)
        garden(right+0.6,w/2-0.6,drive+6+depth+0.8,d/2-0.6)
        if right-lobby>18 {
            site.part("bench",lobby+9,walk+1,0.1,2.7,1,0.78,0x825d41,0,1)
        }
        return site
    }

    /// The spine on the left connects the entrance to the wards. Allow
    /// the outer rooms to face a quiet garden on deep, wide sites.
    private mutating func outpatients(at x:Double,front:Double,width w:Double,depth d:Double,
                                      roof:Double,stone:Int,residential:Bool) {
        let z = front+d/2, trim = 0xd5cebb, glass = 0x577b85
        let masonry = [0xb17c63,0xb19d81,0xc59978,0xa68b70][Int((seed>>4)&3)]
        if w>=31 && d>=29 {
            let wing = min(18,w*0.33), hall = min(12,d*0.32)
            let across = w-2*wing, length = d-2*hall
            let offset = (w-wing)/2
            box(x-offset,z,0,wing,roof,d,stone,19)
            let lower = residential ? roof-3.7:roof
            box(x+offset,z,0,wing,lower,d,masonry,19)
            box(x+offset,z,lower,wing-1,0.22,d-1,trim)
            box(x+offset,z,lower+0.22,wing-3,0.27,d-3,0x718852)
            // The glazed waiting room looks onto the court. The rear
            // passage stays on the centreline of the annex skybridge.
            box(x,front+hall/2,0,across,roof-0.6,hall,glass,2)
            box(x,front+d-hall/2,0,across,roof,hall,stone,19)
            plate(x,z,across-2.8,length-2.8,0x80975a,4,0.10)
            plate(x,z,across,1.8,0xd2c7af,52,0.14)
            let crown = min(6.6,across-3,length/2-2.5)
            for sign in [-1.0,1] {
                part("crown",x+sign*0.14*across,z+sign*length/4,0.12,crown,crown*1.24,crown,0x537341,9)
            }
        } else {
            // A narrow clinic borrows light from the parking side.
            // Keep the top storey inland of the public garden.
            let setback = w>=15 ? min(residential ? 7:4,w*0.33):0
            let base = roof-3.7
            box(x,z,0,w,base,d,stone,19)
            box(x-setback/2,z,base,w-setback,3.7,d,residential ? masonry:stone,19)
            if setback>0 {
                let ledge = x+(w-setback)/2
                box(ledge,z,base,setback,0.2,d,trim)
                box(ledge,z,base+0.2,setback-1.6,0.34,d-3,0x748c56)
            }
            let span = min(8,w-setback-3), run = min(11,d*0.38)
            box(x-setback/2,z,roof,span,0.43,run,trim)
            box(x-setback/2,z,roof+0.43,span-1,0.34,run-1,glass)
        }
    }
}
