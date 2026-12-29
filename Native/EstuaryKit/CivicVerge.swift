import simd

/// Connect a hospital or campus to a side street through a planted court.
/// The main entrance and all service drives keep their original frontage.
enum CivicVerge {
    struct Walk {
        let start, axis: Point
        let run, level, rise: Double
        let gate: CivicSideGate
    }

    /// Continue the walk by the parents’ shelters when possible. A deep
    /// playground can have a row of shade trees beside that walk. In that
    /// case try a branch from the main entrance before the first tree.
    static func playgroundGates(_ model:SiteModel) -> [CivicSideGate] {
        let paths = model.parts.filter { $0.mesh=="surface" && $0.kind==52 && $0.position.x==0 }
        guard let cross = paths.first(where:{ $0.width>$0.depth }),
              let stem = paths.first(where:{ $0.depth>$0.width }) else { return [] }
        let front = -model.depth/2
        var result = [CivicSideGate]()
        for side in [-1.0,1] {
            for z in [cross.position.y,(front+cross.position.y)/2,front+4] {
                let atShelter = z==cross.position.y
                let path = atShelter ? cross:stem
                let from = path.width/2
                guard z-front>=3, abs(z-path.position.y)+1.1<=path.depth/2,
                      !model.parts.contains(where:{ part in
                          if part.mesh=="surface" && (part.kind==4 || part.kind==52) { return false }
                          return side*part.position.x+part.extent.x>from-0.25 &&
                                 abs(part.position.y-z)<part.extent.y+1.6
                      }) else { continue }
                result.append(.init(side:side,fromFront:z-front,
                    inset:model.width/2-from+0.02,lift:path.y+0.01))
                break
            }
        }
        return result
    }

    /// Probe farther into a wide garden when the curb falls beyond one
    /// HomeFrontage search radius. Prefer the larger of two school lawns.
    static func visitorWalk(_ site:FacilitySite, block:CitySurvey.Block, frontage:HomeFrontage,
                            ground:(Point)->Double, blocked:(Point)->Bool,
                            paving:PavementSetbacks = .init(),model:SiteModel? = nil) -> Walk? {
        let pad = site.pad
        var best: Walk?
        let gates = site.use == .playground ? playgroundGates(model ?? site.buildingPlan()):
            CivicSideGate.options(site,model:model)
        for gate in gates {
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
            guard run>=4, run<=edge-0.8, site.use == .hospital || site.use == .playground || run<=36 else { continue }
            if site.use == .playground {
                let inset = gate.inset
                let inner = start-out*(inset/2)
                let checks = max(1,Int(ceil(inset/2)))
                guard (0...checks).allSatisfy({ i in
                    let p = start-out*(inset*Double(i)/Double(checks))
                    return [-gate.width/2,0,gate.width/2].allSatisfy { !blocked(p+pad.normal*$0) }
                }), let strip = paving.fit(.init(center:inner,width:inset,depth:gate.width),along:out),
                      strip.width==inset, strip.depth==gate.width else { continue }
            }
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
             .fire,.police,.playground,.pool,.baseball,.parking: break
        default: return
        }
        let pad = site.pad
        let lawn = pad.snowy ? 0xe2e8e9:pad.arid ? 0xa09a64:0x779556
        let reach = site.use == .hospital ? 96.0:36.0
        ParkVerge.emit(pad,block:block,frontage:frontage,ground:ground,blocked:lawnBlocked,to:&batch,
                       tint:lawn,reach:(site.use == .parking || site.use == .playground) ? nil:reach)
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

        if site.use == .parking && (block.field.density>0.55 || block.field.jobs>0.5) {
            for tree in ParkingGrove.trees(site,lot:lot,existing:grove,clear:clear) {
                let size = tree.radius*2
                batch.add(pad.snowy ? "spruce":"crown",tree.point,ground(tree.point)-0.15,
                          Double(tree.key%32)*0.2,size,size*1.45,size,tree.key&16==0 ? 0x527741:0x698747,9)
            }
        }

        // Keep existing shade trees. Fit a single bench and planting beds
        // beside the visitor walk only after the canopy is known.
        if site.use == .hospital || site.use == .playground, let w = walk,
           let rest = landing(w,pad:pad,grove:grove,paving:paving,ground:ground,clear:clear,
                              playground:site.use == .playground ? model:nil) {
            var seat = SiteModel(width:7,depth:3.4,seed:pad.seed)
            seat.box(0,0,-0.62,7,0.62,3.4,0xd8cbb0,52)
            seat.part("bench",0,0.63,0,2.5,1.1,0.94,0x84593c,0,1,.pi)
            for x in [-2.6,2.6] {
                seat.box(x,0.42,0,1.54,0.36,2.14,0xb0a187)
                seat.box(x,0.42,0.36,1.24,0.42,1.84,pad.arid ? 0x888640:0x587944)
            }
            seat.emit(to:&batch,center:rest.center,yaw:rest.yaw,datum:rest.level,
                      gradeX:rest.grade.x,gradeZ:rest.grade.y,minimumLevel:1)
            if site.use == .playground,
               let tree = benchTree(rest,walk:w,pad:pad,facing:site.facing,playground:model,
                                    grove:grove,clear:clear) {
                batch.add("crown",tree.point,tree.level,rest.yaw,4.2,6.7,4.2,0x638243,9,1)
            }
        } else if let w = walk, w.run>10 {
            // Short and constrained walks can still fit the original bench.
            let seat = w.start+w.axis*min(10,w.run/2)+pad.normal*2
            if clear(seat,1.8) && !grove.contains(where:{ simd_distance(seat,$0.point)<1.8+$0.radius }) {
                batch.add("bench",seat,ground(seat)+0.10,pad.yaw,2.5,1.1,1,0x84593c,0,1)
            }
        }
    }

    struct Landing {
        let center, grade: Point
        let yaw, level: Double
    }

    /// Grow one tree from the sunnier end planter of an inner play-area
    /// bench. The trunk stays beside the seat, outside the sight line over
    /// the walk. Allow for the irregular outline of the 4.2 m crown.
    static func benchTree(_ rest:Landing, walk:Walk, pad:PublicSpace, facing:Double,
                          playground:SiteModel, grove:[(point:Point,radius:Double)],
                          clear:(Point,Double)->Bool) -> (point:Point,level:Double)? {
        guard simd_dot(rest.center-walk.start,walk.axis)<0 else { return nil }
        let u = Point(cos(rest.yaw),sin(rest.yaw)), v = Point(-u.y,u.x)
        let sunny = simd_dot(u,Point(0.5683,-0.4603))>0 ? 2.6 : -2.6
        let radius = 2.4, z = 0.92
        for x in [sunny,-sunny] {
            let p = rest.center+u*x+v*z
            let q = p-pad.center
            let local = -facing*Point(simd_dot(q,pad.axis),simd_dot(q,pad.normal))
            guard abs(local.x)+radius<=pad.width/2, abs(local.y)+radius<=pad.depth/2,
                  !playground.parts.contains(where:{ part in
                      let gap = simd_abs(local-part.position)-part.extent
                      return gap.x<radius && gap.y<radius
                  }),
                  !grove.contains(where:{ simd_distance($0.point,p)<$0.radius+radius+0.7 }),
                  clear(p,radius) else { continue }
            // Embed the trunk slightly in the existing 0.78 m shrub bed.
            return (p,rest.level+rest.grade.x*x+rest.grade.y*z+0.64)
        }
        return nil
    }

    /// One long edge shares the path's exact height and crossfall.
    /// On playgrounds try the inner length of the walk near the equipment
    /// before the street verge. Negative runs are on the surveyed pad.
    static func landing(_ walk:Walk,pad:PublicSpace,grove:[(point:Point,radius:Double)],
                        paving:PavementSetbacks,ground:(Point)->Double,
                        clear:(Point,Double)->Bool, playground:SiteModel? = nil) -> Landing? {
        guard abs(pad.gradeZ)<=0.02 else { return nil }
        let offset = walk.gate.width/2+1.7
        let direction = simd_dot(walk.axis,pad.axis)<0 ? -1.0:1.0
        var runs = [Double]()
        if playground != nil {
            // Keep the whole seven-metre seat bay on one grade.
            for r in stride(from:4-walk.gate.inset,through:-4,by:3) { runs.append(r) }
        }
        if walk.run>=15 { runs += [min(12,walk.run/2),walk.run*0.62] }
        for run in runs {
            let slope = run<0 ? pad.gradeX*direction:walk.rise/walk.run
            guard abs(slope)<=0.035 else { continue }
            // Face the play area first. The gate side is in model space.
            let first = run<0 ? -walk.gate.side*direction:1.0
            for side in [first,-first] {
                let u = pad.axis*side, v = pad.normal*side
                let center = walk.start+walk.axis*run+v*offset
                let local = simd_dot(center-pad.center,pad.normal)
                if run<0, let yard = playground {
                    let at = Point(walk.gate.side*(pad.width/2+run),-first*local)
                    guard !yard.parts.contains(where:{ part in
                        let gap = simd_abs(part.position-at)-part.extent
                        return gap.x<3.9 && gap.y<2.1
                    }) else { continue }
                }
                guard abs(local)+1.7<=pad.depth/2, clear(center,4),
                      !grove.contains(where:{ simd_distance(center,$0.point)<4+$0.radius }),
                      let fit = paving.fit(.init(center:center,width:7,depth:3.4),along:u),
                      fit.width==7,fit.depth==3.4 else { continue }
                let grade = Point(slope*simd_dot(walk.axis,u),pad.gradeZ*side)
                let level = walk.level+slope*run+grade.y*offset
                var valid = true
                for x in [-3.5,0,3.5] {
                    for z in [-1.7,0,1.7] {
                        let p = center+u*x+v*z
                        let lift = level+grade.x*x+grade.y*z-ground(p)
                        if lift<0.13 || lift>0.55 || !clear(p,0) { valid = false }
                    }
                }
                if valid { return Landing(center:center,grade:grade,yaw:atan2(u.y,u.x),level:level) }
            }
        }
        return nil
    }
}
