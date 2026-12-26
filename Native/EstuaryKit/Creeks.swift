import Foundation
import simd

/// The regional survey leaves a corridor between each mountain bench,
/// farm belt or meadow and the next ridge. A creek gradients toward a pool
/// or a larger body of water. Offsets are evaluated in metres along its axis.
struct Creek {
    let site: Int
    let origin, direction, normal: Point
    let length, amplitude, start, mouth, phase, width: Double
    let pool: Bool

    init(_ site: Directory.Stop,_ from: Point,_ to: Point,_ start: Double,_ end: Double,
         _ amplitude: Double,_ width: Double,_ phase: Double) {
        self.site = site.i
        origin = site.center+from
        direction = simd_normalize(to-from)
        normal = Point(-direction.y,direction.x)
        length = simd_distance(from,to)
        self.amplitude = amplitude
        self.start = start
        mouth = end
        self.phase = phase
        self.width = width
        pool = end > -3.18
    }
    func point(_ x: Double) -> Point {
        let wiggle = 0.55*sin(x/297+phase)+0.28*sin(x/123+phase*2)+0.115*sin(x/65-phase)
        let fine = 0.046*sin(x/31+phase)*fade(0,170,x)*fade(length,length-150,x)
        return origin+direction*x+normal*(amplitude*(wiggle+fine))
    }
    func level(_ x: Double) -> Double {
        let t = min(1,max(0,x/(length-(pool ? 250:0))))
        return blend(start,mouth,t*(1.18-0.18*t))
    }
    func halfWidth(_ x: Double) -> Double {
        let current = width*(0.74+0.16*sin(x/164)+0.13*sin(x/42+phase))
        let basin = pool ? 37.0*fade(length-250,length-107,x):0
        return (current+basin)*fade(-10,65,x)*(pool ? fade(length+2,length-75,x):1)
    }
    func bankDistance(_ p: Point) -> Double {
        let x = min(length,max(0,simd_dot(p-origin,direction)))
        return simd_distance(point(x),p)-halfWidth(x)
    }
    static func network(_ sites: [Directory.Stop],seed: UInt32) -> [Creek] {
        let f = Double((seed &* 1831565813) >> 12)/1048576 * 2 * .pi
        return [
            Creek(sites[1],Point(-2750,-1450),Point(2530,-1450),81,51,191,8,f),
            Creek(sites[1],Point(-2420,1380),Point(1930,1770),78,55,165,6,f+3),
            Creek(sites[2],Point(-2490,-2150),Point(-1810,2130),177,-5,95,8,f+1),
            Creek(sites[4],Point(-2300,-1280),Point(2240,-1280),790,692,98,7,f+1),
            Creek(sites[5],Point(-2800,-1030),Point(2590,-1030),682,550,112,10,f+2),
            Creek(sites[5],Point(2700,1270),Point(-2480,1270),603,432,139,7,f+4),
            Creek(sites[6],Point(2070,-1450),Point(-2380,-1190),345,224,147,9,f+2),
            Creek(sites[7],Point(-2600,-1770),Point(2800,-1700),129,52,172,10,f+4),
            Creek(sites[8],Point(-2030,-2810),Point(-1840,1640),46,-5,163,7,f+6),
            Creek(sites[9],Point(2580,-2060),Point(1920,2270),74,-5,135,8,f+1),
            Creek(sites[10],Point(-1990,-2400),Point(-1960,1590),59,-5,155,9,f),
            Creek(sites[12],Point(2300,-1950),Point(1780,1400),480,-5,115,7,f+1)
        ]
    }
}
