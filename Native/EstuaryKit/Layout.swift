import Foundation
import simd

/// A visual brief for the whole catchment, including homes beyond the
/// compressed area represented in detail. No simulated residents are needed.
public struct SettlementProfile: Equatable, Sendable {
    public enum Scale: String, CaseIterable, Sendable {
        case village, town, smallCity = "small city", city, metropolis
    }
    public enum Density: String, CaseIterable, Sendable {
        case dispersed, suburban, compact, dense
        var index: Double {
            switch self {
            case .dispersed: return 0.25
            case .suburban: return 0.48
            case .compact: return 0.74
            case .dense: return 1
            }
        }
    }
    public let population: Int
    public let density: Density
    public init(population: Int, density: Density) {
        self.population = max(1,population)
        self.density = density
    }
    public var scale: Scale {
        switch population {
        case ..<2500: return .village
        case ..<15000: return .town
        case ..<50000: return .smallCity
        case ..<200000: return .city
        default: return .metropolis
        }
    }

    // Log population keeps the largest city legible in the same finite region.
    var mass: Double { min(1,max(0,log(Double(population)/1200)/log(250))) }
    var intensity: Double { 0.62*mass+0.38*density.index }
    var limit: Int {
        switch scale {
        case .village: return 3
        case .town: return 4
        case .smallCity: return 8
        case .city: return Int(9+23*density.index)
        case .metropolis: return Int(21+44*density.index)
        }
    }
    static func defaults(_ site: Directory.Stop, seed: UInt32) -> Self {
        let base: (Int,Density)
        switch site.family {
        case "survey_grid": base = (5600,.dispersed)
        case "basin_corridors": base = (146000,.suburban)
        case "courtyard_blocks": base = (36500,.compact)
        case "station_chain": base = (258000,.compact)
        case "hillside_steps": base = (9800,.compact)
        case "high_streets": base = (24300,.suburban)
        case "boulevard_cuts": base = (185000,.compact)
        case "lane_grid": base = (118000,.dense)
        case "garden_estates": base = (68000,.suburban)
        case "stitched_grids": base = (84000,.suburban)
        case "harbour_fingers": base = (1900,.dispersed)
        case "terraced_towers": base = (385000,.dense)
        default: base = (290000,.compact)
        }
        let sample = (seed ^ UInt32(site.i*14731)) &* 2654435761
        let variation = site.i==0 ? 1 : 0.84+0.32*Double(sample)/Double(UInt32.max)
        return Self(population:100*Int((Double(base.0)*variation/100).rounded()),density:base.1)
    }
}

/// Designed cross sections. Access and frontage rules are independent of
/// any traffic model. Segments are split at real junctions.
enum RoadTier: Int, CaseIterable {
    case local, collector, arterial, highway
    var frontage: Bool { self == .local || self == .collector }
}
enum RoadForm {
    case farm, lane, street, distributor, avenue, country, divided, expressway
    var tier: RoadTier {
        switch self {
        case .farm,.lane,.street: return .local
        case .distributor,.avenue: return .collector
        case .country,.divided: return .arterial
        case .expressway: return .highway
        }
    }
    var width: Double {
        switch self {
        case .farm: return 4.4
        case .lane: return 5
        case .street: return 6.4
        case .distributor: return 10
        case .avenue: return 14.6
        case .country: return 7.6
        case .divided: return 19.8
        case .expressway: return 24
        }
    }
    var speed: Int {
        switch self {
        case .farm,.lane: return 20
        case .street: return 30
        case .distributor: return 40
        case .avenue: return 50
        case .country: return 80
        case .divided: return 60
        case .expressway: return 120
        }
    }
    var material: Int {
        switch self {
        case .farm: return 28
        case .lane,.street: return 29
        case .distributor,.country: return 30
        case .avenue: return 31
        case .divided: return 32
        case .expressway: return 33
        }
    }
}
struct RoadEdge {
    let a, b: Point
    let form: RoadForm
    var boulevard = false
    /// Actual deck heights at the two ends of graded roads. A projected
    /// crossing can be joined only when its decks meet at grade.
    var levels: Point? = nil
}
enum LandUse: String {
    case detached, row, apartment, mixed, office, industry, civic, farm
}
struct Address {
    let point: Point
    let site: Int
    let use: LandUse
    let floors: Int
    let access: RoadTier
}

/// A deterministic field of destination strength, separate from the
/// development envelope. A rail stop can support a second centre, while
/// neighbours on the other side of the same block can remain low-rise.
struct DistrictPlan {
    let site: Directory.Stop
    let profile: SettlementProfile
    let halfWidth, halfDepth: Double
    let hubs: [Point]
    let phase: Double
    private var valleyOffsets = [Double]()

    init(_ s: Directory.Stop,_ profile: SettlementProfile,_ width: Double,_ depth: Double,_ phase: Double,_ shift: Double) {
        site = s
        self.profile = profile
        halfWidth = width
        halfDepth = depth
        self.phase = phase
        var points = [Point(shift,0)]
        switch s.family {
        case "station_chain": points += [Point(-984,0),Point(984,0)]
        case "lane_grid":
            // The original market and the newer centre sit on different
            // collector streets. Neither grew around the regional road.
            points = [Point(-339,81),Point(372,-196),Point(684,141)]
        case "basin_corridors": points = [Point(-427,135),Point(899,-187),Point(-1103,-156)]
        case "boulevard_cuts": points = [Point(-310,187),Point(436,-390),Point(751,250)]
        case "garden_estates": points = [Point(475,102),Point(-693,-252),Point(-160,405)]
        case "courtyard_blocks": points = [Point(-180,-104),Point(418,152)]
        case "hillside_steps": points += [Point(-606,42),Point(698,-57)]
        case "survey_grid": points.append(Point(-width*0.36,depth*0.16))
        case "high_streets": points += [Point(-1020,0),Point(1020,0)]
        case "terraced_towers": points = [Point(-471,102),Point(657,-65),Point(266,250)]
        case "harbour_fingers": points = [Point(shift-Self.signOf(shift)*301,0)]
        case "stitched_grids": points = [Point(-456,155),Point(647,-130)]
        default:
            if profile.mass>0.69 { points.append(Point(width*0.53,-depth*0.29)) }
        }
        hubs = points
    }
    private static func signOf(_ x: Double) -> Double { x<0 ? -1:1 }

    // Sample cross-sections of the unmodified hillside. A lower cut and
    // gentler side slopes justify moving the whole settlement sideways.
    // Smooth the alternatives twice before projecting collectors and lots,
    // keeping the same alignment in the housing and activity calculations.
    mutating func fitValley(ground: (Point) -> Double) {
        guard site.geo=="hills" || site.geo=="mountains" else { return }
        let n = max(8,Int(halfWidth/92))
        var shifts = [Double]()
        for i in 0...n {
            let x = halfWidth*(2*Double(i)/Double(n)-1)
            let center = site.center+Point(x,valley(x))
            var best = Double.infinity, shift = 0.0
            for k in -4...4 {
                let z = Double(k)*31
                let p = center+Point(0,z), step = Point(0,57)
                let up = ground(p+step), down = ground(p-step)
                let earth = abs(ground(p)-site.elevation(p))
                let cost = earth+0.63*abs(up-down)+0.0014*z*z
                if cost<best { best = cost; shift = z }
            }
            shifts.append(shift)
        }
        for _ in 0..<2 {
            let old = shifts
            for i in 1..<n { shifts[i] = (old[i-1]+2*old[i]+old[i+1])*0.25 }
        }
        valleyOffsets = shifts
    }

    // In the hills the centres follow the old valley road. Fade to a
    // straight tangent where the road joins its regional approach.
    func valley(_ x: Double) -> Double {
        let z: Double
        switch site.family {
        case "high_streets": z = 156*sin(x*0.0027+phase)+34*sin(x*0.0069+phase)
        case "hillside_steps": z = 74*sin(x*0.0038+phase)-0.045*x
        case "harbour_fingers": z = 54*sin(x*0.0061+phase)
        default: return 0
        }
        let fadeOut = fade(halfWidth,halfWidth*0.66,abs(x))
        if valleyOffsets.isEmpty || fadeOut==0 { return z*fadeOut }
        let n = valleyOffsets.count-1
        let u = (x/halfWidth+1)*Double(n)/2
        let i = max(0,min(n-1,Int(u)))
        return (z+blend(valleyOffsets[i],valleyOffsets[i+1],u-Double(i)))*fadeOut
    }

    func evaluate(_ p: Point) -> (activity: Double, cover: Double, distance: Double) {
        var u = p-site.center
        let run = u.x - (site.geo=="islands" ? (u.x<0 ? -810:810):0)
        u.y -= valley(run)
        let x = run/halfWidth
        let z = u.y/halfDepth
        let edge = 0.055*sin(u.x*0.011+phase)+0.075*cos(u.y*0.008-2*phase)
        let marsh = site.family=="lane_grid"
        let broken = 0.10*sin(u.x/265+u.y/188+phase)+0.057*cos(u.y/133-u.x/226)
        let reach = hypot(x,z)+edge+(marsh ? 0.11*sin(u.x/214+u.y/131+phase):broken)
        let corridor = exp(-pow(u.y/140,2))
        let size = profile.mass, compact = profile.density.index
        let inner = 0.19+0.38*size
        let outer = 0.88+0.34*size-0.12*compact
        var cover = 1-fade(inner,outer,reach)
        cover = max(cover,(0.23+size*0.17)*corridor*(1-fade(0.76,1.15,abs(x))))
        var activity = 0.0, distance = Double.infinity
        for (i,hub) in hubs.enumerated() {
            let q = u-hub
            let range = hypot(q.x,q.y*(marsh ? 1.12:hubs.count>1 ? 1.4:1.05))
            let weight = i==0 ? 1.0:0.62+0.27*size
            let falloff = (154+523*size)*(1.14-0.29*compact)
            let radius = marsh ? falloff*(i==0 ? 0.86:i==1 ? 0.69:0.42):
                falloff*(i==0 ? 1:i==1 ? 0.83:0.71)
            let peak = weight*exp(-pow(range/radius,1.52))
            activity = max(activity,peak)
            distance = min(distance,range)
        }
        activity = min(1,activity+0.15*cover+0.07*corridor)
        cover = min(1,max(cover,activity*0.86))
        return (activity,cover,distance)
    }
}

/// A spatial record of successive surveys. It is evaluated once when lots
/// are built. Neighbours share inherited dimensions, with infill at busy sites.
enum Fabric: String, CaseIterable {
    case market, extensionStreet, village, redevelopment
    var pitch: Double {
        switch self {
        case .market: return 12
        case .extensionStreet: return 17
        case .village: return 23
        case .redevelopment: return 25
        }
    }
}

extension DistrictPlan {
    func fabric(at p: Point) -> Fabric {
        let f = evaluate(p)
        var q = p-site.center
        if site.geo=="islands" { q.x -= q.x<0 ? -810:810 }
        q.y -= valley(q.x)
        let trace = sin(q.x/204+phase)*0.54 + cos(q.y/167-q.x/234+phase)*0.46
        let angle = 0.23*sin(phase+Double(site.i))
        let oldRoad = abs(q.y-q.x*angle-57*sin(q.x/276+phase))
        let oldest = site.family=="station_chain" ? 1:0
        let historic = simd_distance(p-site.center,hubs[oldest])
        let heritage = 114+143*profile.mass+40*trace
        if historic<heritage || (oldRoad<62+29*trace && f.activity>0.41) { return .market }
        if f.activity>0.6 && (trace>0.05 || f.distance<183) { return .redevelopment }
        if f.cover<0.32+0.13*trace || (f.distance<170 && f.activity<0.56) { return .village }
        return .extensionStreet
    }
}
