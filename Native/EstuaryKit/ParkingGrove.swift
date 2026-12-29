import simd

/// Shade a single pocket of the rear lawn. Work from the surveyed sidewalk,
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
        // Sidewalk clusters fan into the lawn, leaving open space between
        // the crowns and the parking bays, side walk, and its bench.
        let offsets:[(Double,Double)] = [(0,0),(-9,1),(9,-1),(4,8),(-6,9),(-17,-1),(17,2)]
        for (along,inset) in offsets {
            let radius = 2.4+1.3*rng.draw()
            let x = along+(rng.draw()-0.5)*2.5, z = inset+(rng.draw()-0.5)*3
            let p = pocket.center+pocket.axis*x+pocket.inward*z
            guard simd_dot(p-rear,back)>=radius+5,
                  abs(simd_dot(p-rear,pad.axis))+radius<=pad.width/2,
                  !existing.contains(where:{ simd_distance($0.point,p)<$0.radius+radius+1 }),
                  !result.contains(where:{ simd_distance($0.point,p)<$0.radius+radius+1 }),
                  clear(p,max(3.5,radius)) else { continue }
            result.append(Tree(point:p,radius:radius,key:planKey(p,pad.seed)))
        }
        return result.count>=3 ? result:[]
    }
}
