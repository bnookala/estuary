import simd

/// The cadastral polygon is older than the finished street. Check each
/// building against the current paving, including the walks and turning
/// heads. Clipping a face into its own lot preserves the adjoining grants.
struct PavementSetbacks {
    struct Pad {
        var center: Point
        var width, depth: Double
    }
    private struct Strip {
        let center, axis: Point
        let halfRun, halfWidth: Double
    }
    private struct Link {
        let strip, next: Int32
    }
    // Local transient index. Most pads see only the handful of streets
    // in a 64 m cell. Long streets can have references in several cells.
    private static let side = Int(CruiseColumn.width/64)
    private var heads = [Int32]()
    private var links = [Link]()
    private var strips = [Strip]()
    private static func cell(_ x:Double) -> Int {
        max(0,min(side-1,Int((x/64).rounded(.down))+side/2))
    }

    mutating func street(_ a:Point,_ b:Point,halfWidth:Double) {
        let length = simd_distance(a,b)
        guard length>0.01 else { return }
        // Terrain strips extend 65 cm past a metro node. Leave another
        // metre of dry land behind the sidewalk and past the pavement.
        insert(Strip(center:(a+b)/2,axis:(b-a)/length,halfRun:length/2+1.65,halfWidth:halfWidth+1))
    }
    mutating func court(_ court:TurningCourt) {
        // The freight hammerhead is a rounded rectangle across the stem.
        // Reserve its corners, while houses can nestle around a round head.
        insert(Strip(center:court.center,axis:court.industrial ? court.axis:.zero,
                     halfRun:court.industrial ? court.depth/2+1:0,halfWidth:court.radius+1))
    }
    private mutating func insert(_ s:Strip) {
        if heads.isEmpty { heads = .init(repeating:-1,count:Self.side*Self.side) }
        let i = Int32(strips.count)
        strips.append(s)
        let extent = simd_abs(s.axis)*s.halfRun+s.halfWidth
        let lo = s.center-extent, hi = s.center+extent
        let xs = Self.cell(lo.x)...Self.cell(hi.x)
        for y in Self.cell(lo.y)...Self.cell(hi.y) {
            for x in xs {
                let slot = y*Self.side+x
                links.append(Link(strip:i,next:heads[slot]))
                heads[slot] = Int32(links.count-1)
            }
        }
    }

    /// Point query against the same finished pavement used for foundations.
    /// Includes the one-metre margin behind the sidewalk.
    func contains(_ p:Point) -> Bool { covers(p, inset:0) }

    /// Planted ground can reach the edge of a finished sidewalk. Remove
    /// the foundation setback with a 5 cm tolerance under the raised curb.
    /// Retain the extra length of the rendered strips past the junction.
    func paved(_ p:Point) -> Bool { covers(p, inset:1.05) }

    /// Only a matching full-width envelope may yield to its surveyed
    /// sidewalk. Keep checking every crossing, driveway and turning head.
    func otherPavement(_ p:Point, than curb:PublicSpace.Edge) -> Bool {
        covers(p,inset:1.05,except:curb)
    }

    private func covers(_ p:Point, inset:Double, except curb:PublicSpace.Edge? = nil) -> Bool {
        guard !heads.isEmpty else { return false }
        var node = heads[Self.cell(p.y)*Self.side+Self.cell(p.x)]
        while node>=0 {
            let link = links[Int(node)], strip = strips[Int(link.strip)]
            node = link.next
            let v = p-strip.center, u = strip.axis
            let width = max(0,strip.halfWidth-inset)
            if strip.halfRun==0 {
                if simd_length_squared(v)<width*width { return true }
            } else if abs(simd_dot(v,u))<strip.halfRun-inset && abs(simd_dot(v,Point(-u.y,u.x)))<width {
                if let curb, strip.center==(curb.a+curb.b)/2, strip.halfWidth==curb.margin+1 {
                    let span = curb.b-curb.a, length = simd_length(span)
                    if strip.halfRun==length/2+1.65 && strip.axis==span/length { continue }
                }
                return true
            }
        }
        return false
    }

    /// A realigned street may occupy the old front garden. Before
    /// abandoning a grant, try its remaining depth. Keep the foundation
    /// between the original lot lines and leave the rear boundary fixed.
    func fit(_ original:Pad,along u:Point,lotDepth:Double) -> Pad? {
        if let pad = fit(original,along:u) { return pad }
        let spare = lotDepth-original.depth
        guard spare>2 else { return nil }
        let v = Point(-u.y,u.x)
        let back = Pad(center:original.center+v*spare,width:original.width,depth:original.depth)
        guard let pad = fit(back,along:u),
              simd_dot(pad.center-original.center,v)>0 else { return nil }
        return pad
    }

    func fit(_ original:Pad,along u:Point) -> Pad? {
        guard !heads.isEmpty else { return original }
        var pad = original
        let v = Point(-u.y,u.x)
        let extent = simd_abs(u)*(pad.width/2)+simd_abs(v)*(pad.depth/2)
        let lo = pad.center-extent, hi = pad.center+extent
        let xs = Self.cell(lo.x)...Self.cell(hi.x)
        for y in Self.cell(lo.y)...Self.cell(hi.y) {
            for x in xs {
                var node = heads[y*Self.side+x]
                while node>=0 {
                    let link = links[Int(node)], s = strips[Int(link.strip)]
                    node = link.next
                    let d = pad.center-s.center
                    let a = simd_dot(d,u), b = simd_dot(d,v)
                    let w = pad.width/2, h = pad.depth/2
                    var direction:Point, distance:Double
                    if s.halfRun==0 {
                        // The supporting tangent at the nearest point keeps
                        // buildings clear without blocking a court's corners.
                        let dx = a-min(w,max(-w,a)), dz = b-min(h,max(-h,b))
                        let square = dx*dx+dz*dz
                        if square>=s.halfWidth*s.halfWidth { continue }
                        guard square>1e-8 else { return nil }
                        let range = square.squareRoot()
                        direction = Point(dx,dz)/range
                        distance = s.halfWidth-range
                    } else {
                        // Four separating axes, projected into the lot frame.
                        let r = Point(simd_dot(u,s.axis),simd_dot(v,s.axis))
                        let c = abs(r.x), f = abs(r.y)
                        let lateral = b*r.x-a*r.y
                        let edge = s.halfWidth+w*f+h*c-abs(lateral)
                        if edge<=0 { continue }
                        let along = a*r.x+b*r.y
                        let cap = s.halfRun+w*c+h*f-abs(along)
                        if cap<=0 { continue }
                        let left = w+s.halfRun*c+s.halfWidth*f-abs(a)
                        let front = h+s.halfRun*f+s.halfWidth*c-abs(b)
                        if min(left,front)<=0 { continue }
                        // Clip against the face requiring the smallest cut.
                        let dominant = max(c,f)
                        if min(left,front)*dominant < min(edge,cap) {
                            direction = left<front ? Point(a<0 ? -1:1,0):Point(0,b<0 ? -1:1)
                            distance = min(left,front)
                        } else if cap<edge {
                            direction = along<0 ? -r:r
                            distance = cap
                        } else {
                            direction = lateral<0 ? Point(r.y,-r.x):Point(-r.y,r.x)
                            distance = edge
                        }
                    }
                    // Pull just the near face inward. Never slide a footprint
                    // across another lot or expand it after a previous cut.
                    if abs(direction.x)>abs(direction.y) {
                        let cut = (distance+0.01)/direction.x
                        pad.width -= abs(cut)
                        pad.center += u*(cut/2)
                    } else {
                        let cut = (distance+0.01)/direction.y
                        pad.depth -= abs(cut)
                        pad.center += v*(cut/2)
                    }
                    guard pad.width>=6, pad.depth>=6 else { return nil }
                }
            }
        }
        return pad
    }
}
