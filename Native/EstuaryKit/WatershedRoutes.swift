import Foundation
import simd

/// Agree on a crossing using only world coordinates and the unmodified survey.
/// The two sides may load in either order. An empty neighbour generates no demand.
struct WatershedRoutes {
    let west, east, north, south, westRail, eastRail: Point?

    init(seed: UInt32, tile: Point, atlas: SettlementAtlas) {
        let world = WorldGeography(seed:seed)
        let here = atlas.towns(around:tile)
        let half = CruiseColumn.width / 2
        func pass(_ normal: Point) -> (Point?,Point?) {
            guard !here.isEmpty else { return (nil,nil) }
            let side = normal * half
            let next = tile + side * 2
            let neighbour = SettlementAtlas(seed:seed,around:next)
            let there = neighbour.towns(around:next)
            guard !there.isEmpty else { return (nil,nil) }
            let across = normal.x != 0
            let tangent = across ? Point(0,1) : Point(1,0)
            let edge = tile+side
            let id = planKey(edge,seed)
            let forward = normal.x+normal.y > 0
            let source = forward ? here : there
            let target = forward ? there : here
            let axis = forward ? normal : -normal
            let a = source.max { simd_dot($0.location,axis)<simd_dot($1.location,axis) }!
            let b = target.min { simd_dot($0.location,axis)<simd_dot($1.location,axis) }!
            // Low-demand links need a short catchment or a particularly good pass.
            let demand = a.population + b.population
            if demand < 6300 && id % 4 != 0 { return (nil,nil) }
            let delta = b.location-a.location
            let straight = a.location + delta * (simd_dot(edge-a.location,axis)/simd_dot(delta,axis))
            var best = Double.infinity, crossing: Point?
            for j in -4...4 {
                let shift = round(simd_dot(straight-edge,tangent)/64)*64 + Double(j*832)
                if abs(shift)>11800 { continue }
                let p = edge+tangent*shift
                let h = world.height(p)
                if h<6 || h>430 { continue }
                var price = Double(abs(j))*3, maxSlope = 0.0
                for site in [a,b] {
                    let run = simd_distance(p,site.location)/16
                    var prev = h
                    for i in 1...16 {
                        let q = p+(site.location-p)*(Double(i)/16)
                        let z = world.height(q)
                        let grade = abs(z-prev)/run
                        maxSlope = max(grade,maxSlope)
                        price += grade*38 + (z < 0 ? 55:0)
                        prev = z
                    }
                }
                if maxSlope<0.10 && price<best { crossing = p; best = price }
            }
            guard let p = crossing, best<120 else { return (nil,nil) }
            var track: Point?
            if across && best<34 && demand>12500 {
                for step in [384.0,-384,640,-640] {
                    let q = p + tangent*step
                    let h = world.height(q)
                    if h>8 && abs(world.height(q+axis*192)-world.height(q-axis*192))<8 {
                        track = q-tile
                        break
                    }
                }
            }
            return (p-tile,track)
        }
        (west,westRail) = pass(Point(-1,0))
        (east,eastRail) = pass(Point(1,0))
        north = pass(Point(0,-1)).0
        south = pass(Point(0,1)).0
    }
}
