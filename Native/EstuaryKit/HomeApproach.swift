import simd

/// A driveway and porch can have different access, even on the same lot.
struct HomeApproach {
    let start, axis:Point
    let depth, y, rise, bank:Double

    static func emit(home:SiteModel, front:Point, axis:Point, foundation:Double,
                     road:Int, frontage:HomeFrontage, walks:[Int:[PublicSpace.Edge]],
                     footway:PublicSpace.Edge?, paving:PavementSetbacks,
                     parcel:[BlockFrontage.Wall], frontWall:Int, grant:StreetCourt.Interval,
                     garden:Bool, title:StreetCourt.Interval?, ground:(Point)->Double,
                     blocked:(Point)->Bool, gardenBlocked:(Point)->Bool, to batch:inout CivicBatch) {
        let n = Point(-axis.y,axis.x)
        func approach(_ x:Double,drive:Bool) -> Self? {
            let end = front+axis*x, width = drive ? 3.3:1.65
            let gap = drive ? frontage.gap(road,from:end,inward:n,width:width,streetOnly:true)
                : frontage.pedestrianGap(road,from:end,inward:n,width:width,walks:walks,existingAccess:true)
            guard let gap else { return nil }
            let first = fit(front:front,axis:axis,offset:x,width:width,gap:gap,
                       title:grant,parcel:parcel,frontWall:frontWall,
                       ground:ground,blocked:blocked,paved:paving.paved)
            guard first==nil, !drive else { return first }
            // Tapered streets still reserve their original full width.
            // Check the actual sidewalk before ignoring that one strip.
            // Where only the 35 cm overlap fails, stop at the curb itself.
            for trim in [0.0,0.35] where gap-trim>0.4 {
                let tip = end-n*(gap-trim)
                guard let curb = frontage.sidewalk(road,at:tip,inward:n,width:width) else { continue }
                if let walk = fit(front:front,axis:axis,offset:x,width:width,gap:gap,
                    title:grant,parcel:parcel,frontWall:frontWall,ground:ground,blocked:blocked,
                    paved:{ paving.otherPavement($0,than:curb) },curbTrim:trim) { return walk }
            }
            return nil
        }
        var driveway = false
        if let garage = home.garageX, footway==nil, let drive = approach(garage,drive:true) {
            driveway = true
            batch.add("surface",drive.start+n*(drive.depth/2),drive.y,atan2(axis.y,axis.x),
                      3.3,1,drive.depth+0.12,0xbdb6a0,6,1,rise:drive.rise,bank:drive.bank,phase:-5)
        }
        let walk = approach(home.entryX,drive:false)
        if let garage = home.garageX, abs(garage-home.entryX)<=1.65+0.825 { return }
        if let walk {
            HomeBorder.emit(home:home,front:front,axis:axis,gap:walk.depth,grant:grant,parcel:parcel,
                            paving:paving,ground:ground,blocked:blocked,to:&batch)
        }
        // A full garden sets its own walk precisely on the lawn plane.
        // A missing driveway or a clipped lawn needn't strand the door.
        // An accepted driveway can still support a garden when a
        // reservation blocks the porch. On a straight lawn the garden
        // stops at the curb, without the free-standing walk's overlap.
        func admitsGardenWalk(_ depth:Double) -> Bool {
            walk != nil || fit(front:front,axis:axis,offset:home.entryX,width:1.65,gap:depth,
                title:grant,parcel:parcel,frontWall:frontWall,ground:ground,
                blocked:blocked,paved:paving.paved) != nil
        }
        if garden, driveway || walk != nil, HomeGarden.emit(front:front,axis:axis,width:home.width,home:home,
            foundation:foundation,road:road,frontage:frontage,paving:paving,parcel:parcel,
            title:title,footway:footway,frontWall:frontWall,admitsWalk:admitsGardenWalk,
            ground:ground,blocked:gardenBlocked,to:&batch) {
            return
        }
        walk?.porch(foundation:foundation,to:&batch)
    }

    static func fit(front:Point, axis:Point, offset:Double, width:Double, gap:Double,
                    title:StreetCourt.Interval, parcel:[BlockFrontage.Wall], frontWall:Int,
                    ground:(Point)->Double, blocked:(Point)->Bool, paved:(Point)->Bool,
                    curbTrim:Double? = nil) -> Self? {
        let half = width/2, trim = curbTrim ?? 0, depth = gap-trim
        guard depth>0.4, offset-half>=title.lo, offset+half<=title.hi else { return nil }
        let n = Point(-axis.y,axis.x), end = front+axis*offset
        let start = end-n*depth, mid = (start+end)/2
        let base = ground(start), y = base+0.155, rise = ground(end)-base
        let bank = ground(mid+axis*half)-ground(mid-axis*half)
        guard hypot(rise/depth,bank/width)<=0.07 else { return nil }
        // Only the far tip laps under the verified sidewalk. Test the
        // intervening ground and both sides of the run at metre intervals.
        let steps = max(1,Int(ceil(gap)))
        for i in 0...steps {
            // Retain every interior sample when shortening the lap. A
            // shifted sampling grid could jump over a known obstruction.
            let u = Double(i)/Double(steps)
            let t = trim==0 ? u:max(0,(gap*u-trim)/depth)
            let p = start+n*(depth*t)
            for side in [-0.5,0,0.5] {
                let q = p+axis*(side*width), h = ground(q)
                let lift = y+rise*t+bank*side-h
                guard h>0.65, lift>=0.05, lift<=0.29, !blocked(q),
                      (i==0 && curbTrim==nil) || !paved(q) else { return nil }
                for j in parcel.indices where j != frontWall {
                    let wall = parcel[j]
                    if simd_dot(q-wall.a,wall.inward)<wall.margin { return nil }
                }
            }
        }
        return Self(start:start,axis:axis,depth:depth,y:y,rise:rise,bank:bank)
    }

    @discardableResult func porch(foundation:Double,to batch:inout CivicBatch) -> Bool {
        let n = Point(-axis.y,axis.x), yaw = atan2(axis.y,axis.x)
        let cross = abs(bank)/2
        let landing = foundation+0.04 // HouseModel's level porch walk
        let gap = landing-(y+rise)
        // Keep a gentle walk at lawn grade. On higher foundations,
        // fit solid treads back from the porch, sizing the first
        // riser against the low edge of the cross-sloping walk.
        let tread = 0.32, limit = 0.175, grade = rise/depth
        // On a low foundation the walk approaches from above. Reserve
        // full-depth treads *before* the threshold, keeping the last step
        // up off the lawn and checking both edges of the banked slab.
        if cross-gap>limit {
            var count = 1
            while true {
                let run = depth-Double(count)*tread
                guard count<=7, run>0 else { return false }
                let end = y+grade*run
                let drop = end+cross-landing
                if drop>Double(count+1)*(limit-0.001) { count += 1; continue }
                let minimum = max(drop-Double(count)*(limit-0.001),2*cross+0.01)
                let first = max(minimum,min(0.09,drop/Double(count+1)))
                let riser = (drop-first)/Double(count)
                guard first<=limit, riser>0 else { return false }
                let foot = min(landing,end-cross)-0.25
                batch.add("block",start+n*(run/2),y-0.32,yaw,1.65,0.32,run,
                          0xd4c7ad,6,1,rise:grade*run,bank:bank,phase:-4)
                for i in 0..<count {
                    let top = landing+Double(count-i)*riser
                    batch.add("block",start+n*(run+(Double(i)+0.5)*tread),foot,yaw,1.65,
                              top-foot,tread,0xd4c7ad,0,1)
                }
                return true
            }
        }
        var steps = 0
        while gap+cross+Double(steps)*tread*grade > Double(max(1,steps))*limit {
            steps += 1
            guard steps<=7, Double(steps)*tread<depth else { return false }
        }
        let run = depth-Double(steps)*tread
        // Close the exposed edge on whichever side sits higher. A slab
        // follows the surveyed plane all the way to the door, so neither
        // the walk's grade nor its clearance over the lawn changes.
        if steps==0 && gap<cross {
            batch.add("block",start+n*(run/2),y-0.32,yaw,1.65,0.32,run,
                      0xd4c7ad,6,1,rise:grade*run,bank:bank,phase:-4)
        } else {
            batch.add("surface",start+n*(run/2),y,yaw,1.65,1,run,
                      0xd4c7ad,6,1,rise:grade*run,bank:bank,phase:-4)
        }
        if steps==0 && gap+cross>0.005 {
            // Every house starts with at least 18 cm of level paving.
            // Tuck the riser behind its lip, clear of both walking
            // surfaces and of the slab face on a cross-falling walk.
            let foot = y+rise-cross-0.25
            batch.add("block",start+n*(depth+0.064),foot,yaw,1.65,
                      landing-0.004-foot,0.12,0xd4c7ad,0,1)
        }
        if steps>0 {
            let low = y+grade*run-cross
            let first = max((landing-low)/Double(steps),2*cross+0.035)
            let riser = (landing-low-first)/Double(max(1,steps-1))
            let foot = min(low,y+rise-cross)-0.25
            for i in 0..<steps {
                let p = start+n*(run+(Double(i)+0.5)*tread)
                let top = landing-Double(steps-1-i)*riser
                batch.add("block",p,foot,yaw,1.65,top-foot,tread,0xd4c7ad,0,1)
            }
        }
        return true
    }
}
