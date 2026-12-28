import Foundation

extension SiteModel {
    /// The front drive splits before arrivals. Ambulances turn towards
    /// the emergency tower, visitors pass the lobby to reach parking.
    static func hospital(width w:Double,depth d:Double,seed:UInt32) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let stone = seed & 1 == 0 ? 0xe3e1d2:0xd6d0bf
        let steel = 0x476b78, white = 0xf8f4e7, orange = 0xd75727
        let front = -d/2, left = -w/2+3
        let lot = max(14,min(56,w*0.34-8)), right = w/2-7-lot
        let arrival = front+min(28,0.35*d+2)
        let back = d/2-3, run = back-arrival
        let ward = min(29,0.55*(right-left)), emergency = left+ward/2
        let height = 17+Double(seed%3)*3.5+(w>108 ? 10.5:0)
        let drive = front+6, visitor = w/2-3-lot/2
        let asphalt = 0x606566

        // Recessed glass link between inpatient and outpatient wings.
        site.box(emergency,(arrival+back)/2,0,ward,height,run,stone,40)
        let clinic = right-left-ward-9, center = right-clinic/2
        let labs = min(run-3,24+run*0.3)
        site.box(center,arrival+labs/2,0,clinic,11.2,labs,stone,19)
        // Keep the entire emergency wing and helicopter approach clear.
        site.append(.roof(width:clinic,depth:labs,seed:seed,form:seed & 1 == 0 ? .solar:.garden,
                          color:0xd8d1b8,limit:1.1),at:center,arrival+labs/2,y:11.2)
        site.box(left+ward+4.5,arrival+labs/2,0,9,8.3,labs-3,steel,2)
        if run-labs>=17 {
            let extensionDepth = run-labs-5
            site.box(center,back-extensionDepth/2,0,clinic,14.8,extensionDepth,stone,40)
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
        let garage = lot>=38 && d>=60
        let depth = min(d-15,garage ? 60:48)
        let parking = garage ? Self.garage(width:lot,depth:depth,seed:seed)
                             : Self.parking(width:lot,depth:depth,seed:seed)
        site.plate(visitor,drive+4.5,6,3,asphalt)
        site.append(parking,at:visitor,drive+6+depth/2)
        return site
    }
}
