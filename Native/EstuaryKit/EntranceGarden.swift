import simd

/// A small mass of low shrubs beside a private entrance. Confine the
/// planting to the narrower of the built frontage and the original grant.
enum EntranceGarden {
    struct Shrub:Equatable {
        let point:Point
        let spread, height, base:Double
        let color:Int
    }

    static func fit(seed:UInt32,front:Point,axis:Point,halfWidth:Double,depth:Double,
                    landing:Double,ground:(Point)->Double,blocked:(Point)->Bool,
                    paved:(Point)->Bool) -> [Shrub] {
        let inner = landing/2+0.38
        guard depth>=3, halfWidth-inner>=2.65 else { return [] }
        let inward = Point(-axis.y,axis.x)
        var rng = CitySurvey.Random(state:seed ^ 0x4aa5768b)
        let first = rng.draw()<0.5 ? -1.0:1.0
        var result = [Shrub]()
        let both = halfWidth>=6 && depth>4 && rng.draw()<0.36
        for side in [first,-first] {
            let start = result.count
            // Short setbacks favour a group along the wall. Roomier
            // gardens can turn the planting partway down the walk.
            let offset = inner+0.78+rng.draw()*min(1.25,halfWidth-inner-2.65)
            let z = 1.05+0.35*rng.draw()
            let count = depth>4.3 ? 3:2
            for i in 0..<count {
                let r = 0.41+0.28*rng.draw()
                let x = offset+(i==1 ? 1.14:0)+0.18*rng.draw()
                let d = z+(i==2 ? 1.12:0)+0.20*rng.draw()
                guard x-r>inner, x+r<halfWidth-0.2, d-r>0.25, d+r<depth-0.85 else { continue }
                let p = front+axis*(x*side)-inward*d
                let level = ground(p), dx = axis*r, dz = inward*r
                let points = [p,p-dx-dz,p+dx-dz,p+dx+dz,p-dx+dz]
                guard level>0.65, points.allSatisfy({ !blocked($0) && !paved($0) &&
                       abs(ground($0)-level)<0.065 }) else { continue }
                let h = r*(1.55+0.45*rng.draw())
                result.append(Shrub(point:p,spread:r*1.76,height:h,base:level-h*0.21,
                    color:rng.draw()<0.5 ? 0x536f3e:0x7b914c))
            }
            if result.count-start<2 { result.removeLast(result.count-start) }
            if !result.isEmpty && !both { break }
        }
        return result
    }
}
