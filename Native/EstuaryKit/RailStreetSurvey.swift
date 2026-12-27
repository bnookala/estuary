import Foundation
import simd

/// Keep stations and yard throats clear, but distinguish an ordinary stretch
/// of track from a building reservation. A collector can cross the former
/// with a surveyed deck, or stay at grade under an existing high viaduct.
struct RailStreetSurvey {
    private var freight = Clearing()
    private var tracks = RailCrossings()
    private var overhead = RailCrossings()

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
            }
        }
    }

    func protected(_ p:Point) -> Bool { freight.contains(p) }
    func ceiling(_ p:Point) -> Double? { overhead.deck(p).map { -$0-6.6 } }
    func deck(_ p:Point) -> Double? { tracks.deck(p) }
}
