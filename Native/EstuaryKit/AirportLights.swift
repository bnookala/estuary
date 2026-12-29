import Foundation
import simd

/// Nearby samples suppress edge lights wherever a turn, lead-in or another
/// taxiway joins the pavement. Keep the search local even at a large hub.
private struct LightGrid {
    private var cells = [SIMD2<Int>:[Point]]()
    private func key(_ p: Point) -> SIMD2<Int> {
        SIMD2(Int(floor(p.x/16)),Int(floor(p.y/16)))
    }
    mutating func insert(_ p: Point) { cells[key(p),default:[]].append(p) }
    func contains(_ p: Point, within radius: Double) -> Bool {
        let c = key(p)
        for x in (c.x-1)...(c.x+1) {
            for z in (c.y-1)...(c.y+1) {
                if let samples = cells[SIMD2(x,z)],
                   samples.contains(where:{ simd_distance_squared($0,p) < radius*radius }) { return true }
            }
        }
        return false
    }
}

// Keep the measured shoulder of the widebody links when the graph splits
// the centreline into shorter segments. A light on an adjoining taxiway
// must also stay off the full width of these links.
private struct WideTaxiway {
    let center, axis, normal: Point
    let halfLength, halfWidth: Double

    init?(_ part: SiteModel.Part) {
        guard part.mesh == "surface", part.color == 0x626564, part.depth > 25 else { return nil }
        center = part.position
        axis = part.axis
        normal = Point(-axis.y,axis.x)
        halfLength = part.width/2
        halfWidth = part.depth/2
    }

    func contains(_ p:Point) -> Bool {
        let v = p-center
        return abs(simd_dot(v,axis))<=halfLength && abs(simd_dot(v,normal))<=halfWidth
    }
}

extension Airfield {
    // FAA AIM 2-1-4, 2-1-5 and 2-1-10. The same inset has two aspects
    // where the displayed colour depends on the observer's direction.
    // World.metal decodes the optical mode from the unused quad height.
    private enum Lens: Int {
        case fixed = 1, redBack, amberBack, papiInner, papiNear, papiFar, papiOuter
    }

    func airportLights(_ network: AirportNetwork) {
        let strips = plan.runways
        let ivory = 0xfff4d5, green = 0x24ff91, blue = 0x238aff, yellow = 0xffb622
        let large = plan.family.largeSite
        // The billboard includes a halo and a minimum apparent size at
        // distance. Size the emitting aperture for a wheel-level view and
        // keep inset lenses close to the paint instead of above the gear.
        let deck = large ? 0.71:0.59
        let taxiLens = 0.085
        let bridges = plan.shoreline?.crossings ?? []
        func supported(_ p:Point) -> Bool {
            guard let shore = plan.shoreline else {
                return abs(p.x)<plan.halfSize.x-1 && abs(p.y)<plan.halfSize.y-1
            }
            return bridges.contains { abs($0.x-p.x)<$0.width/2 && p.y >= $0.start && p.y <= $0.end }
                || shore.signedDistance(p) < -0.5
        }
        func insidePatrolRoad(_ p:Point) -> Bool {
            // The seawall lane is 22 m inland. Mainland service roads
            // have a larger setback and cut across the plot corners.
            if let shore = plan.shoreline { return shore.signedDistance(p) < -35 }
            let inset = large ? Point(90,150):Point(80,100)
            return abs(p.x)<plan.halfSize.x-inset.x && abs(p.y)<plan.halfSize.y-inset.y
        }
        func light(_ p:Point, _ y:Double, _ diameter:Double, _ color:Int,
                   _ angle:Double = 0, _ mode:Lens = .fixed, _ detail:Int = 0) {
            part("surface",p,y,diameter,Double(mode.rawValue),diameter,color,angle,67,detail)
        }
        func onRunway(_ p:Point,_ r:AirportPlan.Runway,margin:Double) -> Bool {
            let v = p-Point(r.x,r.z)
            return abs(simd_dot(v,r.axis)) <= r.length/2+margin &&
                abs(simd_dot(v,r.normal)) <= r.width/2+margin
        }
        var lanes = LightGrid()
        func reserve(_ a:Point, _ b:Point) {
            let count = max(1,Int(ceil(simd_distance(a,b)/8)))
            for i in 0...count { lanes.insert(a+(b-a)*(Double(i)/Double(count))) }
        }
        for lane in network.lanes { reserve(lane.a,lane.b) }
        for stand in network.stands { reserve(stand.nose,stand.entry) }

        for strip in strips {
            let others = strips.filter { $0.isCrosswind != strip.isCrosswind }
            func clear(_ p:Point) -> Bool {
                !others.contains { onRunway(p,$0,margin:4) }
            }
            // Place white centre lights every 50 ft. Looking down the
            // strip, they alternate red/white at 3,000 ft remaining, then
            // turn solid red over the final 1,000 ft. Both ends are usable.
            let count = Int((strip.length/15.24).rounded())
            for i in 1..<count {
                let x = strip.start+strip.length*Double(i)/Double(count)
                let p = strip.point(x)
                guard clear(p) else { continue }
                let distance = min(x-strip.start,strip.end-x)
                let red = distance <= 304.8 || (distance <= 914.4 && min(i,count-i)%2 == 1)
                let angle = strip.angle + (x<strip.x ? 0:Double.pi)
                light(p,deck,0.095,ivory,angle,red ? .redBack:.fixed)
            }
            let pairs = Int(ceil(strip.length/60))
            for i in 1..<pairs {
                let x = strip.start+strip.length*Double(i)/Double(pairs)
                let angle = strip.angle + (x<strip.x ? 0:Double.pi)
                let caution = min(x-strip.start,strip.end-x) <= min(609.6,strip.length/2)
                for side in [-1.0,1] {
                    let p = strip.point(x,offset:side*(strip.width/2+1.8))
                    if clear(p) && !lanes.contains(p,within:13) {
                        light(p,deck,0.18,ivory,angle,caution ? .amberBack:.fixed)
                    }
                }
            }
            for sign in [-1.0,1] {
                let end = sign>0 ? strip.start:strip.end
                let angle = strip.angle + (sign>0 ? 0:Double.pi)
                func at(_ metres:Double,_ offset:Double = 0) -> Point {
                    strip.point(end+sign*metres,offset:sign*offset)
                }
                // Green towards the approach and red towards departing traffic.
                let n = Int(ceil(strip.width/3))
                for j in 0...n {
                    let p = at(0,strip.width*(Double(j)/Double(n)-0.5))
                    if clear(p) { light(p,deck,0.14,green,angle,.redBack) }
                }
                // Paired touchdown barrettes. Keep the luminous band
                // separate from the painted aiming and number markings.
                for i in 0..<15 {
                    let d = 30.48+Double(i)*60.96
                    if d > strip.length/2 { break }
                    for side in [-1.0,1] {
                        for j in 0...2 {
                            let p = at(d,side*(10.5+Double(j)*1.55))
                            if clear(p) { light(p,deck,0.10,ivory,angle,.fixed,1) }
                        }
                    }
                }
                // Give the approach as many complete light bars as fit on
                // the reclaimed strip. Never place supports in a water gap.
                for i in 1...24 {
                    let d = -30.48*Double(i)
                    let half = i == 10 ? 15.0:2.5
                    let points = [at(d),at(d,half),at(d,-half)]
                    guard points.allSatisfy(insidePatrolRoad) else { break }
                    if points.contains(where:{ p in
                        lanes.contains(p,within:15) || others.contains { $0.inMovementArea(p,margin:10) }
                    }) { continue }
                    box(at(d),0.25,0.32,0.35,half*2,metal,angle,0,1)
                    for k in -2...2 { light(at(d,Double(k)*1.2),0.72,0.20,ivory,angle) }
                    if i == 10 {
                        for side in [-1.0,1] {
                            for j in 4...10 { light(at(d,side*Double(j)*1.48),0.72,0.20,ivory,angle) }
                        }
                    }
                }
                // Four horizontally aligned PAPI boxes, normally on the
                // pilot's left. Offset as a group if a turnoff runs here.
                let modes: [Lens] = [.papiInner,.papiNear,.papiFar,.papiOuter]
                for station in [310.0,280,340,250,370] {
                    let row = modes.indices.map { at(station,-strip.width/2-15-Double($0)*9) }
                    guard row.allSatisfy({ p in
                        supported(p) && !lanes.contains(p,within:16) &&
                            !others.contains { $0.inMovementArea(p,margin:8) }
                    }) else { continue }
                    for (p,mode) in zip(row,modes) {
                        box(p,0.18,1.15,0.8,1.2,0xe9e5d0,angle,0,1)
                        light(p-strip.axis*(sign*0.61),1.04,0.32,ivory,angle,mode)
                    }
                    break
                }
            }
        }

        // All taxiway lights are flush with the pavement. The same lanes
        // that aircraft follow supply the straights and sampled curves.
        var centres = LightGrid(), edges = LightGrid()
        let wide = model.parts.compactMap(WideTaxiway.init)
        for lane in network.lanes {
            let v = lane.b-lane.a, length = simd_length(v)
            guard length>0.1 else { continue }
            let normal = Point(-v.y,v.x)/length
            let samples = max(1,Int(ceil(length/15)))
            for j in 0..<samples {
                let p = lane.a+v*((Double(j)+0.5)/Double(samples))
                guard !strips.contains(where:{ onRunway(p,$0,margin:3) }) else { continue }
                if !centres.contains(p,within:6) && supported(p) {
                    centres.insert(p)
                    // Green along the route, alternating amber along lead-offs.
                    let amber = strips.contains { strip in
                        let d = p-Point(strip.x,strip.z)
                        let across = abs(simd_dot(d,strip.normal))
                        return abs(simd_dot(d,strip.axis)) < strip.length/2 &&
                            across < 91 && Int(across/15)%2 == 1
                    }
                    light(p,0.43,taxiLens,amber ? yellow:green)
                }
                if j%3 != 0 { continue }
                var offset = 14.5
                for link in wide where abs(simd_dot(normal,link.axis))<0.1 && link.contains(p) {
                    offset = max(offset,link.halfWidth+2)
                }
                for side in [-1.0,1] {
                    let edge = p+normal*(side*offset)
                    guard !edges.contains(edge,within:10), !lanes.contains(edge,within:12),
                          !wide.contains(where:{ $0.contains(edge) }),
                          !strips.contains(where:{ onRunway(edge,$0,margin:6) }),
                          supported(edge) else { continue }
                    edges.insert(edge)
                    light(edge,0.43,0.14,blue)
                }
            }
        }

        // Follow the painted lead-in all the way to the marshaller. On a
        // deep heavy apron this last straight can be over 250 m long.
        for stand in network.stands where stand.isContact {
            let length = simd_distance(stand.nose,stand.entry)
            let count = max(1,Int(ceil(length/15)))
            for j in 1..<count {
                let p = stand.nose+(stand.entry-stand.nose)*(Double(j)/Double(count))
                guard supported(p), !centres.contains(p,within:6),
                      !strips.contains(where:{ onRunway(p,$0,margin:3) }) else { continue }
                centres.insert(p)
                light(p,0.35,taxiLens,green,0,.fixed,1)
            }
        }
    }
}
