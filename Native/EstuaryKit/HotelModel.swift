import Foundation

extension SiteModel {
    /// Guest vehicles circulate beneath a covered entrance. Additional
    /// frontage buys parking beside the lobby, independent of room count.
    static func hotel(width w:Double,depth d:Double,seed:UInt32,streetFloors:Int = 0) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let courtyard = streetFloors<8 && w>=54 && d>=52 && seed & 1 == 0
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
            let floors = streetFloors>=8 ? max(6,streetFloors-4+Int(seed%3)):7+Int(seed%6)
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

extension SiteModel {
    /// An older roadside inn can add a garden wing or guest cottages
    /// without putting a tall slab next to a row of houses. The parking
    /// aisle, covered entrance and garden walk share the same centre line.
    static func neighborhoodInn(width w:Double,depth d:Double,seed:UInt32) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let walls = [0xb07459,0xd7c4a6,0xd1b791,0xad6a52][Int(seed & 3)]
        let roof = [0x595c60,0x83564a,0x645449,0x455861][Int((seed>>2) & 3)]
        let trim = 0xe2d3b7, stone = 0xc5b497
        let front = -d/2, rows = d>=44 && w>=55 ? 16.0:11.0
        let parking = min(44,w-17)
        let span = min(w-14,seed & 16 == 0 ? 38.0:46.0)
        let entry = front+rows+6, run = min(14,d-rows-8)
        let height = seed & 32 == 0 || w<52 ? 6.9:10.15
        let ridge = seed & 64 == 0 ? "hip":"gable"
        site.plate(0,0,w,d,0x7b925b,4,0.025)
        site.plate(0,front+1.5,6.1,3,0x555959)
        site.append(.parking(width:parking,depth:rows,seed:seed),at:0,front+3+rows/2)
        site.plate(0,entry-1.5,span,3,stone,52,0.09)
        site.box(0,entry+run/2,0,span,height,run,walls,19)
        site.part(ridge,0,entry+run/2,height,span+0.6,2.95,run+0.6,roof,3)
        site.box(0,entry-0.12,0,4.1,3.05,0.28,0x41616b,2)
        site.box(0,entry-2,3.38,8.4,0.32,4,trim)
        site.part("gable",0,entry-2,3.7,4.2,1.6,8.6,roof,3,0,.pi/2)
        for side in [-1.0,1] {
            site.part("drum",side*3.45,entry-2.6,0.07,0.37,3.31,0.37,trim)
            site.box(side*span*0.31,entry+run*0.55,height,1.05,3.86,1.4,0x90543d,0,1)
            site.part("crown",side*(parking/2+4),front+7,0.03,6.4,8,6.4,0x5a7844,9)
            site.box(side*(w/2-0.65),0,0.03,0.9,1.4,d-2,0x536e3e,0,1)
        }

        // Separate gable ends and lower eaves keep the extra rooms at
        // the scale of the neighbouring lots. A walk links each door.
        let spare = (w-span)/2
        let cottages = spare>=19
        let wing = min(27,d-rows-9)
        if cottages {
            let x = span/2+min(18,spare/2)
            for side in [-1.0,1] {
                let c = side*x, z = entry+wing/2
                site.plate(side*(x+1+span/2)/2,entry-1.5,x+1-span/2,2.1,stone,52,0.09)
                site.plate(c,entry-0.25,2,0.5,stone,52,0.09)
                site.box(c,z,0,10,6.55,wing,walls,19)
                site.part("gable",c,z,6.55,wing+0.5,2.5,10.5,roof,3,0,.pi/2)
                site.part("porch",c,entry-1,0,4,3.1,2,roof,0,1,.pi)
            }
        }
        let rear = entry+run, garden = d/2-rear
        if garden>=11 {
            let z = rear+min(garden*0.60,22)
            site.plate(0,(z+rear)/2,2.1,z-rear,stone,52,0.1)
            site.plate(0,z,span-5,2.5,stone,52,0.11)
            for side in [-1.0,1] {
                site.part("bench",side*5,z+0.56,0.12,2.2,1,0.79,0x896342,0,1,.pi)
                let trees = min(6,Int(garden/10))
                for i in 0..<trees {
                    let row = rear+(Double(i)+0.5)*garden/Double(trees)
                    site.part("crown",side*(span/2-2),row,0.03,6,8.5,6,0x597446,9)
                }
            }
        }
        // Shade the remaining side yards without overhanging the roofs.
        let edge = span/2+(cottages ? min(18,spare/2)+5.5:0)
        if w/2-edge>=9 {
            let n = min(8,Int(d/10))
            for i in 0..<n {
                for side in [-1.0,1] {
                    let z = d*((Double(i)+0.5)/Double(n)-0.5)
                    let x = side*(w/2-5)
                    if z-front<14 && abs(x)<parking/2+11 { continue }
                    site.part("crown",x,z,0.03,6.8,8.5+Double(i%3),6.8,0x63804d,9)
                }
            }
        }
        return site
    }
}
