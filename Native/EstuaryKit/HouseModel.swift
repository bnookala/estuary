import Foundation

extension SiteModel {
    /// The surveyed envelope includes the stoop, roof overhang and any
    /// projecting garage. The rear edge stays available to a separate yard.
    static func house(width w:Double, depth d:Double, seed:UInt32,
                      height h:Double, roof:Int, wall:Int, snow:Bool = false, style:FacadeStyle? = nil,
                      allowsGarage:Bool = true) -> SiteModel {
        var plan = SiteModel(width:w,depth:d,seed:seed)
        var rng = CitySurvey.Random(state:seed)
        let side = rng.draw()<0.5 ? -1.0:1.0
        let choice = rng.draw()
        let porch = min(2.1,0.18*d)
        let front = -d/2
        let eave = min(3.05,h*0.71)
        var entry = 0.0, recess = porch
        // A separate draw for the roof keeps the porch and driveway
        // attached to the same plan when a finish or profile changes.
        let key = planKey(.zero,seed ^ 0xbbe37a51)
        let form: RoofForm = snow ? .gable:key%6==0 ? .mansard:key%6<3 ? .hip:.gable
        func mainWing(_ x:Double,_ z:Double,_ width:Double,_ depth:Double) {
            let endOn = depth>width
            let ridge = max(width,depth), span = min(width,depth)
            let limit = min(h*0.29,snow ? 3.75:3.1)
            let pitch = form.rise(span:span,limit:limit,seed:key)
            let turn = endOn ? Double.pi/2:0
            plan.box(x,z,0,width-0.36,h-pitch,depth-0.36,wall,12)
            plan.part(form.rawValue,x,z,h-pitch,ridge,pitch,span,roof,3,0,turn)
            if form == .gable && !snow && recess==porch && ridge>=8 && span>=5 && key & 8 == 0 {
                // Lower edge and rise follow the near face of the gable.
                let shift = span*0.24
                plan.box(x+(endOn ? shift:0),z-(endOn ? 0:shift),h-0.48*pitch+0.04,
                         ridge*0.62,0.065,span*0.29,0x254769,66,1,turn,rise:pitch*0.58)
            }
            if key & 16 == 0 {
                plan.box(x-width*0.28,z+depth*0.28,h-pitch,0.78,pitch,0.82,0x934f3d,0,1)
            }
        }
        // A pedestrian frontage can still have a cross wing or porch.
        // The original site draw and roof key stay independent of access.
        if allowsGarage && w>=10 && d>=9 && choice<0.39 {
            // A short single-storey garage steps forward beside a narrower
            // living wing. Its door faces the same curb as the front porch.
            let bay = w>=15 && rng.draw()<0.62 ? 6.4:3.9
            let run = min(d-1,6.1+rng.draw()*1.4)
            let x = side*(w-bay)/2
            plan.garageX = x
            entry = -side*bay/2
            mainWing(entry,porch/2,w-bay,d-porch)
            let top = min(4.4,h*0.94)
            plan.part("residence",x,front+run/2+0.09,0,run,top,bay,roof,41,0,.pi/2)
            plan.box(x,front+0.06,0,bay-0.62,min(2.36,top*0.69),0.12,0xd7d0bd,0,1)
        } else if w>=9 && d>=10 && choice<0.68 {
            // A cross wing forms a sheltered entrance in the inside corner.
            let wing = min(w*0.45,6.8)
            recess = min(5.4,d*(0.27+rng.draw()*0.13))
            entry = -side*wing/2
            mainWing(0,recess/2,w,d-recess)
            let run = recess+min(2.2,(d-recess)*0.32)
            plan.part("residence",side*((w-wing)/2-0.18),front+run/2,0,run,h*0.89,wing,roof,41,0,.pi/2)
        } else {
            mainWing(0,porch/2,w,d-porch)
        }
        recess += 0.18
        plan.entryX = entry
        let walk = recess-porch
        if walk>0.01 { plan.part("surface",entry,front+walk/2,0.04,1.65,1,walk,0xd4c7ad,6,1) }
        let canopy = min(4.4,w*0.38)
        let finish = style ?? FacadeStyle.make(use:.house,neighborhood:.residential,seed:seed)
        plan.finishWalls(finish,paint:wall)
        if let style, style.entrance != .porch {
            // The original walk terminates in the centre of the free span,
            // including on a plan where the garage occupies the other half.
            let clear = min(canopy, w-2*abs(entry))
            plan.frontage(style,x:entry,z:front+recess,width:clear,height:eave,
                          projection:porch,sparse:true)
        } else {
            plan.part("porch",entry,front+recess-porch/2,0,canopy,eave,porch,roof,0,1,.pi)
            plan.box(entry,front+recess-0.04,0,1.06,min(2.18,eave*0.81),0.12,0x384747,0,2)
        }
        return plan
    }
}
