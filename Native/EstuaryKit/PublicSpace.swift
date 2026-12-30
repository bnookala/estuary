import Foundation
import simd

/// Static public works share the kit meshes and the renderer's 1 km culling bins.
/// Keep small props in the near pass, separate from the city coverage bake.
struct CivicBatch {
    private struct Key: Hashable {
        let mesh: String
        let x, z, level: Int
    }
    private struct Instance {
        let origin, size, color, skew: SIMD4<Float>
    }
    private var order = [Key]()
    private var bins = [Key:[Instance]]()
    mutating func add(_ mesh:String, _ p:Point, _ y:Double, _ yaw:Double,
                      _ w:Double, _ h:Double, _ depth:Double, _ color:Int,
                      _ kind:Int = 0, _ level:Int = 0, rise:Double = 0, bank:Double = 0,
                      trim:SIMD2<Float> = .zero, phase:Float = 0) {
        let key = Key(mesh:mesh,x:Int(floor(p.x/1024)),z:Int(floor(p.y/1024)),level:level)
        if bins[key]==nil { order.append(key) }
        var rgb = SIMD4<Float>(Float(color>>16),Float(color>>8 & 255),Float(color & 255),0)/255
        rgb.w = phase
        bins[key,default:[]].append(Instance(
            origin:.init(Float(p.x),Float(y),Float(p.y),Float(yaw)),
            size:.init(Float(w),Float(h),Float(depth),Float(kind)),color:rgb,
            skew:.init(trim.x,trim.y,Float(rise),Float(bank))))
    }
    func write(to bytes:inout Data, directory d:inout Directory) {
        for key in order {
            let parts = bins[key]!
            let x=Float(key.x*1024+512),z=Float(key.z*1024+512)
            var extra:Float=0
            for p in parts {
                let diagonal=simd_length_squared(SIMD2(p.size.x,p.size.z))
                if diagonal>416*416 {
                    let deviation=max(abs(p.origin.x-x),abs(p.origin.z-z))
                    extra=max(extra,deviation+sqrt(diagonal)*0.5-720)
                }
            }
            d.draws.append(.init(x:x,z:z,mesh:key.mesh,
                                 level:key.level,offset:bytes.store(parts),count:parts.count,global:false,overhang:extra>0 ? extra:nil))
        }
    }
}

struct PublicSpace {
    enum Use: String, CaseIterable {
        case athletics, football, tennis, basketball, square, garden, allotments
    }
    struct Edge {
        let a, b: Point
        let margin: Double
    }
    let center, axis: Point
    let width, depth, datum, gradeX, gradeZ: Double
    let use: Use
    let seed: UInt32
    let town: Int?
    let snowy, arid: Bool
    var exits: [Double]
    var normal: Point { Point(-axis.y,axis.x) }
    var yaw: Double { atan2(axis.y,axis.x) }
    func point(_ x:Double,_ z:Double) -> Point { center+axis*x+normal*z }
    func height(_ x:Double,_ z:Double) -> Double { datum+gradeX*x+gradeZ*z }

    /// Inscribe a rectangular playing surface in the inward half planes of
    /// the surveyed streets. A concave walk can only use its common kernel.
    static func fit(_ edges:[Edge], center:Point, seed:UInt32, jobs:Double,
                    density:Double, town:Directory.Stop? = nil, ground:(Point)->Double,
                    blocked:(Point)->Bool) -> PublicSpace? {
        guard edges.count>=3, !blocked(center) else { return nil }
        var limits = [(Point,Double)]()
        for e in edges {
            let v = e.b-e.a, len = simd_length(v)
            guard len>0.02 else { return nil }
            let n = Point(-v.y,v.x)/len
            let room = simd_dot(center-e.a,n)-e.margin
            if room<12 { return nil }
            limits.append((n,room))
        }
        var w = 0.0, d = 0.0, u = Point(1,0)
        for (n,_) in limits {
            let a = Point(n.y,-n.x)
            for aspect in [1.0,1.38,1.67,2.05,2.55,3.1] {
                var b = min(62,99/aspect)
                for (v,r) in limits {
                    b = min(b,r/(abs(simd_dot(a,v))*aspect+abs(simd_dot(n,v))))
                }
                if 4*b*b*aspect>w*d { d = 2*b; w = d*aspect; u = a }
            }
        }
        guard w>=31, d>=22 else { return nil }
        let v = Point(-u.y,u.x)
        var obstructed = false
        func layout(_ w:Double,_ d:Double) -> PublicSpace? {
            let dx = u*w/2, dz = v*d/2
            let gx = (ground(center+dx)-ground(center-dx))/w
            let gz = (ground(center+dz)-ground(center-dz))/d
            let slope = hypot(gx,gz)
            guard slope<0.042 else { return nil }
            var low = Double.infinity, high = -Double.infinity
            let nx = max(2,Int(ceil(w/16))), nz = max(2,Int(ceil(d/16)))
            for i in 0...nx {
                for j in 0...nz {
                    let x = w*(Double(i)/Double(nx)-0.5), z = d*(Double(j)/Double(nz)-0.5)
                    let p = center+u*x+v*z, y = ground(p)
                    if blocked(p) { obstructed = true; return nil }
                    if y<0.6 && town?.i != 0 { return nil }
                    let h = y-x*gx-z*gz
                    low = min(low,h); high = max(high,h)
                }
            }
            guard high-low<1.35 else { return nil }
            var rng = CitySurvey.Random(state:seed ^ 0x479df921)
            let pick = rng.draw()
            let use: Use
            let sport = slope<0.017
            if sport && w>=175 && d>=98 && pick<0.87 { use = .athletics }
            else if sport && w>=94 && d>=57 && pick<0.55 { use = .football }
            else if jobs>0.47 && pick>0.69 { use = .square }
            else if (density<0.54 && pick>0.45) || (jobs<0.22 && pick>0.90) { use = .allotments }
            else if sport && w>=46 && d>=31 && pick<0.78 { use = .tennis }
            else if sport && w>=39 && d>=25 && pick<0.91 { use = .basketball }
            else { use = .garden }
            let exits = [u,-u,v,-v].map { direction -> Double in
                limits.compactMap { n,r -> Double? in
                    let k = -simd_dot(n,direction)
                    return k>0.001 ? (r+2.4)/k:nil
                }.min() ?? 0
            }
            return PublicSpace(center:center,axis:u,width:w,depth:d,datum:high+0.24,
                               gradeX:gx,gradeZ:gz,use:use,seed:seed,town:town?.i,
                               snowy:town?.geo=="snow",arid:town?.geo=="desert",exits:exits)
        }
        if let site = layout(w,d) { return site }
        // A road approach can clip a corner of the maximal rectangle but
        // still leave space for a full playing field. Recheck the complete
        // surface, keeping the original exits out to the block boundaries.
        guard obstructed, town==nil, w>=94, d>=57 else { return nil }
        for trim in [12.0,24,36,48,60] {
            for (x,z) in [(w-trim,d),(w,d-trim),(w-trim,d-trim)] where x>=94 && z>=57 {
                if let site = layout(x,z), site.use == .football || site.use == .athletics { return site }
            }
        }
        return nil
    }

    /// Reserve a walkable catchment for a recreation site. All sites compete
    /// against the same nearby candidates, independent of iteration order.
    static func winners(_ candidates:[(Int,Point,Double,Double)]) -> Set<Int> {
        var bins = [SIMD2<Int>:[Int]]()
        func key(_ p:Point) -> SIMD2<Int> { SIMD2(Int(floor(p.x/500)),Int(floor(p.y/500))) }
        for (i,c) in candidates.enumerated() { bins[key(c.1),default:[]].append(i) }
        var result = Set<Int>()
        outer: for (id,p,score,range) in candidates {
            let k = key(p)
            for x in -1...1 {
                for y in -1...1 {
                    guard let indices = bins[k &+ SIMD2(x,y)] else { continue }
                    for i in indices {
                        let (_,q,other,r) = candidates[i]
                        let spacing = max(range,r)
                        if simd_distance_squared(p,q)>=spacing*spacing { continue }
                        if other>score || (other==score && (q.x<p.x || (q.x==p.x && q.y<p.y))) {
                            continue outer
                        }
                    }
                }
            }
            result.insert(id)
        }
        return result
    }

    func emit(to out:inout CivicBatch, ground:(Point)->Double, blocked:(Point)->Bool) {
        var rng = CitySurvey.Random(state:seed)
        let w = width, d = depth
        func part(_ mesh:String, _ x:Double,_ z:Double,_ h:Double,_ a:Double,_ b:Double,_ c:Double,
                  _ tint:Int,_ kind:Int = 0,_ level:Int = 0,_ turn:Double = 0) {
            out.add(mesh,point(x,z),height(x,z)+h,yaw+turn,a,b,c,tint,kind,level)
        }
        func plate(_ x:Double,_ z:Double,_ a:Double,_ b:Double,_ color:Int,_ kind:Int) {
            out.add("surface",point(x,z),height(x,z)+0.082-gradeZ*b/2,yaw,a,1,b,color,kind,
                    rise:gradeZ*b,bank:gradeX*a)
        }
        let lawn = snowy ? 0xe2e8e9:arid ? 0x9c9c56:rng.draw()<0.5 ? 0x719349:0x769f59
        let paving = rng.draw()<0.5 ? 0xb4987b:0xaea99c
        let civic = use == .square
        // Shallow retaining face on the downhill side of a graded public site.
        out.add("block",center,datum-gradeZ*d/2-1.65,yaw,w,1.65,d,civic ? paving:lawn,civic ? 45:44,
                rise:gradeZ*d,bank:gradeX*w)
        // Continue the four gates through irregular leftover portions of
        // the city block. Match the promenade to the actual ground at its ends.
        for (i,dir) in [axis,-axis,normal,-normal].enumerated() {
            let side = Point(-dir.y,dir.x)
            let begin = (i<2 ? w:d)/2
            let length = exits[i]-begin
            if length<0.2 || length>175 { continue }
            let a = center+dir*begin
            let h = datum+gradeX*simd_dot(a-center,axis)+gradeZ*simd_dot(a-center,normal)
            let count = max(1,Int(ceil(length/11)))
            var y = h
            for j in 1...count {
                let p = a+dir*length*(Double(j)-0.5)/Double(count)
                if blocked(p) { break }
                let q = a+dir*length*Double(j)/Double(count)
                let next = max(ground(q)+0.15,blend(h,ground(q)+0.15,min(1,Double(j)*0.54)))
                out.add("surface",p,y,-atan2(dir.x,dir.y),2.6,1,length/Double(count)+0.10,0xd8c2a2,6,rise:next-y)
                if length>13 {
                    for k in [-1.0,1.0] {
                        let tree = p+side*k*5.2
                        if !blocked(tree) && simd_distance(q,center)<exits[i]-4 {
                            out.add(snowy ? "spruce":"crown",tree,ground(tree)-0.3,0,7.5,11,7.5,0x557443,9)
                        }
                    }
                }
                y = next
            }
        }
        let sportsSeed = planKey(center,seed ^ 0x823b23ea)
        var field = Point.zero
        switch use {
        case .athletics:
            field = Point(164,88)
            plate(0,0,field.x,field.y,0x458653,47)
            var track = SiteModel(width:w,depth:d,seed:sportsSeed)
            let stand = SiteModel.grandstand(width:68,depth:min(10,d/2-45),seed:sportsSeed)
            for sign in [-1.0,1.0] {
                let x = sign*52.5
                for k in [-3.66,3.66] { track.box(x,k,0.09,0.16,2.48,0.16,0xf7f4dc,0,1) }
                track.box(x,0,2.53,0.16,0.15,7.48,0xf7f4dc,0,1)
                track.append(stand,at:0,sign*(44.5+stand.depth/2),yaw:sign<0 ? .pi:0)
                for side in [-1.0,1.0] {
                    track.box(83.6*side,45.1*sign,0,0.38,14,0.38,0x69716e,0,1)
                    track.box(83.6*side,45.1*sign,14,2.5,1.2,0.45,0xe9ece0,0,1)
                }
            }
            track.emit(to:&out,center:center,yaw:yaw,datum:datum,gradeX:gradeX,gradeZ:gradeZ)
        case .football,.tennis,.basketball:
            let model: SiteModel
            if use == .football {
                model = .football(width:min(109,w-10),depth:min(71,d-9),seed:sportsSeed)
            } else {
                let tennis = use == .tennis
                let run = tennis ? 36.0:32.0
                let a = run*min(2,max(1,floor((w-7)/run)))
                let b = 18*min(tennis ? 4:2,max(1,floor((d-7)/18)))
                model = tennis ? .tennis(width:a,depth:b,seed:sportsSeed):.basketball(width:a,depth:b,seed:sportsSeed)
            }
            field = Point(model.width,model.depth)
            model.emit(to:&out,center:center,yaw:yaw,datum:datum,gradeX:gradeX,gradeZ:gradeZ)
        case .square,.garden:
            let r = min(d*0.33,16.0)
            field = Point(r+6,r+6)
            part("drum",0,0,0.1,r,0.65,r,0xd9cdb0)
            part("drum",0,0,0.77,r-1,0.1,r-1,civic ? 0x589898:0x566f43)
            if civic { part("spire",0,0,0.91,1.35,6,1.35,0xe4dbca) }
            else { part("crown",0,0,0.42,9,14,9,0x58703b,9) }
        case .allotments:
            field = Point(w-11,d-11)
            plate(0,0,field.x,field.y,0x746442,50)
            for sign in [-1.0,1.0] {
                part("residence",sign*(field.x/2-3),-field.y/2+2,0.1,5,3.6,3.7,0x7e5142,41)
            }
        }
        if use == .athletics { field.y = d }
        let terraces = ParkTerrace.fit(self,blocked:blocked)
        for terrace in terraces { terrace.emit(self,to:&out) }
        // Leave the paths to all four entrances clear of planting.
        let amount = min(86,Int(w*d/(civic ? 310:127)))
        for _ in 0..<amount {
            let x = (rng.draw()-0.5)*(w-4), z = (rng.draw()-0.5)*(d-4)
            if abs(x)<3.7 || abs(z)<3.7 || (abs(x)<field.x/2+2 && abs(z)<field.y/2+2) { continue }
            if abs(abs(x)-w/2+3)<1.7 || abs(abs(z)-d/2+3)<1.7 { continue }
            let tree = snowy ? "spruce":arid ? "fanpalm":"crown"
            let h = 6.0+rng.draw()*8.5
            let tint = snowy ? 0x9baea0:rng.draw()<0.4 ? 0x456635:0x738943
            // Consume the original angle even if this crown would cut
            // through a canopy. Preserve the rest of the park's trees.
            let angle = rng.draw()*6
            if terraces.contains(where:{ $0.intersectsTree(Point(x,z),diameter:h*0.69) }) { continue }
            part(tree,x,z,-0.06,h*0.69,h,h*0.69,tint,9,0,angle)
        }
        if use == .athletics { return }
        for k in [-1.0,1.0] {
            part("bench",k*w*0.23,d/2-1.4,0.01,2.5,1.15,0.86,0x805a40,0,1)
            part("bench",k*w*0.23,-d/2+1.4,0.01,2.5,1.15,0.86,0x805a40,0,1,.pi)
        }
    }
}
