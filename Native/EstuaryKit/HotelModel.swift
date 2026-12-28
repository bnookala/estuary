import Foundation

extension SiteModel {
    /// Guest vehicles circulate beneath a covered entrance. Additional
    /// frontage buys parking beside the lobby, independent of room count.
    static func hotel(width w:Double,depth d:Double,seed:UInt32) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let courtyard = w>=54 && d>=52 && seed & 1 == 0
        let parking = w>=88, span = min(78,parking ? w-36:w-5)
        let front = -d/2, lobby = front+15, glass = 0x4f7887, cream = 0xe9dfc9
        let walls = [0xd3c4a4,0xbc7853,0xe0d8bd,0xc5c2ac][Int(seed>>1 & 3)]
        let accent = seed & 8 == 0 ? 0x277577:0xb05a3c
        let lane = 0x62676a
        site.plate(0,front+7,31,14,lane)
        site.plate(0,front+6.7,17,3.4,0x788e52,4,0.11)
        site.plate(0,front+2,6,4,lane,6,0.09)
        site.box(0,lobby-3.7,4.7,16,0.53,7.4,cream)
        site.box(0,lobby-7.3,4.5,16.1,0.44,0.24,accent)
        site.part("saloon",3.3,lobby-3.5,0.08,1.91,1.56,4.7,0x383a40,0,1,.pi/2)
        for sign in [-1.0,1] {
            site.part("drum",sign*6.4,lobby-6.4,0,0.56,4.7,0.56,cream)
            site.part("fanpalm",sign*6,front+6.7,0.1,4,7.4,4,0x527b48,9)
            if parking {
                let width = (w-span)/2-3, depth = min(d-16,44)
                let x = sign*(span/2+1.5+width/2)
                site.plate(x/2,front+3,abs(x)+6,6,lane,6,0.08)
                site.plate(x,front+10,6,8,lane)
                site.append(.parking(width:width,depth:depth,seed:seed ^ (sign<0 ? 171:91)),
                            at:x,front+14+depth/2)
            } else {
                site.part("crown",sign*(span/2-2),front+8,0,6,8,6,0x527749,9)
            }
        }
        site.box(0,lobby-0.13,0,9,4.6,0.35,glass,2)
        if courtyard {
            let tile = [0x995341,0x49776a,0xaa6947,0x455f78][Int(seed>>3 & 3)]
            let run = d-29, wing = min(14,span*0.22), z = lobby+11+run/2
            site.box(0,lobby+5.5,0,span,7.4,11,walls,19)
            site.part("hip",0,lobby+5.5,7.4,span,2.3,11,tile,3)
            site.plate(0,z,span-2*wing,run,0x80975b,4)
            site.append(.pool(width:min(23,span-2*wing-8),depth:10,seed:seed),at:0,z,y:0.07)
            for side in [-1.0,1] {
                let x = side*(span-wing)/2
                site.box(x,z,0,wing,7.4,run,walls,19)
                site.part("hip",x,z,7.4,run,2.3,wing,tile,3,0,.pi/2)
                site.plate(x-side*(wing/2+1.15),z,2.3,run,cream,52,0.09)
                for end in [-1.0,1] {
                    site.part("fanpalm",side*(span/2-wing-4),z+end*(run/2-3),0.09,5,8,5,0x587442,9)
                }
            }
        } else {
            // Stair-step the two room bars above the glazed public floor.
            // A setback provides a roof terrace clear of the lift core.
            let run = min(24,d-18), z = lobby+run/2
            site.box(0,z,0,span,6.3,run,glass,2)
            site.box(0,z,6.3,span+0.6,0.55,run+0.6,cream)
            let floors = 7+Int(seed%6)
            for sign in [-1.0,1] {
                let x = sign*span/4, h = Double(floors+(sign<0 ? 0:3))*3.25
                let bar = span/2-3
                site.box(x,z,6.85,bar,h,run-3,walls,19)
                site.box(x,z,6.85+h,bar+0.6,0.6,run-2.4,cream)
                site.box(x,z-run/2+1.25,6.85,bar,1,0.55,accent)
                if sign<0 {
                    site.append(.pool(width:min(16,bar-2),depth:min(8,run-5),seed:seed),
                                at:x,z,y:h+7.45)
                } else {
                    site.box(x,z,7.45+h,bar-6,3.6,run-6,glass,40)
                    site.append(.roof(width:bar-5.2,depth:run-5.2,seed:seed,
                                      form:seed & 2 == 0 ? .hip:.monitor,color:accent,limit:2.4),
                                at:x,z,y:11.05+h)
                }
            }
            site.box(0,z,6.85,3,Double(floors+3)*3.25,run-2.4,glass,2)
            let spare = d-17-run
            if spare>13 {
                site.plate(0,lobby+run+spare/2,span,spare,0x839d60,4)
                site.append(.pool(width:min(33,span-8),depth:min(12,spare-3),seed:seed),
                            at:0,lobby+run+spare/2,y:0.07)
            }
        }
        return site
    }
}
