import simd

/// Optional aerial detail. Each 1,024 m page contains 128² two-bit material
/// indices. Only developed pages exist. The first 32² words are page offsets
/// (zero means empty). Upload the result directly to flightSurface.
struct FlightLots {
    static let pages = 32, side = 128, step = 8.0
    private(set) var words = [UInt32]()

    /// Order encodes paint priority. Unmarked cells leave the survey unchanged.
    /// Road priority keeps shared streets clear regardless of block traversal.
    enum Material: UInt32 { case shade = 1, roof, road }

    mutating func mark(_ p: Point, axis: Point, length: Double, width: Double, material: Material) {
        let size = Self.pages*Self.side
        let c = p/Self.step + Double(size-1)/2
        let normal = Point(-axis.y,axis.x)
        let half = Point(length,width)/(2*Self.step)
        let extent = simd_abs(axis)*half.x + simd_abs(normal)*half.y
        let x0 = max(0,Int(ceil(c.x-extent.x))), x1 = min(size-1,Int(floor(c.x+extent.x)))
        let y0 = max(0,Int(ceil(c.y-extent.y))), y1 = min(size-1,Int(floor(c.y+extent.y)))
        guard x0<=x1 && y0<=y1 else { return }
        if words.isEmpty { words = .init(repeating:0,count:Self.pages*Self.pages) }
        for y in y0...y1 {
            for x in x0...x1 {
                let delta = Point(Double(x),Double(y))-c
                guard abs(simd_dot(delta,axis))<=half.x, abs(simd_dot(delta,normal))<=half.y else { continue }
                let page = (y/Self.side)*Self.pages+x/Self.side
                if words[page]==0 {
                    words[page] = UInt32(words.count)
                    words.append(contentsOf:repeatElement(0,count:Self.side*Self.side/16))
                }
                let i = Int(words[page])+((y%Self.side)*Self.side+x%Self.side)/16
                let shift = UInt32((x%16)*2)
                let old = words[i]
                if ((old >> shift) & 3) < material.rawValue {
                    words[i] = (old & ~(3 << shift)) | (material.rawValue << shift)
                }
            }
        }
    }

    /// Use the survey's frontage subdivision without invoking the house mesh,
    /// traffic or prop generators. These are representative aerial footprints.
    mutating func row(_ p: Point, axis: Point, length: Double, width: Double,
                      seed: UInt32, density: Double, industry: Bool) {
        guard length>10 else { return }
        let n = Point(-axis.y,axis.x)
        let pitch = industry ? 52 : 31-10*density
        let grants = CitySurvey.frontage(length,pitch:pitch,pressure:industry ? 0.21:0.12*density,seed:seed)
        for grant in grants {
            var rng = CitySurvey.Random(state:grant.id)
            let center = p+axis*((grant.lo+grant.hi-length)*0.5)
            guard rng.draw()<0.58+0.5*density else {
                mark(center,axis:axis,length:grant.span*0.75,width:width*0.74,material:.shade)
                continue
            }
            let span = max(8,grant.span*(industry ? 0.85:0.52+0.27*rng.draw()))
            let depth = width*(industry ? 0.84:0.51+0.27*rng.draw())
            let roof = center+n*((rng.draw()-0.65)*(width-depth))
            mark(roof+Point(-7,6),axis:axis,length:span,width:depth,material:.shade)
            mark(roof,axis:axis,length:span,width:depth,material:.roof)
        }
    }
}
