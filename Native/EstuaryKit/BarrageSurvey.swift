import Foundation
import simd

/// A run-of-river structure uses the finished channel without changing
/// water levels. The crest runs along local X and the spillway faces +Z.
struct BarrageSurvey {
    let center: Point
    let yaw, width, level: Double

    static func sites(_ region:CruiseColumn,_ map:Landscape,blocked:(Point)->Bool) -> [Self] {
        guard let water = map.hydrology else { return [] }
        let geography = WorldGeography(seed:map.seed)
        var result = [Self]()
        // Visit interior terrain vertices in a seeded permutation. Keep the
        // full bank search inside this tile and avoid scanning any sea bed.
        let n = 125
        for i in 0..<(n*n) {
            let k = (Int(region.seed)+i*6271)%(n*n)
            let p = Point(Double(k%n-n/2),Double(k/n-n/2))*256
            guard let stage = map.waterLevel(p), stage>1, stage-map.ground(p)>0.55,
                  !blocked(p), map.airport?.contains(p,margin:300) != true,
                  !result.contains(where:{ simd_distance_squared($0.center,p)<8000*8000 }) else { continue }
            let world = p+region.origin
            let channel = water.sample(world,ground:geography.height(world))
            guard channel.kind == .river, channel.flow>0 else { continue }
            if let site = crossing(p,map,blocked:blocked) {
                result.append(site)
                if result.count==2 { break }
            }
        }
        return result
    }

    private static func crossing(_ p:Point,_ map:Landscape,blocked:(Point)->Bool) -> Self? {
        var best: Self?
        // Choose a short transect with both ends embedded in dry banks.
        // Test the entire 32 m band against structures and the water mesh.
        for i in 0..<8 {
            let angle = Double(i)*Double.pi/8
            let u = Point(cos(angle),sin(angle)), v = Point(-u.y,u.x)
            func bank(_ direction:Point) -> Double? {
                for x in stride(from:4.0,through:220,by:4) {
                    let q = p+direction*x
                    if !map.isWet(q) && !map.isWet(q+v*16) && !map.isWet(q-v*16) { return x+4 }
                }
                return nil
            }
            guard let left = bank(-u), let right = bank(u) else { continue }
            let width = left+right, c = p+u*((right-left)/2)
            guard width>=40, width<=230, width<(best?.width ?? .infinity),
                  let level = map.waterLevel(c), level>1,
                  let a = map.waterLevel(c-v*44), let b = map.waterLevel(c+v*44),
                  abs(a-b)<2.8 else { continue }
            var clear = true
            check: for x in stride(from:-width/2,through:width/2,by:4) {
                for z in stride(from:-16.0,through:16,by:4) {
                    let q = c+u*x+v*z
                    if blocked(q) { clear = false; break check }
                    if let h = map.waterLevel(q) {
                        if abs(x)==width/2 || abs(h-level)>0.95 { clear = false; break check }
                    } else if abs(x)<width*0.26 || abs(map.ground(q)-level)>4 {
                        clear = false
                        break check
                    }
                }
            }
            if clear {
                best = Self(center:c,yaw:a>=b ? angle:angle+Double.pi,width:width,level:level)
            }
        }
        return best
    }
}
