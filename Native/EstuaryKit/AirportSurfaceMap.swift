import Foundation
import simd

/// Index physical runway, apron and taxiway surfaces. A painted stripe
/// alone is never support. Check the actual clipped corners and let any
/// higher grass layer occlude the paving beneath it.
struct AirportPavement {
    private struct Tile {
        let axis,position,flare:Point
        let width,depth,height:Double
        let grass:Bool

        func covers(_ p:Point) -> Bool {
            let q = p-position
            let t = (q.y*axis.x-q.x*axis.y)/depth+0.5
            guard t >= -1e-7 && t <= 1.0000001 else { return false }
            let x = simd_dot(q,axis)
            return x >= -width/2+flare.x*t-0.0001 && x <= width/2+flare.y*t+0.0001
        }
    }

    private static func key(_ p:Point) -> SIMD2<Int> { SIMD2<Int>(floor(p/64)) }
    private var tiles = [Tile]()
    private var bins = [SIMD2<Int>:[Int]]()

    init(_ model:SiteModel) {
        // Runway asphalt and shoulder, taxiways and their flared shoulders,
        // apron slabs, and the distinctive recessed pier taxilanes.
        let paving:Set<Int> = [0x44494a,0x707070,0x626564,0x898984,0x999993,0x959892,0x868984,0x838887,0x858985]
        for p in model.parts where p.mesh=="surface" && (p.kind==4 || paving.contains(p.color)) {
            let flare = Point(p.wall)
            let extent = p.extent+simd_abs(p.axis)*max(abs(flare.x),abs(flare.y))
            let lo = Self.key(p.position-extent), hi = Self.key(p.position+extent)
            let index = tiles.count
            tiles.append(Tile(axis:p.axis,position:p.position,flare:flare,width:p.width,depth:p.depth,
                              height:p.y,grass:p.kind==4))
            for x in lo.x...hi.x {
                for z in lo.y...hi.y { bins[SIMD2(x,z),default:[]].append(index) }
            }
        }
        for key in bins.keys { bins[key]!.sort { tiles[$0].height > tiles[$1].height } }
    }

    func height(_ p:Point) -> Double? {
        guard let candidates = bins[Self.key(p)] else { return nil }
        for index in candidates {
            let tile = tiles[index]
            if tile.covers(p) { return tile.grass ? nil:tile.height }
        }
        return nil
    }

    func supports(_ p:Point) -> Bool { height(p) != nil }
}
