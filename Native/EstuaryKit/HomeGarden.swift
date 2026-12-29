import simd

/// A surviving detached house in a dense row keeps a planted setback.
/// The original apron already leads to either the porch or the garage.
enum HomeGarden {
    /// Check the whole facade before choosing the floor plan. An end of
    /// the house can face a pedestrian path even when its centre does not.
    /// Only the trimmed, surviving edge of this road is relevant.
    static func footway(_ edges:[PublicSpace.Edge]?, from front:Point,
                        inward:Point, width:Double) -> PublicSpace.Edge? {
        guard let edges else { return nil }
        let axis = Point(inward.y,-inward.x)
        var best:PublicSpace.Edge?, nearest = 38.0
        for edge in edges {
            let delta = edge.b-edge.a, length = simd_length(delta)
            let run = simd_dot(delta,axis)
            guard length>0.01, abs(run)>0.62*length else { continue }
            // Project the near edge of the path into frontage coordinates.
            let normal = Point(-delta.y,delta.x)/length
            let sign = run>0 ? 1.0 : -1.0
            let start = edge.a+normal*(sign*edge.margin)-front
            let x = simd_dot(start,axis)
            let left = (-width/2-x)/run, right = (width/2-x)/run
            let lo = max(0,min(left,right)), hi = min(1,max(left,right))
            guard hi>lo else { continue }
            let gap = -simd_dot(start+delta*((lo+hi)/2),inward)
            guard gap>0, gap<nearest else { continue }
            best = edge
            nearest = gap
        }
        return best
    }

    static func emit(front:Point,axis:Point,width:Double,home:SiteModel,foundation:Double,
                     road:Int,frontage:HomeFrontage,paving:PavementSetbacks,
                     parcel:[BlockFrontage.Wall],title:StreetCourt.Interval? = nil,
                     footway:PublicSpace.Edge? = nil,frontWall:Int? = nil,ground:(Point)->Double,
                     blocked:(Point)->Bool,to batch:inout CivicBatch) {
        let n = Point(-axis.y,axis.x), half = width/2
        guard width>=7, abs(home.entryX)+0.83<=half else { return }
        // A street rebuilt at an angle may meet one corner before the
        // other. Only fit a rectangular lawn to nearly parallel curbs.
        func reach(_ x:Double) -> Double? {
            if let footway {
                return HomeFrontage.pathGap(footway,from:front+axis*x,inward:n,width:0.35).map { $0-0.35 }
            }
            return frontage.gap(road,from:front+axis*x,inward:n,width:0.35).map { $0-0.35 }
        }
        guard let l = reach(-half), let r = reach(half), let m = reach(0),
              max(l,r,m)-min(l,r,m)<0.15 else { return }
        let depth = min(l,r,m)
        guard depth>=2.4, depth<=14 else { return }
        // Exclude the metre of setback that PavementSetbacks adds behind
        // this sidewalk. Keep every other road, turning head and corner clear.
        let inner = depth-1.2
        let pad = PavementSetbacks.Pad(center:front-n*inner/2,width:width,depth:inner)
        guard let fitted = paving.fit(pad,along:axis),
              fitted.width==width && fitted.depth==inner else { return }
        let curb = front-n*depth, mid = (curb+front)/2
        let level = ground(mid)
        let rise = ground(front)-ground(curb)
        let bank = ground(mid+axis*half)-ground(mid-axis*half)
        guard hypot(rise/depth,bank/width)<=0.055 else { return }
        func clear(_ x:Double) -> Bool {
            for b in [-0.5,0,0.5] {
                let q = mid+axis*x+n*(depth*b), h = ground(q)
                guard h>0.65, abs(h-level-bank*x/width-rise*b)<0.033, !blocked(q),
                      footway==nil || !paving.paved(q) else { return false }
                // A retired street leaves a wider setback in the original
                // parcel. Only this edge may use the verified path instead.
                for j in parcel.indices {
                    let wall = parcel[j]
                    if footway != nil && j==frontWall { continue }
                    if simd_dot(q-wall.a,wall.inward)<wall.margin-0.45 { return false }
                }
            }
            return true
        }
        guard [-half,-half/2,0,half/2,half].allSatisfy(clear) else { return }
        // A house can be narrower than its grant. Continue the same lawn
        // plane to the ends of the side gardens where the sidewalk stays
        // straight. A turning head can shorten one side independently.
        func sideReach(_ sign:Double) -> Double {
            guard let title else { return half }
            let end = sign<0 ? -title.lo:title.hi
            let w = end-half, x = sign*(half+w/2)
            guard w>=0.55, w<=9 else { return half }
            let wing = PavementSetbacks.Pad(center:pad.center+axis*x,width:w,depth:inner)
            guard let fit = paving.fit(wing,along:axis),
                  fit.width==w, fit.depth==inner else { return half }
            for offset in [x,sign*end] {
                guard let gap = reach(offset), abs(gap-depth)<0.15,
                      !paving.paved(curb+axis*offset), clear(offset) else { return half }
            }
            return end
        }
        let lo = -sideReach(-1), hi = sideReach(1)
        let shift = (lo+hi)/2, slope = bank/width
        let yaw = atan2(axis.y,axis.x), base = level-rise/2
        let tint = [0x749052,0x789455,0x718d51,0x799358][Int((home.seed>>4)%4)]
        batch.add("surface",mid+axis*shift,base+0.08+slope*shift,yaw,hi-lo,1,depth,tint,4,1,
                  rise:rise,bank:slope*(hi-lo))
        // The front of a projecting wing is not the front of the whole
        // house. Continue the lawn into each open recess on its own.
        for strip in recesses(home,title:title) {
            let x = strip.x, w = strip.width, run = strip.depth
            let p = front+axis*x+n*(run/2)
            let bed = PavementSetbacks.Pad(center:p,width:w,depth:run)
            guard let fit = paving.fit(bed,along:axis),
                  fit.width==w, fit.depth==run else { continue }
            let grade = rise/depth, start = base+rise+slope*x
            let steps = max(2,Int(ceil(w/3)))
            let clear = (0...steps).allSatisfy { i in
                let dx = w*(Double(i)/Double(steps)-0.5)
                return [0.0,run/2,run].allSatisfy { z in
                    let q = front+axis*(x+dx)+n*z, h = ground(q)
                    return h>0.65 && abs(h-start-slope*dx-grade*z)<0.04 && !blocked(q)
                        && !parcel.contains { simd_dot(q-$0.a,$0.inward)<$0.margin }
                }
            }
            guard clear else { continue }
            batch.add("surface",p,start+0.08,yaw,w,1,run,tint,4,1,rise:grade*run,bank:slope*w)
        }
        // On garage plans the car apron bypasses the door. Carry the
        // narrow entrance walk out to the same curb, above the lawn.
        let entry = home.entryX
        if let garage = home.garageX {
            guard abs(garage-entry)>1.65+0.825 else { return }
            let y = base+bank*entry/width+0.155
            let roll = bank*1.65/width, cross = abs(roll)/2
            let landing = foundation+0.04 // HouseModel's level porch walk
            let gap = landing-(y+rise)
            // Keep a gentle walk at lawn grade. On higher foundations,
            // fit solid treads back from the porch, sizing the first
            // riser against the low edge of the cross-sloping walk.
            let tread = 0.32, limit = 0.175, grade = rise/depth
            var steps = 0
            while gap+cross+Double(steps)*tread*grade > Double(max(1,steps))*limit {
                steps += 1
                guard steps<=7, Double(steps)*tread<depth else { return }
            }
            let run = depth-Double(steps)*tread
            let start = curb+axis*entry
            batch.add("surface",start+n*(run/2),y,yaw,1.65,1,run,
                      0xd4c7ad,6,1,rise:grade*run,bank:roll)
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
        }
        guard depth>=4, home.seed & 3 != 0 else { return }
        // Span only the longer free side of the gate, with clearance
        // for someone stepping out of a car or walking up to the porch.
        let left = min(entry-1.45,home.garageX.map { $0-2.45 } ?? half)
        let right = max(entry+1.45,home.garageX.map { $0+2.45 } ?? -half)
        let side = left > -right ? -1.0:1.0
        let length = half+max(left,-right)-0.25
        guard length>=2.6 else { return }
        let x = side*(half-0.25-length/2)
        let p = curb+axis*x+n*1.7
        batch.add("block",p,base+bank*x/width+rise*1.7/depth-0.06,yaw,
                  length,0.91,0.62,0x48693c,0,1,bank:bank*length/width)
    }

    /// Derive the open ground from the assembled home's actual wall and
    /// projecting wing. Reserve the walk and any wider landing at the door.
    static func recesses(_ home:SiteModel,title:StreetCourt.Interval?) -> [(x:Double,width:Double,depth:Double)] {
        guard let wall = home.parts.first(where:{ $0.mesh=="block" && $0.kind==12 && $0.level==0 })
            else { return [] }
        let depth = home.depth/2+wall.position.y-wall.extent.y
        guard depth>=0.6 && depth<=home.depth else { return [] }
        var lo = max(-home.width/2,title?.lo ?? -home.width/2)
        var hi = min(home.width/2,title?.hi ?? home.width/2)
        var gate = 0.825
        for part in home.parts where part.y==0 && part.position.y-part.extent.y < depth-home.depth/2 {
            let x = part.position.x, r = part.extent.x
            if part.mesh=="residence" {
                if x<home.entryX { lo = max(lo,x+r) }
                else { hi = min(hi,x-r) }
            } else if part.mesh=="porch" || (part.mesh=="block" && part.height<0.2) {
                gate = max(gate,abs(x-home.entryX)+r)
            }
        }
        var strips = [(x:Double,width:Double,depth:Double)]()
        for (a,b) in [(lo,min(hi,home.entryX-gate)),(max(lo,home.entryX+gate),hi)] where b-a>=0.55 {
            strips.append(((a+b)/2,b-a,depth))
        }
        return strips
    }

    /// The enclosure follows the building width, but the planted ground
    /// continues out to the property line. A clipped foundation need not
    /// be centered on its title. Keep the approach in front of it clear.
    static func sides(center:Point,axis:Point,width:Double,depth:Double,spare:Double,
                      offset:Double,span:Double,seed:UInt32,paving:PavementSetbacks,
                      ground:(Point)->Double,blocked:(Point)->Bool,to batch:inout CivicBatch) {
        let normal = Point(-axis.y,axis.x), yaw = atan2(axis.y,axis.x)
        let extra = max(0,min(44.35,spare-0.30)), length = depth+extra
        let tint = [0x799456,0x799358,0x779052,0x799456][Int(seed%4)]
        for sign in [-1.0,1.0] {
            let w = (span-width)/2-sign*offset
            guard w>=0.55, w<=9 else { continue }
            let p = center+axis*(sign*(width+w)/2)+normal*(extra/2)
            let strip = PavementSetbacks.Pad(center:p,width:w,depth:length)
            guard let pad = paving.fit(strip,along:axis),
                  pad.width==w, pad.depth==length else { continue }
            let rise = ground(p+normal*(length/2))-ground(p-normal*(length/2))
            let bank = ground(p+axis*(w/2))-ground(p-axis*(w/2))
            guard hypot(rise/length,bank/w)<=0.05 else { continue }
            let level = ground(p)
            let steps = max(2,Int(ceil(length/5)))
            let clear = (0...steps).allSatisfy { i in
                let z = Double(i)/Double(steps)-0.5
                return [-0.5,0,0.5].allSatisfy { x in
                    let q = p+axis*(w*x)+normal*(length*z), h = ground(q)
                    return h>0.65 && abs(h-level-bank*x-rise*z)<0.05 && !blocked(q)
                }
            }
            guard clear else { continue }
            batch.add("surface",p,level+0.085-rise/2,yaw,w,1,length,tint,4,1,rise:rise,bank:bank)
            // Only the right-hand owner can plant the boundary. Leave an
            // open passage by the house and stop short of the rear gate.
            if sign>0 && w>=2.3 && extra>=7 && seed & 1 == 0 {
                let run = extra-2
                let hedge = p+axis*(w/2-0.4)+normal*(depth/2)
                batch.add("block",hedge,ground(hedge)-0.09-rise*run/(2*length),yaw,
                          0.62,1.22,run,0x52713f,0,1,rise:rise*run/length,bank:bank*0.62/w)
            }
        }
    }
}
