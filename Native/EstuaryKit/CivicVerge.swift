import simd

/// A visitor can reach a hospital from the side street through a planted
/// court. This takes no frontage away from the main ambulance entrance.
enum CivicVerge {
    struct Walk {
        let start, axis: Point
        let run, level, rise: Double
    }

    /// The visitor lot in HospitalModel is on the positive local X side.
    /// Prefer the middle of its paved edge. Probe farther into a wide
    /// garden when the curb falls beyond one HomeFrontage search radius.
    static func visitorWalk(_ site:FacilitySite, block:CitySurvey.Block, frontage:HomeFrontage,
                            ground:(Point)->Double, blocked:(Point)->Bool) -> Walk? {
        guard site.use == .hospital else { return nil }
        let pad = site.pad, out = pad.axis * -site.facing
        for along in [0.5,0.25,0.75] {
            let z = site.facing*(pad.depth/2-12-min(pad.depth-15,48)*along)
            let start = pad.point(-site.facing*pad.width/2,z)
            let level = pad.height(-site.facing*pad.width/2,z)+0.05
            var edge = Double.infinity, road: Int?
            for i in block.outline.indices {
                let b = block.outline[i], a = block.outline[(i+block.outline.count-1)%block.outline.count]
                let v = b.p-a.p, n = Point(v.y,-v.x)
                let dot = simd_dot(n,out)
                guard dot>0.001 else { continue }
                let t = simd_dot(n,a.p-start)/dot
                if t<edge { edge = t; road = b.incoming }
            }
            guard let road, edge>=8, edge<=96 else { continue }
            let offset = max(0,edge-24)
            guard let gap = frontage.gap(road,from:start+out*offset,inward:-out,width:2.6) else { continue }
            let run = offset+gap
            guard run>=4, run<=edge-0.8 else { continue }
            let rise = ground(start+out*run)+0.20-level
            guard abs(rise)<=run*0.05 else { continue }
            let steps = Int(ceil(run/3))
            let clear = (0...steps).allSatisfy { k in
                let t = Double(k)/Double(steps), p = start+out*(run*t)
                if site.avenueTrees.contains(where:{ simd_distance_squared($0,p)<21 }) { return false }
                for side in [-1.3,0,1.3] {
                    let q = p+pad.normal*side, h = ground(q), lift = level+rise*t-h
                    if blocked(q) || h<0.6 || lift<0.13 || lift>0.55 { return false }
                }
                return true
            }
            if clear { return Walk(start:start,axis:out,run:run,level:level,rise:rise) }
        }
        return nil
    }

    static func emit(_ site:FacilitySite, block:CitySurvey.Block, frontage:HomeFrontage,
                     ground:(Point)->Double, blocked:(Point)->Bool, to batch:inout CivicBatch,paving:PavementSetbacks) {
        switch site.use {
        case .hospital,.university,.hotel,.elementary,.middle,.high,.library: break
        default: return
        }
        let pad = site.pad
        let lawn = pad.snowy ? 0xe2e8e9:pad.arid ? 0xa09a64:0x779556
        let reach = site.use == .hospital ? 96.0:36.0
        ParkVerge.emit(pad,block:block,frontage:frontage,ground:ground,blocked:blocked,to:&batch,
                       tint:lawn,reach:reach)
        let walk = visitorWalk(site,block:block,frontage:frontage,ground:ground,blocked:blocked)
        if let w = walk {
            let rise = pad.gradeX * -site.facing * 3
            batch.add("surface",w.start-w.axis*1.5,w.level-rise,-atan2(w.axis.x,w.axis.y),
                      2.6,1,3.02,0xe3d2ae,52,rise:rise,bank:site.facing*pad.gradeZ*2.6)
            batch.add("surface",w.start+w.axis*w.run/2,w.level,-atan2(w.axis.x,w.axis.y),
                      2.6,1,w.run+0.12,0xe3d2ae,52,rise:w.rise)
        }

        // Side lawns never enter the main drop-off or the campus drive.
        // Leave room for the entire crown, including at acute corners.
        let lot = ParkVerge.boundary(block,frontage:frontage)
        guard lot.count>=3 else { return }
        func clear(_ p:Point,_ radius:Double) -> Bool {
            for i in lot.indices {
                let a = lot[(i+lot.count-1)%lot.count].p, v = lot[i].p-a
                if simd_dot(p-a,Point(-v.y,v.x)) < radius*simd_length(v) { return false }
            }
            for u in [Point.zero,pad.axis,-pad.axis,pad.normal,-pad.normal] {
                let q = p+u*radius
                if blocked(q) || paving.contains(q) || ground(q)<0.6 || abs(ground(q)-ground(p))>radius*0.07 { return false }
            }
            return !site.avenueTrees.contains { simd_distance($0,p)<3+radius }
        }
        if let w = walk, w.run>10 {
            let seat = w.start+w.axis*min(10,w.run/2)+pad.normal*2
            if clear(seat,1.8) {
                batch.add("bench",seat,ground(seat)+0.10,pad.yaw,2.5,1.1,1,0x84593c,0,1)
            }
        }
        let count = max(1,Int(pad.depth/10))
        for side in [-1.0,1] {
            for j in 0..<count {
                let z = pad.depth*((Double(j)+0.5)/Double(count)-0.5)
                for x in stride(from:5.0,through:reach-3,by:12) {
                    let key = planKey(pad.point(side*(pad.width/2+x),z),pad.seed)
                    if x>10 && key%3==0 { continue }
                    let dx = x>10 ? Double((key>>6)%64)/12-2.6:0
                    let along = x>10 ? z+Double((key>>12)%32)/9-1.7:z
                    let p = pad.point(side*(pad.width/2+x+dx),along)
                    if let w = walk, side == -site.facing, abs(simd_dot(p-w.start,pad.normal))<6 { continue }
                    guard clear(p,3.5) else { continue }
                    let size = 5+Double(key%15)/10
                    batch.add(pad.snowy ? "spruce":"crown",p,ground(p)-0.15,Double(key%32)*0.2,
                              size,size*1.45,size,key&16==0 ? 0x527741:0x698747,9)
                }
            }
        }
    }
}
