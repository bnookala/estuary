import Foundation
import simd

/// Keep stations and yard throats clear, but distinguish an ordinary stretch
/// of track from a building reservation. A collector can cross the former
/// with a surveyed deck, or stay at grade under an existing high viaduct.
struct RailStreetSurvey {
    private var freight = Clearing()
    private var tracks = RailCrossings()
    private var overhead = RailCrossings()
    private struct Span {
        let a,b:Point
        let start,end:Double
    }
    private var spans = [SIMD2<Int>:[Span]]()
    private func cell(_ p:Point) -> SIMD2<Int> {
        SIMD2(Int(floor(p.x/64)),Int(floor(p.y/64)))
    }

    init(_ rail:RegionalRail) {
        for stop in rail.stops where stop.half>0 {
            let low = stop.passenger ? -34.0 : -12.0
            let high = max(stop.wharf ?? 0,stop.freight ? 106 : 12)
            for x in stride(from:-stop.half,through:stop.half,by:14) {
                for y in stride(from:low,through:high,by:14) {
                    freight.reserve(stop.at(x,y),14)
                }
            }
        }
        for shop in rail.shops { freight.reserve(shop,24) }
        for link in rail.links {
            let path = link.route.samples
            for (u,v) in zip(path,path.dropFirst()) {
                if u.level-u.ground >= 8.8 && v.level-v.ground >= 8.8 {
                    // Negative heights let the max raster retain the lowest
                    // overhead span where two viaducts share a cell.
                    overhead.road(u.point,v.point,-u.level,-v.level,12)
                    continue
                }
                if u.level-u.ground <= -7 && v.level-v.ground <= -7 { continue }
                tracks.road(u.point,v.point,u.level,v.level,12)
                let lo = cell(simd_min(u.point,v.point)-8), hi = cell(simd_max(u.point,v.point)+8)
                let span = Span(a:u.point,b:v.point,start:u.level,end:v.level)
                for i in lo.x...hi.x { for j in lo.y...hi.y {
                    spans[SIMD2(i,j),default:[]].append(span)
                }}
            }
        }
    }

    func protected(_ p:Point) -> Bool { freight.contains(p) }
    func ceiling(_ p:Point) -> Double? { overhead.deck(p).map { -$0-6.6 } }
    func deck(_ p:Point) -> Double? { tracks.deck(p) }

    /// The broad 16 m raster is a conservative first pass. For a tight
    /// approach evaluate the 10.55 m railway bed plus a margin on each side.
    func preciseDeck(_ p:Point) -> Double? {
        guard let nearby = spans[cell(p)] else { return nil }
        var height = -Double.infinity
        for s in nearby {
            let v = s.b-s.a
            let t = max(0,min(1,simd_dot(p-s.a,v)/max(0.00001,simd_length_squared(v))))
            if simd_distance_squared(p,s.a+v*t)<=7*7 {
                height = max(height,blend(s.start,s.end,t))
            }
        }
        return height.isFinite ? height:nil
    }
}
