import simd

/// Shade separated pockets of the rear lawn. Work from the surveyed sidewalk,
/// which may meet the parking aisles at a pronounced angle.
enum ParkingGrove {
    struct Tree:Equatable {
        let point:Point
        let radius:Double
        let key:UInt32
    }

    static func trees(_ site:FacilitySite, lot:CitySurvey.Polygon,
                      existing:[(point:Point,radius:Double)],
                      clear:(Point,Double)->Bool) -> [Tree] {
        let pad = site.pad
        guard site.use == .parking, pad.town == nil, pad.width>=40,
              site.sideAccess == nil, site.parkingEntrance == nil, lot.count>=3 else { return [] }
        let back = -site.facing*pad.normal
        let rear = pad.center+back*(pad.depth/2)
        var rng = CitySurvey.Random(state:pad.seed ^ 0x768eaf63)
        let flank = pad.width*(rng.draw()-0.5)*0.52
        var best:(center:Point,axis:Point,inward:Point,score:Double)?
        for i in lot.indices {
            let a = lot[(i+lot.count-1)%lot.count].p, v = lot[i].p-a
            let length = simd_length(v)
            guard length>=24 else { continue }
            let axis = v/length, inward = Point(-axis.y,axis.x)
            guard simd_dot(inward,back) < -0.55 else { continue }
            // Prefer deep grass over a narrow strip between two curbs.
            let count = max(1,Int(length/9))
            for j in 0..<count {
                let t = (Double(j)+0.5)/Double(count)
                let p = a+v*t+inward*7
                let x = simd_dot(p-rear,pad.axis), depth = simd_dot(p-rear,back)
                guard depth>=12, abs(x)<pad.width/2-4 else { continue }
                let score = min(32,depth)-abs(x-flank)*0.75
                if score>(best?.score ?? -Double.infinity), clear(p,4) {
                    best = (p,axis,inward,score)
                }
            }
        }
        guard let pocket = best else { return [] }
        var result = [Tree]()
        func plant(_ p:Point, radius:Double, limit:Double) {
            guard simd_dot(p-rear,back)>=radius+5,
                  abs(simd_dot(p-rear,pad.axis))+radius<=limit,
                  !existing.contains(where:{ simd_distance($0.point,p)<$0.radius+radius+1 }),
                  !result.contains(where:{ simd_distance($0.point,p)<$0.radius+radius+1 }),
                  clear(p,max(3.5,radius)) else { return }
            result.append(Tree(point:p,radius:radius,key:planKey(p,pad.seed)))
        }
        // Sidewalk clusters fan into the lawn, leaving open space between
        // the crowns and the parking bays, side walk, and its bench.
        let offsets:[(Double,Double)] = [(0,0),(-9,1),(9,-1),(4,8),(-6,9),(-17,-1),(17,2)]
        for (along,inset) in offsets {
            let radius = 2.4+1.3*rng.draw()
            let x = along+(rng.draw()-0.5)*2.5, z = inset+(rng.draw()-0.5)*3
            let p = pocket.center+pocket.axis*x+pocket.inward*z
            plant(p,radius:radius,limit:pad.width/2)
        }
        guard result.count>=3 else { return [] }

        // A splayed street can leave a broad wedge well beyond the ends
        // of the parking rows. Explore one more group, keeping an opening
        // between canopies and staying behind all transverse walks.
        var other:(center:Point,axis:Point,inward:Point,limit:Double,score:Double)?
        for i in lot.indices {
            let a = lot[(i+lot.count-1)%lot.count].p, b = lot[i].p
            let length = simd_distance(a,b)
            guard length>=28 else { continue }
            let u = (b-a)/length, n = Point(-u.y,u.x)
            guard simd_dot(n,back) < -0.2 else { continue }
            let reach = max(abs(simd_dot(a-rear,pad.axis)),abs(simd_dot(b-rear,pad.axis)))
            // Leave room near the junction for the side verge and its trees.
            let limit = max(pad.width/2,min(reach-20,pad.width/2+48))
            let count = min(20,Int(length/10))
            for j in 0..<count {
                let t = (Double(j)+0.5)/Double(count)
                let p = a+(b-a)*t+n*(9+4*rng.draw())
                let depth = simd_dot(p-rear,back)
                guard depth>=16, abs(simd_dot(p-rear,pad.axis))+6<=limit else { continue }
                let separation = result.reduce(Double.infinity) {
                    min($0,simd_distance($1.point,p)-$1.radius)
                }
                guard separation>=16 else { continue }
                let score = min(separation,38)+min(depth,38)*0.6
                if score>(other?.score ?? -Double.infinity), clear(p,4) {
                    other = (p,u,n,limit,score)
                }
            }
        }
        guard let group = other else { return result }
        let start = result.count
        let direction = rng.draw()<0.5 ? -1.0:1.0
        let span = 7+3*rng.draw()
        let spread = 6+4*rng.draw()
        let fan:[(Double,Double)] = [(0,0),(span,-2),(-span,2),(span/2,spread),
                                     (-span/2,spread+2),(span*1.8,4)]
        for (along,inset) in fan {
            let x = direction*along+2*rng.draw()-1
            let z = inset+3*rng.draw()-1.5
            let p = group.center+group.axis*x+group.inward*z
            guard !result.prefix(start).contains(where:{ simd_distance($0.point,p)<$0.radius+10 }) else { continue }
            plant(p,radius:2.1+1.7*rng.draw(),limit:group.limit)
        }
        if result.count<start+3 { result.removeLast(result.count-start) }
        return result
    }
}
