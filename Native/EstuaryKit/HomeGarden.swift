import simd

/// A surviving detached house in a dense row keeps a planted setback.
/// The original apron already leads to either the porch or the garage.
enum HomeGarden {
    static func emit(front:Point,axis:Point,width:Double,home:SiteModel,foundation:Double,
                     road:Int,frontage:HomeFrontage,paving:PavementSetbacks,
                     parcel:[BlockFrontage.Wall],ground:(Point)->Double,
                     blocked:(Point)->Bool,to batch:inout CivicBatch) {
        let n = Point(-axis.y,axis.x), half = width/2
        guard width>=7, abs(home.entryX)+0.83<=half else { return }
        // A street rebuilt at an angle may meet one corner before the
        // other. Only fit a rectangular lawn to nearly parallel curbs.
        func reach(_ x:Double) -> Double? {
            frontage.gap(road,from:front+axis*x,inward:n,width:0.35).map { $0-0.35 }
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
        for a in [-0.5,-0.25,0,0.25,0.5] {
            for b in [-0.5,0,0.5] {
                let q = mid+axis*(width*a)+n*(depth*b), h = ground(q)
                guard h>0.65, abs(h-level-bank*a-rise*b)<0.033, !blocked(q),
                      !parcel.contains(where:{ simd_dot(q-$0.a,$0.inward)<$0.margin-0.45 }) else { return }
            }
        }
        let yaw = atan2(axis.y,axis.x), base = level-rise/2
        let tint = [0x749052,0x789455,0x718d51,0x799358][Int((home.seed>>4)%4)]
        batch.add("surface",mid,base+0.08,yaw,width,1,depth,tint,4,1,rise:rise,bank:bank)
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
}
