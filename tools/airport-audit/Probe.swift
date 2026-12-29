// The runner prepends the original Window Seat Motion, MainGearSteering,
// GroundPath and TakeoffRoll definitions in this same, temporary Swift file
// so that their private access and the application projects stay intact.
import Foundation
import simd

enum FlightError: Error { case invalid(String) }

private struct Field: Decodable {
    let family, layout: String
    let seed: Int
    let turns: [Turnaround]
}
private struct Turnaround: Decodable {
    let changes: [String:Int]
    let frames: [[Double]]
    // Minimal pose conversion for a field at zero yaw. Preserve repeated
    // samples at each stop. The fourth value is a speed limit, not a time.
    func rows(_ a: String, _ b: String, reverse: Bool = false) -> [[Double]] {
        let start = changes[a]!, end = changes[b]!
        return (start...end).map { i in
            let p = frames[i], q = frames[min(i+1,end)]
            let v = 2*hypot(q[0]-p[0],q[1]-p[1])
            return [p[0],-p[1],angleDelta(90+p[2]/radians+(reverse ? 180:0)),v]
        }
    }
}
private struct Check: Encodable {
    var lostHolds = 0, lostQueues = 0, count = 0
    var plannedHolds = 0.0, replayHolds = 0.0, plannedQueues = 0.0, replayQueues = 0.0
    var worstPushEndpoint = 0.0, worstTaxiEndpoint = 0.0, worstArrivalEndpoint = 0.0
    var pushLimit = 0, taxiOutLimit = 0, inboundLimit = 0
    let rollDistance, rollDuration, liftSpeed, rotate, touchdown: Double
    init(_ p: Aircraft) {
        let roll = TakeoffRoll(plane:p)
        rollDistance = roll.length
        rollDuration = roll.duration
        liftSpeed = roll.speed
        rotate = p.rotate
        touchdown = p.approach-5
    }

    // Apply the native one-second wheel command to the retimed paths. The
    // moving portion of line-up is deliberately included in outbound taxi.
    private func clips(_ path: GroundPath, _ p: Aircraft, from start: Double = 0) -> Bool {
        for t in stride(from:start,through:path.motion.duration,by:0.1) {
            let turn = angleDelta(path.at(t+0.5).1-path.at(t-0.5).1)
            let base = p.reference - (p.noseWheel ?? 4)
            if atan(abs(turn)*radians*base/max(1,path.at(t).2))/radians > 42 { return true }
        }
        return false
    }

    mutating func test(_ f: Turnaround, _ p: Aircraft) {
        let c = f.changes
        let outbound = f.rows("taxiOut","takeoff")
        let push = GroundPath(f.rows("pushback","taxiOut",reverse:true), reverse:true,exitHeading:outbound[0][2])
        let taxi = GroundPath(outbound,plane:p)
        let arrival = GroundPath(f.rows("landing","parked"),startSpeed:p.approach-5,plane:p)
        count += 1
        func dwell(_ a: String, _ b: String) -> (Double,Double) {
            let i = c[a]! - c["taxiOut"]!, j = c[b]! - c["taxiOut"]!
            return (Double(j-i)/2,taxi.motion.times[j]-taxi.motion.times[i])
        }
        let (hold,h) = dwell("holdShort","lineUp"), (queue,q) = dwell("queue","advance")
        if hold > 0 && h < 0.001 { lostHolds += 1 }
        if queue > 0 && q < 0.001 { lostQueues += 1 }
        plannedHolds += hold
        replayHolds += h
        plannedQueues += queue
        replayQueues += q
        func error(_ path: GroundPath,_ key: String) -> Double {
            let point = f.frames[c[key]!]
            return distance(path.at(path.motion.duration).0, XY(point[0],-point[1]))
        }
        worstPushEndpoint = max(worstPushEndpoint,error(push,"taxiOut"))
        worstTaxiEndpoint = max(worstTaxiEndpoint,error(taxi,"takeoff"))
        worstArrivalEndpoint = max(worstArrivalEndpoint,error(arrival,"parked"))
        if clips(push,p) { pushLimit += 1 }
        if clips(taxi,p) { taxiOutLimit += 1 }
        if clips(arrival,p,from:arrival.motion.times[c["taxiIn"]!-c["landing"]!]) { inboundLimit += 1 }
    }
}
@main private struct Probe {
    static func main() throws {
        let args = CommandLine.arguments
        let root = URL(fileURLWithPath:args[1])
        let catalogue = try Catalogue.load(at:root)
        let control = try Airfield.load(catalogue.airports.first { $0.code=="SFO" }!,at:root)
        print("Window Seat control SFO",control.departure,control.depGate,control.outbound.count,"outbound points")
        let sites = try JSONDecoder().decode([Field].self,from:Data(contentsOf:URL(fileURLWithPath:args[2])))
        var results = [String:Check]()
        for p in catalogue.fleet {
            var check = Check(p)
            for site in sites where p.id != "a388" || site.layout != "compact" {
                for f in site.turns { check.test(f,p) }
            }
            results[p.id] = check
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        try encoder.encode(results).write(to:URL(fileURLWithPath:args[3]))
    }
}
