import simd

/// A vacant title may become a neighbourhood common only after other
/// blocks have actually built its streets. Neither a speculative subdivision
/// nor the fringe of an incomplete neighbourhood qualifies.
enum BlockGreen {
    static func fit(_ block:CitySurvey.Block, paving:PavementSetbacks,
                    setback:(Int)->Double, ground:(Point)->Double, blocked:(Point)->Bool) -> PublicSpace? {
        let f = block.field, poly = block.outline
        guard f.density>=0.58, f.jobs>=0.18, !block.industry, poly.count>=3,
              !blocked(block.center) else { return nil }
        var edges = [PublicSpace.Edge]()
        var enclosed = 0
        for i in poly.indices {
            let a = poly[(i+poly.count-1)%poly.count].p, b = poly[i].p
            let run = simd_length(b-a)
            guard run>0.1 else { return nil }
            let u = (b-a)/run, n = Point(-u.y,u.x)
            let count = max(3,Int(ceil(run/13)))
            var margin = setback(poly[i].incoming)/2+4
            var hits = 0
            for j in 0..<count {
                let p = a+u*(run*(Double(j)+0.5)/Double(count))
                if paving.contains(p) || paving.contains(p-n*5) || paving.contains(p+n*5) { hits += 1 }
            }
            if hits*4>=count*3 { enclosed += 1 }
            // Sample the middle, away from intersections. A crossing
            // street at either corner must not set the whole setback.
            if poly.count>3 {
                let mid = (a+b)*0.5
                for t in stride(from:16.0,through:margin-1.8,by:-1) where paving.contains(mid+n*t) {
                    margin = t+1.8
                    break
                }
            }
            edges.append(.init(a:a,b:b,margin:margin))
        }
        // A cut corner may have been retired when two folded streets
        // became a tee. Rectangles and triangles still need every side.
        guard enclosed>=poly.count-(poly.count>=5 ? 1:0) else { return nil }
        func fitAt(_ center:Point) -> PublicSpace? {
            PublicSpace.fit(edges,center:center,seed:block.seed,jobs:f.jobs,density:f.density,
                            ground:ground,blocked:blocked)
        }
        var fit = fitAt(block.center)
        if fit==nil, poly.count==3, let end = edges.min(by:{
            simd_distance_squared($0.a,$0.b)<simd_distance_squared($1.a,$1.b)
        }) {
            // Most buildable ground on a taper lies near its broad end.
            let direction = (end.a+end.b)*0.5-block.center
            // The best orientation may change from square to oblong
            // over a single metre. Sample the wide half of the median.
            let steps = max(1,min(48,Int(ceil(simd_length(direction)*0.4))))
            for i in 0...steps {
                let t = 0.35+0.4*Double(i)/Double(steps)
                if let candidate = fitAt(block.center+direction*t) {
                    fit = candidate
                    break
                }
            }
        }
        func clearPad(_ pad:PublicSpace) -> Bool {
            guard let dry = paving.fit(.init(center:pad.center,width:pad.width,depth:pad.depth),
                                       along:pad.axis) else { return false }
            return dry.width==pad.width && dry.depth==pad.depth
        }
        // If a street has swung in at a corner, regrade a smaller park
        // instead of clipping a finished field or extending onto the walk.
        if let original = fit, !clearPad(original) {
            edges = edges.map { .init(a:$0.a,b:$0.b,margin:$0.margin+4) }
            fit = fitAt(original.center)
        }
        guard let pad = fit, clearPad(pad) else { return nil }

        // Follow the gate axes to real walks instead of extending the
        // rectangle all the way to a parcel boundary on the survey.
        var exits = [Double]()
        var gates = 0
        for (i,v) in [pad.axis,-pad.axis,pad.normal,-pad.normal].enumerated() {
            let start = (i<2 ? pad.width:pad.depth)*0.5
            let cross = Point(-v.y,v.x)*1.35
            var length = start
            while length<start+80 {
                let p = pad.center+v*length
                if blocked(p) || blocked(p-cross) || blocked(p+cross) { break }
                if edges.contains(where:{ simd_dot(p-$0.a,Point($0.a.y-$0.b.y,$0.b.x-$0.a.x))<0 }) { break }
                if paving.contains(p) {
                    exits.append(length+1.35)
                    gates += 1
                    break
                }
                length += 0.5
            }
            if exits.count != i+1 { exits.append(start) }
        }
        guard gates>=3 else { return nil }
        // Plazas belong to high-employment streets. Keep most sites
        // permeable, including larger lawns on residential blocks.
        let use:PublicSpace.Use
        if f.jobs>0.56 && pad.width*pad.depth<9000 && pad.depth>30 && block.seed%5<2 {
            use = .square
        } else if pad.use == .tennis || pad.use == .basketball {
            use = pad.use
        } else {
            use = .garden
        }
        return PublicSpace(center:pad.center,axis:pad.axis,width:pad.width,depth:pad.depth,
                           datum:pad.datum,gradeX:pad.gradeX,gradeZ:pad.gradeZ,use:use,
                           seed:pad.seed,town:nil,snowy:false,arid:false,exits:exits)
    }
}
