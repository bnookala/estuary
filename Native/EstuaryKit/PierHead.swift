import simd

/// The end of a public pier, in deck coordinates. +Z looks back to town.
enum PierHead {
    static let entry = 8.7

    static func dry(_ a:Point,_ b:Point,inland:Point,deck:Double,rise:Double = 0,
                    water:(Point)->Double?,ground:(Point)->Double = { _ in -.infinity },
                    blocked:(Point)->Bool = { _ in false }) -> Bool {
        let count = max(1,Int(ceil(simd_distance(a,b)/4)))
        for i in 0...count {
            let u = Double(i)/Double(count)
            let p = a+(b-a)*u, level = deck+rise*(u-0.5)
            for offset in [-5.3,0,5.3] {
                let q = p+inland*offset
                if blocked(q) || ground(q)>level-0.10 { return false }
                if let h = water(q), h>level-0.35 { return false }
            }
        }
        return true
    }

    /// Probe the full gangway and the outer corners of the pavilion.
    /// The incoming tide may be higher along one side of a river mouth.
    static func clear(_ start:Point,_ tip:Point,axis:Point,deck:Double,
                      water:(Point)->Double?,blocked:(Point)->Bool) -> Bool {
        func open(_ q:Point) -> Bool {
            guard let h = water(q), h<deck-0.7 else { return false }
            return !blocked(q)
        }
        let n = Point(-axis.y,axis.x)
        for k in 1...12 {
            let q = start+(tip-start)*(Double(k)/12)
            guard open(q), open(q+axis*(entry/2)), open(q-axis*(entry/2)),
                  !blocked(q+axis*14), !blocked(q-axis*14) else { return false }
        }
        for x in [-16.0,-8,0,8,16] {
            for z in [-7.5,0,7.5] where !open(tip+axis*x+n*z) { return false }
        }
        return true
    }

    /// A promenade can be surveyed before its pier is accepted. Leave the
    /// entire stem clear of stone edging and street furniture at the join.
    static func promenade(length:Double, pier:Bool, center:Point, axis:Point,
                           deck:Double, grade:Double = 0, to kit:inout CivicBatch) {
        let n = Point(-axis.y,axis.x)
        let yaw = atan2(axis.y,axis.x)
        let edge = center-n*4.9
        if pier {
            let run = (length-entry)/2+0.1
            for sign in [-1.0,1] {
                let q = edge+axis*(sign*(entry+run)/2)
                kit.add("block",q,deck+sign*grade*(entry+run)/2,yaw,run,0.24,0.75,0xe0d4b7,bank:grade*run)
            }
        } else {
            kit.add("block",edge,deck,yaw,length+0.2,0.24,0.75,0xe0d4b7,bank:grade*(length+0.2))
        }
        guard length>=11 else { return }
        let count = max(1,Int(length/21))
        for i in 0..<count {
            var station = length*((Double(i)+0.5)/Double(count)-0.5)
            if pier && abs(station)<entry/2+1.4 { station = 7.5 }
            let q = center+axis*station, y = deck+grade*station
            kit.add("lamp",q-n*3.9,y,yaw,1.8,5.2,1.85,0x534d43,0,1)
            kit.add("bench",q-n*2.8,y,yaw,2.75,1.12,1.0,0x957653,0,1)
        }
    }

    /// Two glazed kiosks face a covered passage. The lantern roof steps
    /// above the hips without exceeding the old pavilion's 6.7 m height.
    static func pavilion(seed:UInt32) -> SiteModel {
        var site = SiteModel(width:32,depth:15,seed:seed)
        let paint = [0x347878,0x3f6579,0x9f5540,0x547562][Int(seed & 3)]
        let trim = 0xf1e5c9, frame = 0x365051, wood = 0x965f37
        for sign in [-1.0,1] {
            let x = 5.55*sign
            site.box(x,0,0,5,3.46,6.35,trim,1)
            site.box(x,0,3.46,6.25,0.25,9.2,trim)
            site.part("hip",x,0,3.71,6.3,1.7,9.25,paint,3)
            // Serving windows and shelves on the landward face.
            site.box(x,3.24,1.05,3.9,1.58,0.16,frame,0,1)
            site.box(x,3.45,0.94,4.24,0.15,0.63,wood,0,1)
            site.box(x,3.62,2.71,4.52,0.19,1.08,paint,0,1)
            for end in [-1.0,1] {
                site.box(x+sign*2.62,end*4,0,0.22,3.46,0.22,trim)
                site.box(sign*2.6,end*4,0,0.27,4.06,0.27,trim)
            }
            // Wrap the lookout, leaving the whole gangway open to town.
            site.box(sign*15.78,0,0,0.2,1.03,14.4,trim,0,1)
            let rail = site.width/2-entry/2-0.1
            site.box(sign*(entry+rail)/2,7.24,0,rail,1.03,0.2,trim,0,1)
            site.box(sign*10.2,-5.42,0,3.16,0.56,1.18,trim,0,1)
            for j in -1...1 {
                site.part("crown",sign*10.2+Double(j),-5.42,0.49,1.05,0.84,1.08,0x66834a,9,1)
            }
        }
        site.box(0,-7.24,0,31.76,1.03,0.2,trim,0,1)
        site.box(0,0,4.06,5.94,0.23,9.22,trim)
        site.box(0,0,4.29,5.23,0.88,8.42,0x456672,2)
        site.part("gable",0,0,5.17,5.94,1.46,9.3,paint,3)
        return site
    }
}
