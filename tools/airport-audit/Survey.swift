import Foundation
import simd

// Diagnostic projection of Estuary's real internal objects. No copied gate,
// taxi or runway layout. Coordinates are in the airport's own metre frame.
struct AirportAuditRow: Encodable {
    struct Stand: Encodable {
        let nose,entry: Point
        let bridge: Point?
        let scale: Double?
        let gate: Int?
        let heavy,mainTerminal:Bool
    }
    struct Strip: Encodable {
        let start,end: Point
        let width: Double
        let names: [String]
        let primary: Bool
    }
    struct Board: Encodable {
        let center, forward: Point
        let panels: [String]
    }
    struct Actor: Encodable {
        let model:String
        let point:Point
        let heading:Double
    }
    struct Turn: Encodable {
        let aircraft:String
        let paths: [[Point]]
        let names: [[String]]
        let stand,inbound,outbound,start: Int
        let changes: [String:Int]
        let frames: [[Double]]
        let bridgeRoot,bridgeDoor:Point
        let crew:[Int:[Actor]]
    }
    let family,layout: String
    let island,sample,west: Bool
    let seed: UInt32
    let stands: [Stand]
    let strips: [Strip]
    let routes,missing,unnamed: Int
    let active,holds,lanes: Int
    let turns: [Turn]
    let segments: [[Point]]
    let buildings,aprons: [[Point]]
    let laneIDs: [String]
    let laneOneWay:[Bool]
    let laneWidths:[Double]
    let arrows, stopBars: [Board]
    let nextSteps: [[Point]]
    let gatePaths: [[[Point]]]
    let namesWithoutSigns,endsWithoutSigns: [String]
    let holdsWithoutSigns: Int
    let airliners,unmatched,offWaterSupport: Int

    // Curved concourses and star piers have their own meshes. Walk the
    // floor edges of the actual wall triangles, keeping the open courts.
    private static let shells:[String:[[Point]]] = {
        var bytes=Data()
        var d=Directory(version:1,land:0,seed:0,bytes:0,phase:0,gates:[],crossingTime:0,
                        meshes:[:],draws:[],tracks:[],stops:[],channel:[],city:.init(offset:0,count:0))
        AirportPlan.installRingMeshes(to:&bytes,directory:&d)
        AirportPlan.installCrescent(to:&bytes,directory:&d)
        AirportPlan.installStarMeshes(to:&bytes,directory:&d)
        return bytes.withUnsafeBytes { raw in
            let values=raw.bindMemory(to:Float.self)
            return d.meshes.mapValues { mesh in
                func floor(_ i:Int)->Point {
                    let k=mesh.offset/4+i*7
                    return Point(Double(values[k]),Double(values[k+2]))
                }
                var next=[Point:Point](), starts=[Point]()
                for i in stride(from:0,to:mesh.count,by:3) {
                    for j in 0..<3 {
                        let a=i+j,b=i+(j+1)%3
                        guard values[mesh.offset/4+a*7+1]==0,values[mesh.offset/4+b*7+1]==0 else { continue }
                        starts.append(floor(a))
                        next[floor(a)]=floor(b)
                    }
                }
                var loops=[[Point]]()
                for start in starts where next[start] != nil {
                    var p=start, loop=[Point]()
                    while let q=next.removeValue(forKey:p) { loop.append(p); p=q }
                    // Use the same winding as rectangular footprints. Reverse
                    // the inner wall as well so each courtyard stays open.
                    if p==start && loop.count>2 { loops.append(loop.reversed()) }
                }
                return loops
            }
        }
    }()

    init(_ plan: AirportPlan, sample: Bool) {
        family = String(describing:plan.family)
        seed = plan.seed
        island = plan.reclamation != nil
        layout = plan.family.largeSite ? plan.crossingLayout.rawValue:"compact"
        self.sample = sample
        let airfield = Airfield(plan)
        let site = airfield.assemble()
        let net = site.network
        let ops = AirportTraffic(plan:plan,network:net,model:site.model)
        west = ops.reverse
        active = ops.flights.count
        let sides=site.model.parts.filter { $0.mesh == "surface" && $0.color == 0xb95035 && $0.depth == 0.68 }
        let bridges = site.model.parts.filter { $0.mesh == "drum" && $0.width == 4.6 }
        // Pair a designated arrival and departure stream with each contact
        // gate for the apron zoning study. Use the same flow as the schedule.
        let inbound = 0, outbound = plan.activeRunways.count-1
        gatePaths = sample ? net.stands.indices.filter { net.stands[$0].isContact }.map { i in
            [net.route(stand:i,runway:inbound,reverse:ops.reverse,arriving:true)!,
             net.route(stand:i,runway:outbound,reverse:ops.reverse,arriving:false)!]
        } : []
        laneIDs = sample ? net.lanes.map(\.name) : []
        laneOneWay = sample ? net.lanes.map(\.oneWay) : []
        laneWidths = sample ? net.lanes.map(\.width) : []
        segments = net.lanes.map { [$0.a,$0.b] }
        func footprint(_ part:SiteModel.Part) -> [Point] {
            let u = part.axis*(part.width/2)
            let v = Point(-part.axis.y,part.axis.x)*(part.depth/2)
            let p = part.position
            if part.mesh == "drum" {
                return (0..<32).map { i in
                    let angle = Double(i)*Double.pi/16
                    return p + u*cos(angle) + v*sin(angle)
                }
            }
            return [p-u-v,p+u-v,p+u+v,p-u+v]
        }
        buildings = sample ? site.model.parts.flatMap { part -> [[Point]] in
            guard part.y<4,part.height>4,part.width*part.depth>200 else { return [] }
            if part.mesh=="block" || part.mesh=="drum" { return [footprint(part)] }
            guard let loops=Self.shells[part.mesh] else { return [] }
            let u=part.axis*part.width,v=Point(-part.axis.y,part.axis.x)*part.depth
            return loops.map { path in path.map { p in part.position + u*p.x + v*p.y } }
        } : []
        aprons = sample ? site.model.parts.filter {
            $0.mesh == "surface" && $0.color == airfield.slab && $0.width*$0.depth>200
        }.map(footprint) : []
        var steps = [[Point]](repeating:[],count:net.stands.count)
        var contact = 0
        stands = net.stands.map { s in
            let candidates = bridges.filter { simd_distance($0.position,s.nose) < 8 }
            if s.isContact { contact += 1; precondition(candidates.count == 1) }
            let bridge = s.isContact ? candidates.first:nil
            let half=plan.bayWidth(heavy:s.isHeavy,satellite:s.isSatellite)/2
            if s.isContact {
                for side in [1.0,-1.0] {
                    let p=s.nose+s.port*(half*side)+s.outward*(s.isHeavy ? 40.5:24)
                    precondition(sides.contains {
                        simd_distance($0.position,p)<0.02 && simd_dot($0.axis,s.outward)>0.999 &&
                        abs($0.width-(s.isHeavy ? 81.1:48.1))<0.02
                    },"missing bay marking for \(plan.family) at \(p)")
                }
            }
            return Stand(nose:s.nose,entry:s.entry,bridge:bridge?.position,scale:s.isContact ? half/20.3:nil,
                         gate:s.isContact ? contact:nil,heavy:s.isHeavy,mainTerminal:s.isContact && !s.isSatellite)
        }
        let jets = site.model.parts.filter { $0.mesh == "airliner" }
        airliners = jets.count
        unmatched = jets.filter { jet in
            let nose = jet.position+jet.axis*(18.85*jet.width)
            return !net.stands.contains { simd_distance($0.nose,nose)<2 }
        }.count
        strips = plan.runways.map { r in
            Strip(start:r.point(r.start),end:r.point(r.end),width:r.width,
                  names:[false,true].map { plan.designator(r,reverse:$0) },primary:!r.isCrosswind)
        }
        // Both directions must be reachable on legal edges. One-way
        // circuits can give the same gate two different paths to one end.
        var exits = [Point:Set<Point>]()
        for lane in net.lanes {
            exits[lane.a,default:[]].insert(lane.b)
            if !lane.oneWay { exits[lane.b,default:[]].insert(lane.a) }
        }
        func legal(_ path:[Point]) -> Bool {
            zip(path,path.dropFirst()).allSatisfy { exits[$0]?.contains($1) == true }
        }
        var ok = 0, failed = 0, unsigned = 0
        for r in strips.indices {
            for reversed in [false,true] {
                let strip = plan.runways[r]
                let threshold = strip.point(reversed ? strip.end-80:strip.start+80)
                for s in net.stands.indices {
                    guard let out = net.route(stand:s,runway:r,reverse:reversed,arriving:false),
                          let back = net.route(stand:s,runway:r,reverse:!reversed,arriving:true),
                          out.first == net.stands[s].entry, let last = out.last,
                          simd_distance(last,threshold)<0.01, back.first == last, back.last == out.first,
                          legal(out), legal(back) else {
                        failed += 1
                        continue
                    }
                    if net.routeNames(stand:s,runway:r,reverse:reversed,arriving:false).isEmpty ||
                       net.routeNames(stand:s,runway:r,reverse:!reversed,arriving:true).isEmpty { unsigned += 1 }
                    if sample { steps[s].append(out[1]) }
                    ok += 1
                }
            }
        }
        nextSteps = sample ? steps : []
        routes = ok
        missing = failed
        unnamed = unsigned
        let bars = RunwayHold.positions(plan:plan,network:net)
        let signs = AirportSign.layout(plan:plan,network:net,model:site.model,holds:bars)
        arrows = sample ? signs.compactMap { s -> Board? in
            guard s.panels.contains(where: { if case .direction = $0 { return true }; return false }) else { return nil }
            return Board(center:s.center,forward:s.forward,panels:s.panels.map(\.text))
        } : []
        stopBars = sample ? bars.map { Board(center:$0.center,forward:$0.forward,panels:[$0.taxiway,$0.runway]) } : []
        let panels = signs.flatMap(\.panels)
        let codes = Set(net.lanes.map(\.name))
        namesWithoutSigns = codes.filter { !panels.contains(.location($0)) }.sorted()
        endsWithoutSigns = strips.flatMap(\.names).filter { !panels.contains(.location($0)) }
        holdsWithoutSigns = bars.filter { h in !signs.contains { sign in
            sign.panels.contains(.hold(h.runway)) && simd_distance(sign.center,h.center)<55
        }}.count
        holds = bars.count
        lanes = codes.count
        var unsupported = 0
        if let shore = plan.shoreline {
            let bridges = shore.crossings
            for jet in ops.flights {
                for f in jet.frames where f.phase != .final && f.phase != .climb {
                    let p = f.point
                    if bridges.contains(where:{ abs(p.x-$0.x)<$0.width/2 && p.y >= $0.start && p.y <= $0.end }) { continue }
                    if shore.signedDistance(p)>0.01 { unsupported += 1 }
                }
            }
        }
        offWaterSupport = unsupported
        guard sample else { turns=[]; return }
        // Play the same bank on the host clock. The fixtures have origin zero
        // and yaw zero, so flipping north returns local plan coordinates.
        let reference=EstuaryAirport(plan:plan,origin:.zero,site:net)!
        // The 777-9 now uses the main concourse in both directions.
        // Fly an actual A380 through each large reference layout so the
        // 90 m bays always exercise the independent runway margin checks.
        let airport:EstuaryAirport
        if plan.family.largeSite {
            let manifest=reference.flights.map(\.aircraft)+["a388"]
            guard let mixed=reference.scheduled(aircraft:manifest,reverse:ops.reverse) else {
                preconditionFailure("A380 sample unavailable at \(plan.family) \(plan.seed)")
            }
            airport=mixed
        } else {
            airport=reference
        }
        // Check the actual runway direction. Some entries cannot bring
        // an unfolding 777-9 square to its stop bar from either main gate.
        for (i,jet) in airport.flights.enumerated() where jet.aircraft=="b779" && jet.stand.isSatellite {
            for gate in airport.stands where gate.mainTerminal && gate.heavy {
                let forced=airport.scheduled(aircraft:airport.flights.map(\.aircraft),
                                             reverse:ops.reverse,gateRequests:[i:gate.id])
                precondition(forced==nil,"Unused terminal gate "+gate.id)
            }
        }
        turns = airport.flights.map { turn in
            let flight=turn.motion
            let player=AirportReplay(airport:airport,id:turn.id)!
            let dock=player.sample(at:player.time("parked")!)
            var changes = [String:Int]()
            var crew = [Int:[Actor]]()
            let points = flight.frames.enumerated().map { k,f -> [Double] in
                if changes[f.phase.rawValue] == nil { changes[f.phase.rawValue] = k }
                if k > 0, flight.frames[k-1].phase == .queue, f.phase == .taxiOut { changes["advance"] = k }
                let elapsed=Double(k)/2
                let pose=player.sample(at:elapsed)
                let fold=player.wingFold(on:turn,at:player.clock(at:elapsed))
                if !pose.crew.isEmpty {
                    crew[k]=pose.crew.map { Actor(model:$0.model,point:Point($0.point.x,-$0.point.y),heading:$0.heading-90) }
                }
                return [f.point.x,f.point.y,f.yaw,f.height,pose.bridge,Double(fold)]
            }
            let routes = [(flight.inbound,true),(flight.outbound,false)]
            let paths = routes.map { net.route(stand:flight.stand,runway:$0.0,reverse:ops.reverse,arriving:$0.1)! }
            let names = routes.map { net.routeNames(stand:flight.stand,runway:$0.0,reverse:ops.reverse,arriving:$0.1) }
            return Turn(aircraft:flight.plane.id,paths:paths,names:names,stand:flight.stand,inbound:flight.inbound,outbound:flight.outbound,start:flight.start,
                        changes:changes,frames:points,bridgeRoot:Point(dock.bridgeRoot.x,-dock.bridgeRoot.z),
                        bridgeDoor:Point(dock.bridgeDoor.x,-dock.bridgeDoor.z),crew:crew)
        }
    }
}

@main struct WindowSeatSurvey {
    static func main() throws {
        var sites = [AirportAuditRow]()
        var audit = Acceptance()
        for f in AirportPlan.Family.allCases {
            func add(_ seed:UInt32,_ layout:AirportPlan.CrossingLayout? = nil,_ offshore:Bool = false,_ sample:Bool = false) {
                let land = offshore ? AirportReclamation(bridgeLength:4300):nil
                let plan = AirportPlan(center:.zero,elevation:0,yaw:0,seed:seed,family:f,crossing:layout,reclamation:land)
                let row=AirportAuditRow(plan,sample:sample)
                sites.append(row)
                if !sample { audit.check(plan,row) }
            }
            // The same 168 fixtures as AirportNetworkTests, plus the two
            // reference seeds for both default traffic directions.
            if f.largeSite {
                for (i,layout) in AirportPlan.CrossingLayout.allCases.enumerated() {
                    for sea in [false,true] { add(UInt32(1847+2*i+(sea ? 1:0)),layout,sea) }
                }
            } else { for seed:UInt32 in 0..<20 { add(seed) } }
            for seed:UInt32 in [1847,1848] { add(seed,nil,false,true) }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        try encoder.encode(sites).write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
        audit.stress()
        try audit.export(URL(fileURLWithPath:CommandLine.arguments[1]).deletingLastPathComponent())
        print("Exported",sites.count,"survey rows")
    }
}
