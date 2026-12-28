import Foundation

extension SiteModel {
    /// The local X axis spans the surveyed banks. Y zero is the water
    /// surface, with the outfall on the +Z side of the low-head barrage.
    static func dam(width w:Double,depth d:Double,seed:UInt32) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let stone = seed & 1 == 0 ? 0xb4aea0:0xa5a59c
        let steel = 0x455c63, red = 0xb34e32
        let side = seed & 2 == 0 ? -1.0:1.0
        let hall = w<68 ? 0:min(38,w*0.24)
        let shoulder = min(12,w*0.13)
        let length = w-2*shoulder-hall
        let bays = max(2,Int((length/13).rounded()))
        let pitch = length/Double(bays)
        let start = -(length+side*hall)/2

        // A continuous sill anchors the gate piers and both abutments.
        site.box(0,-2,-18,w,18.6,9,stone)
        for sign in [-1.0,1] {
            let x = sign*(w-shoulder)/2
            site.box(x,-1,-18,shoulder,23,d*0.76,stone)
            site.box(x,3.2,5,shoulder-1,1.1,0.56,steel,0,1)
        }
        site.box(0,-4,5,w,0.82,4.8,stone)
        for z in [-6.24,-1.76] { site.box(0,z,5.82,w,0.91,0.25,steel,0,1) }

        let spill = d/2-4
        let lip = 1.0+spill/2
        for i in 0...bays {
            let pier = start+Double(i)*pitch
            site.box(pier,-1,-1,1.7,6,11,stone)
            site.box(pier,0,5,1.7,3.2,2.7,stone)
            if i==bays { break }
            let x = pier+pitch/2, span = pitch-1.7
            let open = (UInt32(i) &+ seed)%3 != 0
            site.box(x,0,open ? 2.6:0.6,span,4.2,1.1,steel)
            site.box(x,0,7.65,span,0.53,1.85,red)
            site.box(x,0,8.18,2.7,1.13,1.6,steel,0,1)
            // Sloping aprons terminate at the tailwater. Only raised
            // sluices carry a sheet of water over the exposed concrete.
            site.box(x,lip,0,span,1.05,spill,stone,rise:-2)
            if open {
                site.box(x,lip,1.05,span-0.48,0.24,spill,0x65a9ac,62,rise:-2)
                site.plate(x,spill+2,span-0.48,2.1,0xd2e9e6,62,0.3)
            }
        }

        if hall>0 {
            let x = side*(w/2-shoulder-hall/2)
            site.box(x,4,-18,hall,21.2,15,stone)
            site.box(x,5,3.2,hall-2,8.2,11,0xbcaf92,1)
            site.part("gable",x,5,11.4,hall-1,2.3,12,steel,3)
            let count = Int(hall/7)
            let step = (hall-2)/Double(count)
            for i in 0..<count {
                let q = x+step*(Double(i)+0.5-Double(count)/2)
                site.box(q,11.6,-1,step-1.3,3.3,0.32,0x34494d)
            }
        }
        return site
    }
}
