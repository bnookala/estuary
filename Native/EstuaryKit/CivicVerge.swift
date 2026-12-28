import simd

/// Connect a hospital or campus to a side street through a planted court.
/// The main entrance and all service drives keep their original frontage.
enum CivicVerge {
    struct Walk {
        let start, axis: Point
        let run, level, rise: Double
        let gate: CivicSideGate
    }

    /// Probe farther into a wide garden when the curb falls beyond one
    /// HomeFrontage search radius. Prefer the larger of two school lawns.
    static func visitorWalk(_ site:FacilitySite, block:CitySurvey.Block, frontage:HomeFrontage,
                            ground:(Point)->Double, blocked:(Point)->Bool,
                            paving:PavementSetbacks = .init(),model:SiteModel? = nil) -> Walk? {
        let pad = site.pad
        var best: Walk?
        for gate in CivicSideGate.options(site,model:model) {
            let side = gate.side * -site.facing
            let out = pad.axis*side
            let z = site.facing*(pad.depth/2-gate.fromFront)
            let start = pad.point(side*pad.width/2,z)
            let level = pad.height(side*pad.width/2,z)+gate.lift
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
            guard let gap = frontage.gap(road,from:start+out*offset,inward:-out,width:gate.width) else { continue }
            let run = offset+gap
            guard run>=4, run<=edge-0.8, site.use == .hospital || run<=36 else { continue }
            let rise = ground(start+out*run)+0.20-level
            guard abs(rise)<=run*0.05 else { continue }
            let steps = Int(ceil(run/3))
            let clear = (0...steps).allSatisfy { k in
                let t = Double(k)/Double(steps), p = start+out*(run*t)
                if site.avenueTrees.contains(where:{ simd_distance_squared($0,p)<21 }) { return false }
                for side in [-gate.width/2,0,gate.width/2] {
                    let q = p+pad.normal*side, h = ground(q)
                    let lift = level+rise*t+side*pad.gradeZ-h
                    if run*(1-t)>4 && paving.contains(q) { return false }
                    if blocked(q) || h<0.6 || lift<0.13 || lift>0.55 { return false }
                }
                return true
            }
            if clear && run>(best?.run ?? 0) {
                best = Walk(start:start,axis:out,run:run,level:level,rise:rise,gate:gate)
                if site.use == .hospital { break }
            }
        }
        return best
    }

    static func emit(_ site:FacilitySite, model:SiteModel, block:CitySurvey.Block, frontage:HomeFrontage,
                     ground:(Point)->Double, blocked:(Point)->Bool, lawnBlocked:(Point)->Bool,
                     to batch:inout CivicBatch,paving:PavementSetbacks) {
        switch site.use {
        case .hospital,.university,.hotel,.elementary,.middle,.high,.library,
             .fire,.police,.playground,.pool,.baseball: break
        default: return
        }
        let pad = site.pad
        let lawn = pad.snowy ? 0xe2e8e9:pad.arid ? 0xa09a64:0x779556
        let reach = site.use == .hospital ? 96.0:36.0
        ParkVerge.emit(pad,block:block,frontage:frontage,ground:ground,blocked:lawnBlocked,to:&batch,
                       tint:lawn,reach:reach)
        let walk = visitorWalk(site,block:block,frontage:frontage,ground:ground,blocked:blocked,paving:paving,model:model)
        if let w = walk {
            let side = -site.facing*w.gate.side, inset = w.gate.inset, width = w.gate.width
            let rise = pad.gradeX*side*inset, bank = -side*pad.gradeZ*width
            batch.add("surface",w.start-w.axis*(inset/2),w.level-rise,-atan2(w.axis.x,w.axis.y),
                      width,1,inset+0.02,0xe3d2ae,52,rise:rise,bank:bank)
            batch.add("surface",w.start+w.axis*w.run/2,w.level,-atan2(w.axis.x,w.axis.y),
                      width,1,w.run+0.12,0xe3d2ae,52,rise:w.rise,bank:bank)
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
        // Retain a break in the canopy for the walk, a shady group near
        // each seat and open lawn between small groups of trees. Thin
        // neighbouring crowns by their actual spread after moving them.
        let count = max(1,Int(pad.depth/10))
        let spacing = pad.depth/Double(count)
        var grove = [(point:Point,radius:Double)]()
        func plant(side:Double, x:Double, z:Double, size:Double, key:UInt32, gap:Double) -> Bool {
            let radius = size/2, p = pad.point(side*(pad.width/2+x),z)
            if let w = walk, side == -site.facing*w.gate.side,
               abs(simd_dot(p-w.start,pad.normal))<6 { return false }
            guard x>=radius, x+radius<=reach, abs(z)+radius<=pad.depth/2,
                  !grove.contains(where:{simd_distance(p,$0.point)<radius+$0.radius+gap}),
                  clear(p,max(3.5,radius)) else { return false }
            grove.append((p,radius))
            batch.add(pad.snowy ? "spruce":"crown",p,ground(p)-0.15,Double(key%32)*0.2,
                      size,size*1.45,size,key&16==0 ? 0x527741:0x698747,9)
            return true
        }
        for side in [-1.0,1] {
            for j in 0..<count {
                let z = spacing*(Double(j)+0.5)-pad.depth/2
                let groupZ = spacing*(Double(j-j%3)+0.5)-pad.depth/2
                for x in stride(from:5.0,through:reach-3,by:12) {
                    let cell = pad.point(side*(pad.width/2+x),z)
                    let key = planKey(cell,pad.seed)
                    let nearWalk = walk.map { simd_distance($0.start,cell)<17 } ?? false
                    let group = planKey(pad.point(side*(pad.width/2+x),groupZ),pad.seed)
                    if !nearWalk && (group%5==0 || (x>10 && key%4==0)) { continue }
                    var rng = CitySurvey.Random(state:key ^ 0xaca36e9b)
                    let shift = (rng.draw()-0.5)*(x>10 ? 8:4)
                    let along = z+(rng.draw()-0.5)*6
                    _ = plant(side:side,x:x+shift,z:along,size:4.3+rng.draw()*3.2,key:key,gap:0.7)
                }
            }

            // A tapered parcel can lose an entire group where a row hits
            // the diagonal. Work back from the finished curb into empty
            // pockets only, leaving wider intervals around these small trees.
            let out = side*pad.axis
            let samples = max(1,Int(pad.depth/12))
            for j in 0..<samples {
                let step = pad.depth/Double(samples)
                let mid = (Double(j)+0.5)*step-pad.depth/2
                let key = planKey(pad.point(side*pad.width/2,mid),pad.seed ^ 0xb8ac3501)
                var rng = CitySurvey.Random(state:key)
                let z = mid+(rng.draw()-0.5)*step*0.52
                let base = pad.point(side*pad.width/2,z)
                let inset = 4.0+rng.draw()*4
                var x = reach-inset
                for i in lot.indices {
                    let a = lot[(i+lot.count-1)%lot.count].p, v = lot[i].p-a
                    let n = Point(v.y,-v.x), dot = simd_dot(n,out)
                    guard dot>0.001 else { continue }
                    x = min(x,(simd_dot(n,a-base)-inset*simd_length(n))/dot)
                }
                let size = 3.9+rng.draw()*1.9
                while x>=4 {
                    if plant(side:side,x:x,z:z,size:size,key:key,gap:4.5) { break }
                    x -= 9+rng.draw()*4
                }
            }
        }
    }
}
