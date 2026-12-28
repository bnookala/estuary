import Foundation
import simd

extension SiteModel {
    /// The open edge meets the house. Keep the private edge screened and
    /// spend surplus frontage on a shade tree rather than scaling up the kit.
    static func yard(width w:Double,depth d:Double,seed:UInt32) -> Self {
        var yard = Self(width:w,depth:d,seed:seed)
        var rng = CitySurvey.Random(state:seed ^ 0xcf529307)
        let side = rng.draw()<0.5 ? -1.0:1.0
        let hedge = rng.draw()<0.53
        let screen = hedge ? 0x4e703d:0xa48869
        let thick = hedge ? 0.46:0.15
        yard.box(0,(d-thick)/2,0,w,1.54,thick,screen,0,1)
        yard.box(-side*(w-thick)/2,-thick/2,0,thick,1.29,d-thick,screen,0,1)

        let shade = w>=12 ? min(w*0.34,d-1,6):0
        if shade>0 {
            let tree = side*((w-shade)/2-0.36)
            // Keep this draw independent so varying the shade strip
            // cannot change the shed, vegetable beds or pool next door.
            var planting = CitySurvey.Random(state:seed ^ 0xa53c4db9)
            let along = (d-shade-1)*(planting.draw()*0.86-0.43)
            let spread = shade*(0.79+planting.draw()*0.21)
            yard.part("crown",tree,along,0,spread,spread*(1.12+0.55*planting.draw()),spread,
                      rng.draw()<0.5 ? 0x50783a:0x779143,9)
        }
        let span = w-shade-1, run = d-1.5, x = -side*shade/2
        let choice = rng.draw()
        if choice<0.16 && span>=7 && run>=4.5 {
            let pool = Self.pool(width:min(span,12),depth:min(run,6),seed:seed)
            yard.append(pool,at:x,0)
        } else if choice<0.33 {
            yard.append(.playground(width:6,depth:4,seed:seed),at:x,0)
        } else if choice<0.65 {
            // A potting shed and parallel raised beds share a working aisle.
            let end = side*(span/2-1.4)
            yard.box(x+end,run/2-1.1,0,2.56,2.1,2,0xb78e69)
            yard.part("gable",x+end,run/2-1.1,2.1,2.8,0.74,2.2,0x535e5f,3)
            let beds = min(3,Int((span-2.8)/1.6))
            for i in 0..<beds {
                let bx = x+side*(-span/2+0.7+1.6*Double(i))
                let length = min(4.4,run)
                yard.box(bx,0,0,1.17,0.29,length,0x906141,0,1)
                yard.box(bx,0,0.29,0.93,0.25,length-0.26,i==1 ? 0x95a244:0x517443,0,1)
            }
        } else {
            let z = 2.1-d/2
            yard.plate(x,z,min(span,6.5),4,0xc8b396,52)
            yard.box(x,z,0.06,1.8,0.75,0.92,0x84634d,0,1)
            for sign in [-1.0,1.0] {
                yard.part("bench",x,z+sign,0.06,1.93,0.89,0.65,0x865a39,0,2,sign>0 ? .pi:0)
            }
            let canvas = rng.draw()<0.5 ? 0xc5693d:0xeee4c5
            yard.part("parasol",x,z,0.06,3.1,2.62,3.1,canvas,0,1)
        }
        return yard
    }
}

extension SiteModel {
    /// The adjacent house stays level. Fit the garden independently to
    /// the terrain and decline steep or twisted pads.
    static func plantYard(_ pad:PavementSetbacks.Pad,axis:Point,seed:UInt32,
                          ground:(Point)->Double,to kit:inout CivicBatch) -> Bool {
        let w = pad.width, d = pad.depth, c = pad.center
        let x = axis*(w/2), z = Point(-axis.y,axis.x)*(d/2)
        let gx = (ground(c+x)-ground(c-x))/w, gz = (ground(c+z)-ground(c-z))/d
        guard hypot(gx,gz)<0.033 else { return false }
        var y = ground(c)
        for i in [-1.0,1.0] {
            for j in [-1.0,1.0] {
                let level = ground(c+x*i+z*j)-gx*w*i/2-gz*d*j/2
                guard abs(level-ground(c))<0.16 else { return false }
                y = max(y,level)
            }
        }
        let angle = atan2(axis.y,axis.x)
        kit.add("block",c,y-0.36-gz*d/2,angle,w,0.51,d,0x799456,4,1,rise:gz*d,bank:gx*w)
        let model = yard(width:w,depth:d,seed:seed)
        model.emit(to:&kit,center:c,yaw:angle,datum:y+0.15,gradeX:gx,gradeZ:gz,minimumLevel:1)
        return true
    }
}
