import Foundation

extension SiteModel {
    /// Daylight enters the tall central reading room from above. Keep
    /// the lower stack wings out of its light and the rear garden quiet.
    static func library(width w:Double,depth d:Double,seed:UInt32) -> Self {
        var site = Self(width:w,depth:d,seed:seed)
        let classic = seed & 1 == 0
        let masonry = [0xb56c52,0xc3b296,0xbda584,0x907969][Int((seed>>1)%4)]
        let stone = 0xe5d7bb, glass = 0x547f89, roof = classic ? 0x487568:0x485964
        let span = min(w-6,0.78*w,65), run = min(0.54*d,34)
        let hall = min(20,span*0.42), wing = (span-hall)/2
        let front = -run/2, stacks = span>44 ? 10.3:6.9
        let top = stacks+3.4
        let entry = min(5,hall*0.36)
        site.plate(0,(front-d/2)/2,entry,front+d/2,0xc2b298,52)
        site.plate(0,front-1.95,hall+3,4.1,0xd3c6ab,52,0.09)
        site.box(0,0,0,hall,top,run,classic ? masonry:glass,classic ? 1:2)
        site.box(0,0,top,hall+0.6,0.48,run+0.6,stone)
        site.box(0,front-0.12,0,entry,3.4,0.34,0x324857)
        site.box(0,front-1.5,3.85,hall,0.47,3.1,stone)
        if classic {
            for i in [-3.0,-1,1,3] {
                site.part("drum",i*hall*0.14,front-2.6,0,0.5,3.85,0.5,stone,0,1)
            }
            site.part("gable",0,front-1.5,4.32,3.1,1.76,hall,roof,3,0,.pi/2)
            let light = min(run,hall)*0.76
            site.part("drum",0,0,top+0.48,light,2.1,light,glass,40)
            site.part("drum",0,0,top+2.58,light+0.5,0.46,light+0.5,stone)
            site.part("spire",0,0,top+3.04,light+0.5,light*0.28,light+0.5,roof)
        } else {
            let bays = Int(run/4)
            for i in 0..<bays {
                let z = run*((Double(i)+0.5)/Double(bays)-0.5)
                site.box(0,z,top+0.48,hall-1.8,0.94,2.36,roof)
                site.box(0,z,top+1.46,hall-2,0.16,2.4,glass,rise:0.64)
            }
        }
        let garden = (d-run)/2, path = run/2+garden*0.38
        site.plate(0,run/2+garden*0.19,2.7,garden*0.38,0xbfa788,52)
        // End a full-sized garden walk at the two reading terraces.
        // A glazed exit opens directly onto the central path.
        let terraces = garden>=11 && wing>=9
        let terraceWidth = min(8.5,wing-1.5)
        let walk = terraces ? hall+wing+terraceWidth : span
        site.plate(0,path,walk,2.3,0xbfa788,52,0.08)
        if terraces {
            site.box(0,run/2+0.06,0,2.5,2.85,0.16,0x324857,2,1)
            site.box(0,run/2+0.59,2.9,3.5,0.26,1.24,stone,0,1)
        }
        for sign in [-1.0,1] {
            let x = sign*(hall+wing)/2
            site.box(x,0,0,wing,stacks,run-2,masonry,19)
            site.box(x,0,stacks,wing,0.37,run-1.5,stone)
            if classic { site.part("hip",x,0,stacks+0.37,wing,2.3,run-1.5,roof,3) }
            else { site.box(x,0,stacks+0.37,wing*0.55,0.52,run-4,glass) }
            // Recess a reading seat towards the stacks when the garden
            // is deep enough. The full transverse walk stays open and the
            // seat faces the trees. Retain the compact campus layout.
            if terraces {
                let width = terraceWidth
                site.plate(x,path-2.45,width,2.6,0xd3c6ab,52,0.08)
                site.part("bench",x,path-2.9,0.09,2.7,1,0.84,0x805a40,0,1)
                site.box(x+sign*(width/2+0.46),path-1.3,0,0.86,0.77,4.9,0x52703d,0,1)
            } else {
                site.part("bench",x,path+0.52,0.09,2.7,1,0.84,0x805a40,0,1,.pi)
            }

            // Low beds frame the walk without narrowing it. Reserve the
            // full six-metre drive across a compound's front edge and the
            // landing under the portico. Leave room for the existing trees.
            let inner = entry/2+1.3
            let width = min(6,span/2-5-inner)
            let length = min(11,garden-11.6)
            if width>=3 && length>=2.8 {
                let bed = sign*(inner+width/2), z = front-4.8-length/2
                site.box(bed,z,0,width,0.22,length,0xb9b294,0,1)
                // Keep low foliage along the walk. A taller outer hedge
                // frames the shrubs and a small tree shades deeper beds.
                let edge = sign*(inner+width-0.66)
                let row = length-0.44
                site.box(bed,z,0.22,width-0.36,0.16,length-0.36,0x799146,0,1)
                site.box(edge,z,0.36,0.86,0.54,row,classic ? 0x456331:0x58773d,0,1)
                let offset = (seed & 4 == 0 ? 1.0 : -1.0) * (classic ? 1:sign)
                let group = sign*(inner+(width-1)/2)
                let spread = min(width-1.5,4.25)
                let shade = spread>=3.5 && length>=8
                if shade {
                    site.part("crown",group,z+offset*row*0.2,0.31,spread,5.2,spread,0x6b8943,9,1)
                }
                let count = shade ? 1:min(3,max(1,Int(row/2.2)))
                let pitch = row/Double(count)
                for i in 0..<count {
                    let shift = shade ? -row*0.31 : (Double(i)+0.5)*pitch-row/2
                    let tint = (seed &+ UInt32(i)) & 2 == 0 ? 0x9f9853:0x688454
                    site.box(group,z+offset*shift,0.36,width-1.78,0.34,
                             min(1.64,pitch*0.78),tint,0,1)
                }
            }
            let crown = min(6.4,garden-1)
            site.part("crown",sign*(span/2-1),front-garden/2,0,crown,8,crown,0x628047,9)
            if garden>=9 {
                for i in 1...3 {
                    let size = terraces ? min(crown,garden*0.62-1.5) : crown
                    site.part("crown",sign*span*Double(i)/6,d/2-size/2,0,size,9,size,0x4e713d,9)
                }
            }
        }
        return site
    }
}
