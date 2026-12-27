import Foundation
import simd

/// A road surface fitted to transects through the original terrain. The first
/// difference carries the regional slope. The second carries the curvature of
/// a basin or ridge. The rounded profile has bounded derivatives, even beyond
/// the survey, so it remains climbable and agrees with the triangulated ground.
struct StreetRelief {
    let tangent: Point
    let curvature: Point
    private static let radius = 530.0

    init?(site: Directory.Stop, minimumDatum: Double? = nil, sample: (Point) -> Double) {
        // The ferry platforms, original port and marsh levees have fixed
        // hydraulic datums. Never raise one side of a landing independently.
        guard site.w>0 && site.d>0 && site.i != 0 && site.geo != "wetland" && site.geo != "islands" else { return nil }
        let c = site.center
        func transect(_ direction: Point, _ radius: Double) -> Point {
            let normal = Point(-direction.y, direction.x)
            var slope = 0.0, bend = 0.0
            for row in -2...2 {
                let p = c + normal * (radius * Double(row) * 0.31)
                let lo = sample(p - radius*direction), mid = sample(p), hi = sample(p + radius*direction)
                let weight = Double(3-abs(row))/9
                slope += weight * (hi-lo)/(2*radius)
                bend += weight * (hi+lo-2*mid)/(2*radius)
            }
            return Point(slope,bend)
        }
        let east = transect(Point(1,0),min(820,site.w*0.68))
        let south = transect(Point(0,1),min(680,site.d*0.82))
        var t = Point(east.x,south.x)
        var k = Point(east.y,south.y)*1.8
        switch site.geo {
        case "snow":
            // All three elevated rail stations share one level track.
            t.x = 0; k.x = 0
        case "mountains","hills":
            t.y = 0.68*site.grade + 0.32*min(0.06,max(-0.06,t.y))
        case "coast":
            // The lower edge is reclaimed, with contours climbing inland.
            t = Point(min(0.0018,max(-0.0018,t.x)),site.grade-0.004)
            k = Point(0,0.024)
        default: break
        }
        var maximum = 0.061
        switch site.geo {
        case "plains": maximum = 0.009
        case "basin": maximum = 0.023
        case "valley": maximum = 0.032
        case "estuary","beach": maximum = 0.0034
        default: break
        }
        // Reserve a share of the grade budget for relief on both sides
        // of the centreline. Each component's second derivative is bounded
        // by |curvature| / radius, including at a sharp natural crest.
        k *= min(1,0.025/max(1e-9,simd_length(k)))
        t *= min(1,0.049/max(1e-9,simd_length(t)))
        var scale = min(1,maximum/max(1e-9,simd_length(simd_abs(t)+simd_abs(k))))
        if let minimumDatum {
            // A transect on a coastal hill can extrapolate through the sea
            // beyond the last probe. Each axis is a line plus a rounded arc.
            // Its lowest point is at the downhill end or at a stationary
            // point of a convex arc. Preserve the centre and both gradients
            // in proportion, including one mesh diagonal beyond the lots.
            func descent(_ slope: Double, _ bend: Double, _ reach: Double) -> Double {
                let r = Self.radius, grade = abs(slope)
                let x = bend > grade ? min(reach, r*grade/sqrt(bend*bend-grade*grade)) : reach
                return grade*x - bend*(hypot(x,r)-r)
            }
            let drop = descent(t.x,k.x,site.w+150) + descent(t.y,k.y,site.d+150)
            if drop > 0 { scale = min(scale,max(0,site.y-minimumDatum)/drop) }
        }
        tangent = t * scale
        curvature = k * scale
    }

    func offset(_ p: Point) -> Double {
        let r = Self.radius
        let arc = Point(sqrt(p.x*p.x+r*r)-r,sqrt(p.y*p.y+r*r)-r)
        return simd_dot(tangent,p)+simd_dot(curvature,arc)
    }

    func gradient(_ p: Point) -> Point {
        let r = Self.radius
        return tangent+curvature*p/Point(sqrt(p.x*p.x+r*r),sqrt(p.y*p.y+r*r))
    }
}

extension Directory.Stop {
    func streetDatum(_ p: Point) -> Double {
        y + (relief?.offset(p-center) ?? ((p.y-z)*grade))
    }
    func streetSlope(_ p: Point) -> Point {
        relief?.gradient(p-center) ?? Point(0,grade)
    }
}

/// Local surveys grew around old market towns before the intervening streets
/// were built. Give each nucleus a bearing from its own contour and a limited
/// rotation from the inherited grid. Ease the mismatch across their outskirts.
struct DistrictSurvey {
    private let centers: [(point: Point, angle: Double)]
    private let site: Directory.Stop
    private let formal: Bool
    private let radius: Double

    init(_ plan: DistrictPlan, seed: UInt32, ground: (Point) -> Double) {
        site = plan.site
        formal = ["survey_grid","courtyard_blocks","boulevard_cuts"].contains(site.family)
        radius = min(620,max(325,plan.halfDepth*0.64))
        let limit = formal ? 0.24:0.47
        let c = site.center
        centers = plan.hubs.map { hub in
            let p = c+hub
            let east = Point(160,0), south = Point(0,160)
            let grade = Point(ground(p+east)-ground(p-east),ground(p+south)-ground(p-south))/320
            // Choose the nearer of the two perpendicular survey axes.
            let contour = atan2(-grade.x,grade.y).remainder(dividingBy:Double.pi/2)
            let land = fade(0.005,0.075,simd_length(grade))
            let custom = Double(planKey(hub,seed))/4294967296
            let bearing = custom<0.5 ? -0.55-custom*0.9:0.55+(custom-0.5)*0.9
            return (p,blend(bearing*limit,min(limit,max(-limit,contour)),land))
        }
    }

    func fit(_ p: Point, pitch: Double, ground: (Point) -> Double) -> Point {
        var move = Point.zero
        for (hub,theta) in centers {
            let local = p-hub
            let weight = exp(-simd_length_squared(local)/(radius*radius))
            let delta = theta*weight
            move += (cos(delta)-1)*local + sin(delta)*Point(-local.y,local.x)
        }
        let q = p+move
        // One damped Newton step along the *natural* normal toward the
        // proposed contour, with a cap so a narrow block never folds back.
        let east = Point(84,0), south = Point(0,84)
        let normal = Point(ground(q+east)-ground(q-east),ground(q+south)-ground(q-south))/168
        let cut = ground(q)-site.elevation(q)
        let norm = simd_length(normal)
        let distance = cut*norm/(0.0025+norm*norm)
        let cap = min(31,pitch*(formal ? 0.13:0.22))
        return q-normal*(max(-cap,min(cap,distance))/max(1e-6,norm))
    }
}

// Retire local through streets that would cut across expensive ground or
// through-plot gardens. An existing short circuit must still join both
// ends. Re-check after every retirement to avoid creating severed blocks.
func consolidateBlocks(_ input: [RoadEdge], site: Directory.Stop, seed: UInt32, formal: Bool) -> [RoadEdge] {
    var neighbors = [Point:Set<Point>]()
    for e in input {
        neighbors[e.a,default:[]].insert(e.b)
        neighbors[e.b,default:[]].insert(e.a)
    }
    var kept = [RoadEdge]()
    kept.reserveCapacity(input.count)
    for e in input {
        let v = e.b-e.a
        guard e.form.tier == .local, abs(v.x)>abs(v.y), simd_length_squared(v)>1600,
              let atA = neighbors[e.a], atA.count>=3,
              let atB = neighbors[e.b], atB.count>=3 else { kept.append(e); continue }
        let p = (e.a+e.b)/2
        let slope = abs(simd_dot(site.streetSlope(p),simd_normalize(v)))
        let rim = fade(0.16,0.77,simd_length((p-site.center)/Point(site.w,site.d)))
        let odds = (formal ? 0.09:0.22)+0.21*rim+0.27*fade(0.012,0.046,slope)
        guard Double(planKey(p,seed))/4294967296<odds else { kept.append(e); continue }
        // Only infill between previously developed blocks. A short
        // three-edge detour must exist on *both* sides of the street.
        let normal = Point(-v.y,v.x)
        var left = false, right = false
        for u in atA where u != e.b {
            let side = simd_dot(u-e.a,normal)
            for w in atB where w != e.a && neighbors[u]!.contains(w) {
                if side*simd_dot(w-e.b,normal)<=0 { continue }
                if side<0 { left = true } else { right = true }
            }
        }
        if left && right {
            neighbors[e.a]!.remove(e.b)
            neighbors[e.b]!.remove(e.a)
        } else { kept.append(e) }
    }
    return kept
}
