import Foundation

extension SiteModel {
    /// The surveyed envelope includes the stoop, roof overhang and any
    /// projecting garage. The rear edge stays available to a separate yard.
    static func house(width w:Double, depth d:Double, seed:UInt32,
                      height h:Double, roof:Int, wall:Int) -> SiteModel {
        var plan = SiteModel(width:w,depth:d,seed:seed)
        var rng = CitySurvey.Random(state:seed)
        let side = rng.draw()<0.5 ? -1.0:1.0
        let choice = rng.draw()
        let porch = min(2.1,0.18*d)
        let front = -d/2
        let eave = min(3.05,h*0.71)
        var entry = 0.0, recess = porch
        if w>=10 && d>=9 && choice<0.39 {
            // A short single-storey garage steps forward beside a narrower
            // living wing. Its door faces the same curb as the front porch.
            let bay = w>=15 && rng.draw()<0.62 ? 6.4:3.9
            let run = min(d-1,6.1+rng.draw()*1.4)
            let x = side*(w-bay)/2
            plan.garageX = x
            entry = -side*bay/2
            plan.part("residence",entry,porch/2,0,w-bay,h,d-porch,roof,41)
            let top = min(4.4,h*0.94)
            plan.part("residence",x,front+run/2+0.09,0,run,top,bay,roof,41,0,.pi/2)
            plan.box(x,front+0.06,0,bay-0.62,min(2.36,top*0.69),0.12,0xd7d0bd,0,1)
        } else if w>=9 && d>=10 && choice<0.68 {
            // A cross wing forms a sheltered entrance in the inside corner.
            let wing = min(w*0.45,6.8)
            recess = min(5.4,d*(0.27+rng.draw()*0.13))
            entry = -side*wing/2
            plan.part("residence",0,recess/2,0,w,h,d-recess,roof,41)
            let run = recess+min(2.2,(d-recess)*0.32)
            plan.part("residence",side*((w-wing)/2-0.18),front+run/2,0,run,h*0.89,wing,roof,41,0,.pi/2)
        } else {
            // Put the gable end towards the street on narrow titles. A
            // broad bungalow gets the longer ridge parallel to the curb.
            let endOn = d-porch>w
            let ridge = endOn ? d-porch:w
            let span = endOn ? w:d-porch
            let pitch = min(h*0.27,span*0.26,3.1)
            plan.box(0,porch/2,0,w-0.36,h-pitch,d-porch-0.36,wall,12)
            plan.part("gable",0,porch/2,h-pitch,ridge,pitch,span,roof,3,0,endOn ? .pi/2:0)
            recess += 0.18
            if rng.draw()<0.55 {
                plan.box(side*w*0.3,porch/2+(d-porch)*0.29,h-pitch,0.78,pitch,0.82,0x934f3d,0,1)
            }
        }
        plan.entryX = entry
        let walk = recess-porch
        if walk>0.01 { plan.part("surface",entry,front+walk/2,0.04,1.65,1,walk,0xd4c7ad,6,1) }
        let canopy = min(4.4,w*0.38)
        plan.part("porch",entry,front+recess-porch/2,0,canopy,eave,porch,roof,0,1,.pi)
        plan.box(entry,front+recess-0.04,0,1.06,min(2.18,eave*0.81),0.12,0x384747,0,2)
        return plan
    }
}
