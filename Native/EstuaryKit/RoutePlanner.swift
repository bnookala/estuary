import Foundation
import simd

/// Rise per metre of horizontal alignment, independent of mesh resolution.
enum Alignment {
    case road, railway
    var grade: Double { self == .road ? 0.07:0.03 }
    static let sea = -3.18
    static let deck = 24.0
    static let inlandClearance = 8.0
    static let structureCost = 10.0
}

struct RouteSample {
    let point: Point
    let distance, ground: Double
    var level: Double
    let water, creek: Bool
}

struct Route {
    let samples: [RouteSample]
    let cost: Double
    var length: Double { samples.last!.distance }
    /// Metres of deck within an interval of the alignment. A wet flag
    /// describes the span ending at that sample, including a narrow creek.
    func waterLength(from lower:Double = 0,to upper:Double = .infinity) -> Double {
        var total = 0.0
        for (a,b) in zip(samples,samples.dropFirst()) {
            if a.distance >= upper { break }
            if b.water || b.creek {
                total += max(0,min(upper,b.distance)-max(lower,a.distance))
            }
        }
        return total
    }
    var usesStructure: Bool { samples.contains { $0.water || $0.creek || $0.ground > $0.level+4 } }
}

/// Keep later links out of existing streets and previously chosen corridors.
struct RoadReserve {
    var airport: AirportPlan?
    private var occupied = Set<SIMD2<Int>>()
    private func cell(_ p: Point) -> SIMD2<Int> {
        SIMD2(Int(floor(p.x/40)),Int(floor(p.y/40)))
    }
    func contains(_ p: Point) -> Bool { airport?.contains(p,margin:42) == true || occupied.contains(cell(p)) }
    mutating func add(_ a: Point,_ b: Point) {
        let count = max(1,Int(ceil(simd_distance(a,b)/24)))
        for i in 0...count {
            let c = cell(a+(b-a)*(Double(i)/Double(count)))
            for x in -1...1 {
                for z in -1...1 { occupied.insert(c &+ SIMD2(x,z)) }
            }
        }
    }
}

/// Search a cross section of the valley at each station. The progression
/// along the chord keeps routes simple while allowing large lateral bends.
struct RoutePlanner {
    let ground: (Point) -> Double
    let creeks: [Creek]
    let reserve: RoadReserve
    let mode: Alignment
    let limit: Double
    // A shared deck must satisfy the shorter, inside rail on curves.
    let waterLevel: ((Point) -> Double?)?
    var trackOffset = 0.0
    var minimumLevel: ((Point)->Double)?

    init(mode: Alignment = .road, creeks: [Creek] = [], reserve: RoadReserve = RoadReserve(),
         limit: Double = 27648, waterLevel: ((Point) -> Double?)? = nil, ground: @escaping (Point) -> Double) {
        self.waterLevel = waterLevel
        self.mode = mode
        self.creeks = creeks
        self.reserve = reserve
        self.limit = limit
        self.ground = ground
    }

    private struct Survey {
        let y: Double
        var deck = -Double.infinity
        var water = false, creek = false
    }

    private func survey(_ p: Point) -> Survey {
        var s = Survey(y:ground(p))
        if s.y < Alignment.sea+1 {
            s.water = true
            s.deck = Alignment.deck
        }
        // Inland water has its own falling profile above the sea datum.
        if let stage = waterLevel?(p), stage>Alignment.sea {
            s.deck = max(s.deck,stage+Alignment.inlandClearance)
            s.creek = true
        }
        for creek in creeks {
            let q = p-creek.origin
            let run = simd_dot(q,creek.direction)
            if run < -80 || run>creek.length+80 || abs(simd_dot(q,creek.normal))>creek.amplitude+95 { continue }
            if creek.bankDistance(p)<12 {
                s.deck = max(s.deck,creek.level(run)+8)
                s.creek = true
            }
        }
        return s
    }

    /// Price each metre once. Small changes to the roadbed are ordinary
    /// earthworks. A deep cut requires a tunnel, a high fill a viaduct.
    private func rate(_ s: Survey,_ level: Double) -> Double {
        let gap = level-s.y
        let structure = s.water || s.creek || gap < -4
        let base = structure ? Alignment.structureCost:1
        // The deck still costs ten times the dry alignment. Extra-tall
        // piers also need foundations, even on nominally dry land.
        let clearance = s.water ? Alignment.deck:s.creek ? s.deck:s.y+5
        let height = max(0,level-clearance)
        if structure { return base+height*0.125 }
        if gap>5 { return 2+height*0.16 }
        return base+max(0,abs(gap-0.55)-0.8)*0.24
    }

    // Enforce the two junctions and every minimum clearance simultaneously.
    // The max of descending cones gives the lowest legal bridge approaches.
    // A fixed endpoint higher than its reachable envelope rejects that path.
    func profile(_ path: [Point],start: Double,end: Double) -> Route? {
        guard path.count>=2 else { return nil }
        var points = [path[0]]
        for (a,b) in zip(path,path.dropFirst()) {
            let count = max(1,Int(ceil(simd_distance(a,b)/22)))
            for i in 1...count {
                let p = i==count ? b:a+(b-a)*(Double(i)/Double(count))
                if simd_distance_squared(p,points.last!)>0.01 { points.append(p) }
            }
        }
        guard points.count>1 else { return nil }
        let n = points.count-1
        var stations = [RouteSample]()
        var floor = [Double](repeating:-.infinity,count:n+1)
        var run = 0.0
        let grade = mode.grade-0.0001
        for i in 0...n {
            let p = points[i]
            let h = ground(p)
            var water = false, creek = false
            if i>0 {
                let a = points[i-1]
                run += simd_distance(a,p)
                // A stream or a sliver of open water may lie between vertices.
                var previous = a, priorCreek = false
                var deck = -Double.infinity
                for j in 0...4 {
                    let at = a+(p-a)*(Double(j)/4)
                    let probe = survey(at)
                    // The highest point on a falling river can be just
                    // inside the bank, between two regular probes. Locate
                    // the wet edge to within 1.4 mm on a 22 m span.
                    if j>0 && priorCreek != probe.creek, let waterLevel {
                        var wet = probe.creek ? at:previous
                        var dry = probe.creek ? previous:at
                        for _ in 0..<12 {
                            let mid = (wet+dry)*0.5
                            if let h = waterLevel(mid), h>Alignment.sea {
                                wet = mid
                                deck = max(deck,h+Alignment.inlandClearance+0.002)
                            } else { dry = mid }
                        }
                    }
                    previous = at
                    priorCreek = probe.creek
                    water = water || probe.water
                    creek = creek || probe.creek
                    deck = max(deck,probe.deck)
                }
                floor[i] = max(floor[i],deck)
                floor[i-1] = max(floor[i-1],deck)
            }
            if let level = minimumLevel { floor[i] = max(floor[i],level(p)) }
            stations.append(RouteSample(point:p,distance:run,ground:h,level:h+0.62,water:water,creek:creek))
        }
        floor[0] = max(floor[0],start)
        floor[n] = max(floor[n],end)
        var step = [0.0]
        for i in 1...n {
            var length = stations[i].distance-stations[i-1].distance
            if trackOffset>0 {
                let previous = simd_normalize(points[i]-points[max(0,i-2)])
                let next = simd_normalize(points[min(n,i+1)]-points[i-1])
                length -= simd_length(next-previous)*trackOffset
                guard length>0 else { return nil }
            }
            step.append(grade*length)
            floor[i] = max(floor[i],floor[i-1]-step[i])
        }
        for i in (0..<n).reversed() { floor[i] = max(floor[i],floor[i+1]-step[i+1]) }
        guard floor[0]<=start+1e-7, floor[n]<=end+1e-7 else { return nil }
        // Upper cones propagate backwards from low ground and the shore.
        // Try several earthwork allowances, then price the complete fitted
        // profiles. Even a short tunnel can remove a very tall viaduct.
        var crosses = [Survey]()
        for i in 1...n {
            let u = stations[i-1], v = stations[i]
            let mid = (u.point+v.point)/2
            var cross = survey(mid)
            cross.water = v.water
            cross.creek = v.creek
            if v.creek { cross.deck = max(cross.deck,floor[i]) }
            crosses.append(cross)
            if u.distance>115 && run-v.distance>115 && reserve.contains(mid) { return nil }
            if max(abs(mid.x),abs(mid.y))>limit { return nil }
        }
        var best: Route?
        var height = floor
        for allowance in [0.67,4.0,11.0,27.0] {
            for i in 0...n {
                height[i] = max(floor[i],stations[i].ground+allowance)
            }
            height[0] = start
            height[n] = end
            for i in 1...n { height[i] = min(height[i],height[i-1]+step[i]) }
            for i in (0..<n).reversed() { height[i] = min(height[i],height[i+1]+step[i+1]) }
            // Draw the line back towards grade inside the feasible envelope.
            if allowance>1 {
                var target = floor
                for i in 0...n {
                    target[i] = min(height[i],max(floor[i],stations[i].ground+0.62))
                }
                for i in 1...n { target[i] = max(target[i],target[i-1]-step[i]) }
                for i in (0..<n).reversed() { target[i] = max(target[i],target[i+1]-step[i+1]) }
                height = target
            }
            if trackOffset>0 {
                // Keep small undulations from swallowing sleepers. Raise
                // shallow cuts inside the two endpoint cones. Preserve the
                // priced tunnel wherever a real ridge blocks the way.
                var cap = [start]
                for i in 1...n { cap.append(cap[i-1]+step[i]) }
                cap[n] = end
                for i in (0..<n).reversed() { cap[i] = min(cap[i],cap[i+1]+step[i+1]) }
                for i in 1..<n where stations[i].ground-height[i]<4 {
                    height[i] = max(height[i],min(cap[i],stations[i].ground+0.71))
                }
                for i in 1...n { height[i] = max(height[i],height[i-1]-step[i]) }
                for i in (0..<n).reversed() { height[i] = max(height[i],height[i+1]-step[i+1]) }
            }
            var cost = 0.0
            for i in 1...n {
                cost += (stations[i].distance-stations[i-1].distance)*rate(crosses[i-1],(height[i]+height[i-1])/2)
            }
            if cost<(best?.cost ?? .infinity) {
                for i in 0...n { stations[i].level = height[i] }
                best = Route(samples:stations,cost:cost)
            }
        }
        return best
    }

    // Independent searches supply candidate lines. The same construction
    // prices and grade checks then decide between their rounded profiles.
    private enum Strategy: CaseIterable {
        case construction, contours, steadyClimb, shoreline, reachableGround
    }

    private struct Label {
        var price = Double.infinity
        var level = 0.0
        var heading = 0.0
        var previous = 0
    }

    private func search(_ a: Point,_ b: Point,_ start: Double,_ end: Double,
                        _ lead: Double,_ tail: Double,strategy: Strategy) -> [Point] {
        let length = simd_distance(a,b)
        let along = (b-a)/length, across = Point(-along.y,along.x)
        let count = max(6,Int(ceil(length/125)))
        let step = length/Double(count), width = step*0.79
        let extent = min(74,Int(ceil(min(7100,length*0.83)/width)))
        let stride = 2*extent+1
        func point(_ i: Int,_ j: Int) -> Point {
            a+along*(Double(i)*step)+across*(Double(j-extent)*width)
        }
        func roof(_ p: Point) -> Double {
            min(start+(lead+simd_distance(p,a))*mode.grade,
                end+(tail+simd_distance(p,b))*mode.grade)
        }
        var grid = [Label](repeating:Label(),count:(count+1)*stride)
        grid[extent] = Label(price:0,level:start,heading:0,previous:extent)
        for i in 1...count {
            let reach = min(extent,min(i,count-i)*3)
            for j in (extent-reach)...(extent+reach) {
                let p = point(i,j)
                if max(abs(p.x),abs(p.y))>limit || reserve.contains(p) { continue }
                let here = survey(p)
                if here.deck>roof(p)-2 { continue }
                var best = Label()
                for k in max(0,j-3)...min(stride-1,j+3) {
                    let prev = grid[(i-1)*stride+k]
                    if !prev.price.isFinite { continue }
                    let q = point(i-1,k)
                    let dist = simd_distance(q,p)
                    let heading = atan2(Double(j-k)*width,step)
                    let bend = heading-prev.heading
                    let mid = (q+p)/2
                    if reserve.contains(mid) { continue }
                    let halfway = survey(mid)
                    if halfway.deck>roof(mid)-2 { continue }
                    let goal = min(roof(p),max(here.y+0.62,here.deck))
                    let rise = dist*mode.grade
                    let y = min(prev.level+rise,max(prev.level-rise,goal))
                    let approach = max(0,abs(y-end)-mode.grade*(simd_distance(p,b)+tail))
                    let rateHere = rate(here,y)
                    let rateMid = rate(halfway,(prev.level+y)/2)
                    // A second pass favours local contours over the running
                    // estimate, which can be biased after a steep pass.
                    let slope = abs(ground(q)-here.y)/dist
                    let rough = min(9,max(0,slope-mode.grade)*38)
                    let land: Double
                    switch strategy {
                    case .contours: land = 1+rough
                    case .steadyClimb:
                        let ideal = blend(start,end,Double(i)/Double(count))
                        let delta = abs(ideal-here.y)
                        land = 1+min(7,delta/22)+rough*0.25
                    case .shoreline: land = 1+rough*0.035
                    case .reachableGround:
                        let minY = max(start-(lead+simd_distance(a,p))*mode.grade,
                                       end-(tail+simd_distance(b,p))*mode.grade)
                        let estimated = min(roof(p),max(minY,goal))
                        land = rate(here,estimated)+rough*0.22
                    case .construction: land = 0.5*(rateHere+rateMid)+rough*0.16
                    }
                    let water = (here.water || here.creek ? 0.5:0)+(halfway.water || halfway.creek ? 0.5:0)
                    let price = prev.price+dist*(land*(1-water)+water*Alignment.structureCost) +
                        122*bend*bend+0.22*approach
                    if price<best.price { best = Label(price:price,level:y,heading:heading,previous:k) }
                }
                grid[i*stride+j] = best
            }
        }
        guard grid[count*stride+extent].price.isFinite else { return [] }
        var result = [b], j = extent
        for i in (1...count).reversed() {
            j = grid[i*stride+j].previous
            result.append(point(i-1,j))
        }
        return result.reversed()
    }

    func route(_ a: Point,_ b: Point,start: Double,end: Double,
               depart: Point,arrive: Point) -> Route? {
        let run = simd_distance(a,b)
        guard run>0.1 else { return nil }
        let stub = min(335,run*0.12)
        let u = a+depart*stub, v = b+arrive*stub
        let length = simd_distance(u,v)
        let along = (v-u)/length, normal = Point(-along.y,along.x)
        var best: Route?
        func consider(_ path: [Point]) {
            guard !path.isEmpty else { return }
            var pts = [a]+path+[b]
            // Round bends before evaluating heights and final construction
            // cost. This prevents a shortcut from inheriting excess rise.
            for _ in 0..<(trackOffset>0 ? 4:2) {
                var next = [a]
                for (p,q) in zip(pts,pts.dropFirst()) {
                    next.append(p+(q-p)*0.25)
                    next.append(p+(q-p)*0.75)
                }
                next.append(b)
                pts = next
            }
            if let route = profile(pts,start:start,end:end), route.cost < (best?.cost ?? .infinity) {
                best = route
            }
        }
        consider([u,v])
        // Even a short bridge can look cheap on a long chord. Always
        // price a land alternative before committing to a structure.
        if let best, best.cost<run*(trackOffset>0 ? 1.14:1.035),
           !best.usesStructure { return best }
        for strategy in Strategy.allCases {
            if let best, strategy != .construction && strategy != .contours && !best.usesStructure && best.cost<run*1.65 { break }
            consider(search(u,v,start,end,stub,stub,strategy:strategy))
        }
        // On a large change of altitude even the shortest valley path may
        // lack the run to meet the street at either end. Explore wider bends.
        let required = abs(end-start)/mode.grade
        if (best?.cost ?? .infinity)>run*2.4 {
            let excursion = max(0.15*length,sqrt(max(0,required*required-length*length))*0.58)
            for scale in [0.55,1.0,1.5,2.2,3.25,4.6,6.0] {
                for sign in [-1.0,1] {
                    let shift = sign*scale*excursion
                    consider((0...24).map { i in
                        let t = Double(i)/24
                        return u+(v-u)*t+normal*(shift*sin(t * .pi))
                    })
                }
                if best != nil && scale>2.5 { break }
            }
        }
        return best
    }
}
