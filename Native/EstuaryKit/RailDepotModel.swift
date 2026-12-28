import Foundation

extension SiteModel {
    /// A pair of open service roads. Fit between the running lines and
    /// switch ladders of an existing yard, or extend a metro's tail tracks.
    static func railDepot(length:Double,seed:UInt32,subway:Bool,color:Int,tracks:Bool) -> SiteModel {
        let w = subway ? 12.0:11.4
        var shop = SiteModel(width:w,depth:length,seed:seed)
        let offset = subway ? 2.38:2.85
        let eave = subway ? 5.75:7.1
        let wall = subway ? 0xced8d4:[0x9d5946,0xaa7150,0xb2896c][Int(seed%3)]
        let roof = subway ? 0xdce2d8:0x466262
        let steel = 0x424e51, glass = 0x557f86
        let edge = w/2-0.35
        let bays = max(3,Int(length/16)+Int(seed%2))
        let span = min(9.0,0.58*length/Double(bays))
        let run = Double(bays)*span
        let z = (length-run)/2-(subway ? 4:12)
        let head = z-run/2
        let base = subway ? 0.0:-0.13
        for side in [-1.0,1] {
            let x = side*offset, outer = side*edge
            if tracks { shop.plate(x,0,subway ? 4.55:4.64,length,0x696664,7,subway ? 0.16:0) }
            // Inspection walks sit outside the swept width of each car.
            let walk = x+side*2.13
            shop.box(walk,z,base,0.86,0.78,run+3,0xaba89a)
            shop.plate(walk-side*0.32,z,0.13,run+3,0xf6b832,0,base+0.8)
            shop.box(outer,z,base,0.32,eave-2.18-base,run,wall)
            shop.box(outer,z,eave-2.18,0.24,1.63,run,glass,40)
            shop.box(outer,z,eave-0.55,0.42,0.56,run,color)
            for i in 0...bays {
                let at = head+Double(i)*span
                shop.box(outer,at,base,0.58,eave-base,0.45,steel)
                if i==bays { break }
                if subway {
                    shop.box(x,at+span/2,eave+0.34,2.1,0.27,span-1.4,glass)
                } else if i%2==0 {
                    shop.box(x,at+span/2,eave+1.05,1.25,0.95,span*0.62,glass)
                    shop.box(x,at+span/2,eave+2,1.58,0.22,span*0.64,roof)
                }
            }
            if !subway {
                shop.part("gable",x,z,eave+0.32,run+1.6,1.3,w/2,roof,3,0,.pi/2)
            }
            for end in [-1.0,1] {
                let door = z+end*(run/2+0.28)
                shop.box(side*w/4,door,eave-0.95,w/2,0.95,0.44,color)
                shop.box(side*w/4,door+end*0.23,eave-0.64,1.32,0.38,0.08,0xf6d999,0,1)
            }
            if subway {
                shop.box(x,length/2-1,0.16,3.25,1,0.86,steel)
                shop.box(x,length/2-1,1.16,3.42,0.46,0.86,0xbc492c)
                let count = side<0 ? 3:2
                for i in 0..<count {
                    let at = -length/2+(side<0 ? 13:29)+Double(i)*20.3
                    shop.part("railcar",x,at,0.22,3.08,3.67,19.6,color)
                }
            } else {
                let n = min(6,Int(length/16)-2)
                for i in 0..<n {
                    let engine = side<0 ? i<2:i==0
                    let at = -length/2+(side<0 ? 12:28)+Double(i)*16
                    shop.part(engine ? "diesel":"flatcar",x,at,0.1,1,1,1,
                              engine ? color:[0x467179,0xb56b3b,0xb8a373][i%3])
                }
            }
        }
        for i in 0...bays {
            let at = head+Double(i)*span
            shop.box(0,at,base,0.46,eave-base,0.48,steel)
            shop.box(0,at,eave-0.52,w-0.55,0.52,0.49,steel)
        }
        shop.box(0,z,eave,w,0.33,run+1.6,roof)
        return shop
    }
}
