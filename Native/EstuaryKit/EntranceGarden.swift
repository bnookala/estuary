import simd

/// A small mass of low shrubs beside a private entrance. Confine the
/// planting to the narrower of the built frontage and the original grant.
enum EntranceGarden {
    struct Shrub:Equatable {
        let point:Point
        let spread, height, base:Double
        let color:Int

        /// A shorter crown breaks up the outline on one shoulder. Size it
        /// from the same square sampled by fit, including the irregular
        /// crown mesh's 0.51 radial scale. No second planting site is needed.
        func companion(yaw:Double) -> Shrub {
            let key = planKey(point,0x3de612bb)
            let axis = Point(cos(yaw),sin(yaw)), inward = Point(-axis.y,axis.x)
            let diameter = spread*(0.46+0.014*Double(key & 7))
            let reach = spread/1.76-0.51*diameter-0.025
            let x = key & 8 == 0 ? -reach:reach
            // Favour the side facing the street, varying depth along the row.
            let depth = reach*(0.76+0.03*Double((key >> 4) & 7))
            let z = (key >> 7) & 3 == 0 ? depth : -depth
            let h = height*(0.44+0.025*Double((key >> 9) & 7))
            return Shrub(point:point+axis*x+inward*z,spread:diameter,height:h,
                         base:base+0.21*(height-h),color:color==0x536f3e ? 0x72874e:0x59713d)
        }
    }

    static func fit(seed:UInt32,front:Point,axis:Point,halfWidth:Double,depth:Double,
                    landing:Double,ground:(Point)->Double,blocked:(Point)->Bool,
                    paved:(Point)->Bool) -> [Shrub] {
        let inner = landing/2+0.38
        guard depth>=3, halfWidth-inner>=2.65 else { return [] }
        let inward = Point(-axis.y,axis.x)
        func site(_ x:Double,_ d:Double,_ r:Double,_ side:Double) -> (Point,Double)? {
            guard x-r>inner, x+r<halfWidth-0.2, d-r>0.25, d+r<depth-0.85 else { return nil }
            let p = front+axis*(x*side)-inward*d
            let level = ground(p), dx = axis*r, dz = inward*r
            let points = [p,p-dx-dz,p+dx-dz,p+dx+dz,p-dx+dz]
            guard level>0.65, points.allSatisfy({ !blocked($0) && !paved($0) &&
                   abs(ground($0)-level)<0.065 }) else { return nil }
            return (p,level)
        }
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
                guard let (p,level) = site(x,d,r,side) else { continue }
                let h = r*(1.55+0.45*rng.draw())
                result.append(Shrub(point:p,spread:r*1.76,height:h,base:level-h*0.21,
                    color:rng.draw()<0.5 ? 0x536f3e:0x7b914c))
            }
            if result.count-start<2 { result.removeLast(result.count-start) }
            if !result.isEmpty && !both { break }
        }
        // A longer wall sometimes carries a low border under its windows.
        // Finish the original groups first so their sites never depend on
        // how far the border can run before it encounters a crossing.
        var border = CitySurvey.Random(state:seed ^ 0x46a9f1b3)
        guard halfWidth>=7, depth>=3.6, let start = result.first,
              border.draw()<0.38 else { return result }
        let side = simd_dot(start.point-front,axis)<0 ? -1.0:1.0
        let group = result.filter { side*simd_dot($0.point-front,axis)>0 }
        var x = group.reduce(0.0) { max($0,side*simd_dot($1.point-front,axis)) }
        let count = border.draw()<0.5 ? 2:3
        var extra = [Shrub]()
        for _ in 0..<count {
            x += 0.97+0.16*border.draw()
            let d = 1.04+0.29*border.draw(), r = 0.49+0.13*border.draw()
            guard let (p,level) = site(x,d,r,side) else { break }
            let h = r*(1.38+0.26*border.draw())
            extra.append(Shrub(point:p,spread:r*1.76,height:h,base:level-h*0.21,color:start.color))
        }
        // Test the whole widened bed too, including the gaps between roots.
        // If it cannot lie flat and clear, keep the original compact bed.
        if extra.count>=2, EntrancePlot.fit(shrubs:group+extra,front:front,axis:axis,
            halfWidth:halfWidth,gap:depth,landing:landing,seed:seed,
            ground:ground,blocked:blocked,paved:paved,bedsOnly:true).contains(where:{ $0.bed }) {
            result.append(contentsOf:extra)
        }
        return result
    }
}
