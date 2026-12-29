import Foundation
import simd

enum TrafficControl { case signal, stop, priority }

/// One incoming lane group, shared by pavement paint, roadside hardware
/// and the motion planner. Distances are measured away from the node.
struct TrafficApproach {
    static let cycle = 60.0
    // Leave the entire 3.3 m zebra beyond the perpendicular pavement,
    // including a 2.3 m sidewalk and a margin for skew and depth overlap.
    // The same two-metre allowance is applied to the paint in World.metal.
    static let zebraInset = 2.0
    let center, outward: Point
    let width, stopLine: Double
    let control: TrafficControl
    let crosswalk: Bool
    let offset: Float
    let openSeconds: Double

    var requiresFullStop: Bool { control == .stop }

    func phase(at seconds: Double) -> Double {
        let t = seconds + Double(offset)
        return t - floor(t / Self.cycle) * Self.cycle
    }

    func mayEnter(at seconds: Double) -> Bool {
        phase(at:seconds) < openSeconds
    }

    /// Crossing this arm is concurrent with the perpendicular green.
    /// For a side-street stop, leave the marked walk free after its gap.
    func pedestrianWalk(at seconds: Double) -> Bool {
        guard crosswalk else { return false }
        let start = control == .signal ? 30.0 : 14.0
        let t = phase(at:seconds)
        return t >= start && t < start+14
    }

    func earliest(time: Double) -> Double {
        let t = phase(at:time)
        return t < openSeconds ? time : time + (Self.cycle - t)
    }

    /// The near-side signal is in the sidewalk next to the crosswalk.
    /// The sign stands at the stop bar. The existing city drives on the left.
    var pole: Point {
        let shoulder = Point(-outward.y,outward.x)
        // Leave both the tactile panel and the 3.3 m zebra unobstructed.
        let inset = control == .signal ? 1.1 : 0
        return center + outward * (stopLine-inset) + shoulder * (width/2+0.92)
    }

    func install(in batch: inout CivicBatch, base: Double) {
        guard control != .priority else { return }
        let yaw = -atan2(outward.x,outward.y)
        if control == .signal {
            batch.add("trafficSignal",pole,base,yaw,1,1,1,0x202528,67,3,phase:offset)
        } else {
            batch.add("stopSign",pole,base,yaw,1,1,1,0xbc2419,6,3)
        }
    }
}

/// Classify real survey junctions only. Crossing in projection, two-arm
/// bends and footways cannot install equipment or stop through traffic.
struct TrafficJunctions {
    private var controls = [Int:TrafficApproach]()

    func approach(_ segment: Int, atEnd: Bool) -> TrafficApproach? {
        controls[2*segment + (atEnd ? 1:0)]
    }

    private struct Arm {
        let key: Int
        let center, axis: Point
        let width, length, setback, strip: Double
    }

    init(graph: CitySurvey.Graph, widths: [Double], mouths: StreetMouths, origin: Point) {
        var nodes = [Point:[Int]]()
        nodes.reserveCapacity(graph.segments.count)
        for (i,e) in graph.segments.enumerated() where !e.footpath {
            let a = ApproachIndex.node(e.a), b = ApproachIndex.node(e.b)
            if a == b { continue }
            nodes[a,default:[]].append(2*i)
            nodes[b,default:[]].append(2*i+1)
        }
        for (point,keys) in nodes where keys.count == 3 || keys.count == 4 {
            let arms = keys.map { key -> Arm in
                let e = graph.segments[key/2], atEnd = key%2 == 1
                let p = atEnd ? e.b:e.a, q = atEnd ? e.a:e.b
                let width = widths[key/2]
                let cut = mouths.cut(p,toward:q,width:width,atEnd:atEnd)
                let length = simd_distance(p,q)
                let opposite = mouths.cut(q,toward:p,width:width,atEnd:!atEnd)
                let profile = StreetMouths.Profile(start:cut,finish:opposite,run:length)
                return Arm(key:key,center:p,axis:(q-p)/length,width:width,length:length,
                           setback:max(cut.negative,cut.positive),strip:length/Double(profile.count))
            }
            classify(arms,world:point+origin)
        }
    }

    private mutating func classify(_ arms:[Arm], world:Point) {
        // Prefer the wider through carriageway. An angular tiebreak makes
        // the choice stable when a segment is reversed or renumbered.
        var main = (0,0), best = -Double.infinity
        for i in arms.indices {
            for j in (i+1)..<arms.count {
                let a = arms[i], b = arms[j], dot = simd_dot(a.axis,b.axis)
                guard dot < -0.89 else { continue }
                let score = min(a.width,b.width) - dot + abs(a.axis.x-b.axis.x)*0.001
                if score > best { main = (i,j); best = score }
            }
        }
        guard main.0 != main.1 else { return }
        let trunk = arms[main.0], other = arms[main.1]
        let branch = arms.indices.filter { $0 != main.0 && $0 != main.1 }
        let minor = arms[branch[0]]
        // Do not apply a shared green to two non-opposing arms.
        if branch.count == 2 && simd_dot(minor.axis,arms[branch[1]].axis) > -0.89 { return }
        let broad = min(trunk.width,other.width)
        let narrow = branch.map { arms[$0].width }.min()!
        guard arms.allSatisfy({ arm in
            // Keep both ends of a short block clear of competing paint
            // and ensure the full crosswalk fits on the first terrain strip.
            return arm.setback > 0 && arm.length > 2*arm.setback+17 &&
                arm.setback+6+TrafficApproach.zebraInset < arm.strip && arm.width >= 5.5
        }) else { return }
        let signal = broad >= 9.5 && (narrow >= 9.5 || (broad >= 12.5 && branch.count == 2))
            && arms.allSatisfy { $0.length >= 38 }
        let allStop = !signal && branch.count == 2 && abs(broad-narrow) < 1
        // Whole seconds are exactly representable in the instance buffer.
        // Adjacent tiles use the same clock at the same centimetre key.
        let x = Int64((world.x*100).rounded()), z = Int64((world.y*100).rounded())
        let seed = (x &* 73856093) ^ (z &* 19349663)
        let base = Int(seed.magnitude % 60)
        for (i,arm) in arms.enumerated() {
            let side = branch.contains(i)
            let control:TrafficControl = signal ? .signal : (allStop || side ? .stop:.priority)
            let walk = signal || (control == .stop && !allStop && broad >= 9.5)
            let distance = arm.setback + (walk ? 5.4+TrafficApproach.zebraInset:2.3)
            // Signal: 24 s green, 3 s amber, 3 s clearance, then reverse.
            // Stop-controlled side streets take a gap in through traffic.
            // Entry windows in the base clock: [43,24) wrapping for the
            // through pair and [30,37) for side streets. Dwell is separate.
            let alternating = signal || allStop
            let shift = side ? 30 : (alternating ? 0:17)
            let open = alternating ? 24.0 : (side ? 7:41)
            controls[arm.key] = TrafficApproach(center:arm.center,outward:arm.axis,width:arm.width,
                stopLine:distance,control:control,crosswalk:walk,
                offset:Float((base+shift)%60),openSeconds:open)
        }
    }
}
