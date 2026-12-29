import Foundation
import simd

/// A nearby group shares the prevailing wind and machine size. Survey
/// the swept area, not just the tower footing, against the finished tile.
struct WindSite {
    let center: Point
    let level, yaw, diameter: Double

    static func farm(_ region:CruiseColumn,_ map:Landscape,blocked:(Point)->Bool) -> [Self] {
        let key = planKey(region.origin,region.seed ^ 0xb830fa2c)
        var rng = CitySurvey.Random(state:key)
        guard rng.draw()<0.37 else { return [] }
        let yaw = rng.draw()*2*Double.pi, axis = Point(cos(yaw),sin(yaw))
        let size = 88+32*rng.draw()
        var best = [Self](), score = 0.0
        for _ in 0..<30 {
            let start = Point(rng.draw()-0.5,rng.draw()-0.5)*29000
            let h = map.ground(start)
            guard h>15 && h<1170 && !map.isWet(start) else { continue }
            let windward = h-map.ground(start+Point(axis.y,-axis.x)*480)
            let exposure = fade(20,350,h)+fade(2,48,windward)+map.cultivation(start)
            if exposure<0.35 { continue }
            var row = [Self]()
            for i in -2...2 {
                let c = start+axis*(size*4.2*Double(i))
                let y = map.ground(c)
                guard y>8, !map.isWet(c), abs(y-h)<180,
                      region.metro.sample(c+region.origin,elevation:y).density<0.12 else { continue }
                if let airport = map.airport {
                    let q = simd_abs(airport.local(c))
                    if q.y<1900 && q.x<9500 || airport.reserves(c,margin:size) { continue }
                }
                var suitable = true
                survey: for j in -8...8 {
                    for k in -8...8 {
                        let p = c+Point(Double(j),Double(k))*8
                        if blocked(p) || map.isWet(p) || abs(y-map.ground(p))>13 {
                            suitable = false
                            break survey
                        }
                    }
                }
                if suitable { row.append(Self(center:c,level:y,yaw:yaw,diameter:size)) }
            }
            let value = Double(row.count)+exposure
            if row.count>=3 && value>score { best = row; score = value }
        }
        return best
    }
}

enum EnergySites {
    static func emit(_ region:CruiseColumn,_ map:Landscape,mask:PlantingMask,clear:inout Clearing,
                     to bytes:inout Data,directory d:inout Directory) {
        func occupied(_ p:Point) -> Bool { clear.contains(p) || mask.contains(p) }
        d.barrages = BarrageSurvey.sites(region,map,blocked:occupied)
        var kit = CivicBatch()
        for dam in d.barrages {
            let model = SiteModel.dam(width:dam.width,depth:32,seed:planKey(dam.center,region.seed))
            model.emit(to:&kit,center:dam.center,yaw:dam.yaw,datum:dam.level)
            let u = Point(cos(dam.yaw),sin(dam.yaw))
            for x in stride(from:-dam.width/2,through:dam.width/2,by:12) {
                clear.reserve(dam.center+u*x,26)
            }
        }
        d.turbines = WindSite.farm(region,map,blocked:occupied)
        for unit in d.turbines {
            let seed = planKey(unit.center,region.seed)
            let model = SiteModel.turbine(width:unit.diameter,depth:unit.diameter,seed:seed)
            let corners = [-10.5,10.5].flatMap { x in
                [-10.5,10.5].map { z in map.ground(unit.center+Point(x,z)) }
            }
            let low = min(unit.level,corners.min()!)-0.65, high = max(unit.level,corners.max()!)+0.25
            kit.add("drum",unit.center,low,unit.yaw,21,high-low,21,0x999485)
            model.emit(to:&kit,center:unit.center,yaw:unit.yaw,datum:high)
            clear.reserve(unit.center,unit.diameter*0.54)
        }
        kit.write(to:&bytes,directory:&d)
    }
}
