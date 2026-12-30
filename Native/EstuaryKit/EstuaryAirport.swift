import Foundation
import simd

/// A retained, immutable operating plan. Coordinates are world east/north
/// metres in Double. Times are seconds from the start of this bank. Magnetic
/// variation affects signs only. Never retime the samples by distance.
public final class EstuaryAirport: Sendable {
    public static let version = 1
    public struct Stand: Sendable {
        public let id:String
        public let nose, entry:SIMD2<Double>
        public let heavy, contact:Bool
        /// A contact bay on the passenger concourses, outside the dedicated heavy satellite.
        public let mainTerminal:Bool
        public let width:Double
        /// Gate envelope only. A scheduled turn also requires two usable routes.
        public func accepts(_ plane:AirportAircraft) -> Bool {
            contact && plane.fits(heavy:heavy,width:width)
        }
    }
    public struct Taxiway: Sendable {
        public let id:Int
        public let name:String
        public let width:Double
        public let a,b:SIMD2<Double>
        /// Only a → b is permitted when true. Otherwise both directions are open.
        public let oneWay:Bool
    }
    public struct Runway: Sendable {
        public let names:[String]
        public let a,b:SIMD2<Double>
        public let width:Double
        public let active:Bool
    }
    public struct Hold: Sendable {
        public let point, forward:SIMD2<Double>
        public let runway, taxiway:String
    }
    public struct Sign: Sendable {
        public let id:Int
        public let point, forward:SIMD2<Double>
        public let panels:[String]
    }
    public struct Obstacle: Sendable {
        public let id:Int
        public let center, axis, size:SIMD2<Double>
        public let bottom,top:Double
    }
    public struct Actor: Sendable {
        public let model:String
        public let point:SIMD2<Double>
        public let height, heading:Double
        public let signal:String
        /// Normalized lift of the belt conveyor, including setup and stow.
        public let boom:Double
    }
    public struct Pose: Sendable {
        public let point:SIMD2<Double>
        public let height, heading, speed, steering, mainSteering, wheelDistance:Double
        public let phase, taxiway, clearance:String
        public let bridge:Double
        public let bridgeRoot, bridgeDoor:SIMD3<Double>
        public let crew:[Actor]
    }
    public struct Instruction: Sendable {
        public let point:SIMD2<Double>
        public let from,to,direction:String
    }
    public struct Flight: Sendable {
        public let id:Int
        public let aircraft,gate,arrival,departure:String
        public let start,end:Double
        public let inbound,outbound:[Instruction]
        let motion:AirportTraffic.Flight
        let events:[String:Int]
        let stations:[Double]
        let guidance:[String]
        let crossings:[Int:String]
        let transform:Transform
        let stand:AirportNetwork.Stand
        public func time(_ phase:String) -> Double? { events[phase].map { start+Double($0)/2 } }
    }

    struct Transform {
        let center:Point
        let yaw,level:Double
        func direction(_ p:Point) -> Point {
            let c=cos(yaw), s=sin(yaw)
            return Point(c*p.x-s*p.y,-s*p.x-c*p.y)
        }
        func world(_ p:Point) -> Point { center+direction(p) }
        func heading(_ yaw:Double)->Double {
            let h=90+(self.yaw+yaw)*180/Double.pi
            return h-floor(h/360)*360
        }
    }
    public let id,family:String
    public let center:SIMD2<Double>
    public let elevation,period:Double
    public let stands:[Stand]
    public let runways:[Runway]
    public let lanes:[Taxiway]
    public let holds:[Hold]
    public let signs:[Sign]
    public let obstacles:[Obstacle]
    public let flights:[Flight]
    private let plan:AirportPlan
    private let origin:Point
    private let network:AirportNetwork
    private let reverse:Bool

    init?(plan p:AirportPlan,origin:Point,site:AirportNetwork?=nil,types:[AirportAircraft]?=nil,
          reverse:Bool?=nil,closedStands:Set<Int>=[],closedStrips:Set<Int>=[],closedLanes:Set<String>=[],
          delays:[Int:Double]=[:],holds requestedHolds:[Int:Double]=[:],missed:Set<Int>=[],
          assignments:[Int:Int]=[:]) {
        let field=site ?? Airfield(p).assemble().network
        let net=closedStrips.isEmpty && closedLanes.isEmpty ? field:
            AirportNetwork(open:field,plan:p,excluding:closedLanes,strips:closedStrips)
        func dispatch(_ requests:[Int:Int]) -> AirportTraffic {
            AirportTraffic(plan:p,network:net,model:SiteModel(width:0,depth:0,seed:p.seed),reverse:reverse,
                           manifest:types,closedStands:closedStands,closedStrips:closedStrips,
                           delays:delays,holds:requestedHolds,missed:missed,assignments:requests)
        }
        var bank=dispatch(assignments)
        // If another widebody took the only reachable concourse bay, try
        // reserving it for the 777-9. Only replace a complete, legal bank
        // with another complete bank. Never displace an explicit request.
        if let types, bank.flights.count==types.count,
           let slot=types.firstIndex(where:{ $0.id=="b779" }), assignments[slot]==nil,
           net.stands[bank.flights[slot].stand].isSatellite {
            for (i,earlier) in bank.flights.prefix(slot).enumerated()
                where assignments[i]==nil && earlier.plane.heavy && !net.stands[earlier.stand].isSatellite {
                var reserved=assignments
                reserved[slot]=earlier.stand
                let alternative=dispatch(reserved)
                if alternative.flights.count==types.count { bank=alternative; break }
            }
        }
        guard !bank.flights.isEmpty,bank.flights.count==(types?.count ?? (p.family == .regional ? 3:p.family.largeSite ? 6:4))
        else { return nil }
        plan=p
        self.origin=origin
        network=field
        self.reverse=bank.reverse
        let c=origin+p.center
        center=Point(c.x,-c.y)
        elevation=p.elevation
        family=String(describing:p.family)
        id="\(p.seed)-\(family)-\(c.x)-\(c.y)"
        period=Double(bank.period)/2
        let tr=Transform(center:center,yaw:p.yaw,level:p.elevation)
        let strips=p.runways
        var count=0
        let gates=net.stands.enumerated().map { i,s -> Stand in
            if s.isContact { count+=1 }
            let label=s.isContact ? (s.isSatellite ? "H":"G")+String(count):"R"+String(i+1)
            return Stand(id:label,nose:tr.world(s.nose),entry:tr.world(s.entry),heavy:s.isHeavy,contact:s.isContact,
                         mainTerminal:s.isContact && !s.isSatellite,
                         width:s.isContact ? p.bayWidth(heavy:s.isHeavy,satellite:s.isSatellite):0)
        }
        stands=gates
        let flow=bank.reverse
        let laneIDs=Dictionary(uniqueKeysWithValues:field.lanes.enumerated().map { ([$0.element.a,$0.element.b],$0.offset) })
        lanes=net.lanes.enumerated().map { i,s in
            Taxiway(id:laneIDs[[s.a,s.b]] ?? i,name:s.name,width:s.width,a:tr.world(s.a),b:tr.world(s.b),oneWay:s.oneWay)
        }
        runways=strips.enumerated().map { i,s in
            Runway(names:[false,true].map { p.designator(s,reverse:$0) },a:tr.world(s.point(s.start)),
                   b:tr.world(s.point(s.end)),width:s.width,active:!s.isCrosswind && !closedStrips.contains(i))
        }
        signs=field.signs.enumerated().map { i,s in
            Sign(id:i,point:tr.world(s.center),forward:tr.direction(s.forward),panels:s.panels.map(\.text))
        }
        obstacles=field.obstacles.enumerated().map { i,s in
            Obstacle(id:i,center:tr.world(s.position),axis:tr.direction(s.axis),size:Point(s.width,s.depth),
                     bottom:p.elevation+s.y,top:p.elevation+s.y+s.height)
        }
        holds=field.holds.map { h in
            Hold(point:tr.world(h.center),forward:tr.direction(h.forward),runway:h.runway,taxiway:h.taxiway)
        }
        flights=bank.flights.enumerated().map { i,f in
            Flight(id:i,flight:f,transform:tr,network:net,gate:gates[f.stand].id,plan:p,flow:flow)
        }
    }

    /// Horizontal deck elevation under a wheel in east/north metres,
    /// including elevated taxi bridges. Paint does not count as pavement.
    public func pavementHeight(at world:SIMD2<Double>)->Double? {
        let offset=world-center
        guard max(abs(offset.x),abs(offset.y))<10_000,offset.x.isFinite,offset.y.isFinite else { return nil }
        let local=plan.local(Point(world.x,-world.y)-origin)
        return network.pavement?.height(local).map { elevation+$0 }
    }

    /// Build a new bank atomically. Keep the current bank when a closure,
    /// unsuitable stand, runway length or missing type prevents dispatch.
    public func scheduled(aircraft:[String],reverse:Bool?=nil,closedGates:Set<String>=[],
                          closedRunways:Set<String>=[],closedTaxiways:Set<String>=[],
                          serviceDelays:[Int:Double]=[:],holdDelays:[Int:Double]=[:],
                          missedApproaches:Set<Int>=[],gateRequests:[Int:String]=[:]) -> EstuaryAirport? {
        let types=aircraft.compactMap { AirportAircraft.types[$0] }
        guard types.count==aircraft.count, !types.isEmpty, types.count<=stands.count,
              serviceDelays.allSatisfy({ types.indices.contains($0.key) && (0...3600).contains($0.value) }),
              holdDelays.allSatisfy({ types.indices.contains($0.key) && (0...3600).contains($0.value) }),
              missedApproaches.isSubset(of:Set(types.indices)),
              Set(gateRequests.values).count==gateRequests.count,
              closedGates.isSubset(of:Set(stands.map(\.id))),
              closedRunways.isSubset(of:Set(runways.flatMap(\.names))),
              closedTaxiways.isSubset(of:Set(network.lanes.map(\.name))) else { return nil }
        var assignments=[Int:Int]()
        for (key,id) in gateRequests {
            guard types.indices.contains(key),let index=stands.firstIndex(where:{$0.id==id && $0.contact}),
                  !closedGates.contains(id),stands[index].accepts(types[key]) else { return nil }
            assignments[key]=index
        }
        let gates=Set(stands.indices.filter { closedGates.contains(stands[$0].id) })
        let strips=Set(runways.indices.filter { !closedRunways.isDisjoint(with:runways[$0].names) })
        return EstuaryAirport(plan:plan,origin:origin,site:network,types:types,reverse:reverse ?? self.reverse,
                              closedStands:gates,closedStrips:strips,closedLanes:closedTaxiways,delays:serviceDelays,holds:holdDelays,
                              missed:missedApproaches,assignments:assignments)
    }

    public static func example(seed:UInt32,family:String) -> EstuaryAirport? {
        guard let f=AirportPlan.Family.allCases.first(where:{ String(describing:$0)==family }) else { return nil }
        return EstuaryAirport(plan:AirportPlan(center:.zero,elevation:0,yaw:0,seed:seed,family:f),origin:.zero)
    }

    /// Find a nearby procedural field before the scenery buffers are resident.
    /// Use the same atlas, tile mix and hydrology decisions as CruiseColumn.
    /// Call from the loading worker. The result survives tile eviction.
    public static func nearest(seed:UInt32,east:Double,north:Double,for aircraft:AirportAircraft?=nil) -> EstuaryAirport? {
        guard max(abs(east),abs(north))<1e12,east.isFinite,north.isFinite else { return nil }
        let p=Point(east,-north), c=EstuaryCruise.index(p)
        var candidates=[(Double,Point,RegionIndex,MetroScale)]()
        for j in -4...4 { for i in -4...4 {
            let key=c &+ RegionIndex(i,j)
            let origin=Point(Double(key.x),Double(key.y))*CruiseColumn.width
            let metro=MetroScale(seed:seed,around:origin,procedural:true)
            let d=simd_abs(metro.airport-origin)
            if max(d.x,d.y)<CruiseColumn.width/2-3700 {
                candidates.append((simd_distance_squared(metro.airport,p),origin,key,metro))
            }
        }}
        for (_,origin,key,metro) in candidates.sorted(by:{ $0.0<$1.0 }) {
            let water=Hydrology(seed:seed,around:origin)
            var state=CruiseColumn.initialState(key.x,key.y,seed)
            let populated=metro.atlas?.towns(around:origin,basins:water).isEmpty != true
            if let field=CruiseColumn.airport(plan:metro,tileCenter:origin,worldSeed:seed,
                       seed:CruiseColumn.advance(&state),procedural:true,hasTowns:populated,basins:water),
               aircraft.map({ $0.fits(heavy:$0.heavy,width:field.bayWidth(heavy:$0.heavy,satellite:true)) }) ?? true,
               let airport=EstuaryAirport(plan:field,origin:origin) { return airport }
        }
        return nil
    }
}

extension EstuaryCruise {
    /// Retain a snapshot for each operating airport while aircraft are active.
    public var airports:[EstuaryAirport] {
        snapshot().compactMap { tile in
            if let airport=tile.operations { return airport }
            guard let field=tile.column.airport else { return nil }
            return EstuaryAirport(plan:field,origin:tile.column.origin)
        }
    }
}

extension EstuaryAirport.Flight {
    init(id:Int,flight f:AirportTraffic.Flight,transform tr:EstuaryAirport.Transform,
         network net:AirportNetwork,gate:String,plan:AirportPlan,flow:Bool) {
        self.id=id
        self.gate=gate
        self.transform=tr
        motion=f
        aircraft=f.plane.id
        stand=net.stands[f.stand]
        start=Double(f.start)/2
        end=start+Double(f.frames.count-1)/2
        let strips=plan.runways
        arrival=plan.designator(strips[f.inbound],reverse:flow)
        departure=plan.designator(strips[f.outbound],reverse:flow)
        var changes=[String:Int](), lengths=[0.0], crossing=[Int:String]()
        for (i,frame) in f.frames.enumerated() {
            if frame.missed && changes["goAround"]==nil { changes["goAround"]=i }
            if i>0 && f.frames[i-1].missed && !frame.missed { changes["rejoin"]=i }
            if changes[frame.phase.rawValue]==nil { changes[frame.phase.rawValue]=i }
            if i>0 {
                let previous=f.frames[i-1]
                let distance=simd_distance(frame.point,previous.point)
                let airborne=previous.phase == .final || previous.phase == .climb
                lengths.append(lengths.last!+(airborne ? 0:previous.phase == .pushback ? -distance:distance))
                if frame.phase == .taxiOut && previous.phase == .queue { changes["advance"]=i }
            }
            if frame.phase == .taxiIn || frame.phase == .taxiOut {
                for (k,strip) in strips.enumerated() where frame.phase != .taxiIn || k != f.inbound {
                    let u=frame.point-Point(strip.x,strip.z)
                    if abs(simd_dot(u,strip.axis))<strip.length/2+56 && abs(simd_dot(u,strip.normal))<122 {
                        crossing[i]=plan.designator(strip,reverse:flow)
                    }
                }
            }
        }
        if f.plane.id=="b779" {
            let strip=strips[f.inbound]
            changes["runwayVacated"]=f.frames.firstIndex {
                $0.phase == .taxiIn && abs(simd_dot($0.point-Point(strip.x,strip.z),strip.normal)) >= strip.width/2+42
            }
            changes["extendTips"]=changes["lineUp"]! - AirportAircraft.tipTicks
        }
        crossings=crossing
        events=changes
        stations=lengths
        var names=[String](repeating:"",count:f.frames.count)
        func guide(_ inbound:Bool)->[EstuaryAirport.Instruction] {
            let r=inbound ? f.inbound:f.outbound
            let path=net.route(stand:f.stand,runway:r,reverse:flow,arriving:inbound)!
            let steps=net.instructions(along:path)
            let line=net.routeNames(stand:f.stand,runway:r,reverse:flow,arriving:inbound).first ?? ""
            let low=changes[inbound ? "taxiIn":"taxiOut"]!, high=changes[inbound ? "parked":"takeoff"]!
            // A swept turn can pass closer to a junction on a later lap. Match
            // all turns together, minimizing total squared distance in route
            // order and reserving at least one frame for each named leg.
            let slots=high-low-steps.count
            var end=high
            if slots>0 && !steps.isEmpty {
                var costs=[Double](repeating:0,count:slots)
                var choices=[[Int]]()
                for (j,step) in steps.enumerated() {
                    // Subtract each turn's earliest frame. Offsets can then
                    // stay equal or increase, so costs[k] is the best score
                    // for all preceding turns with offsets at most k.
                    var best=Double.infinity, offset=0
                    var row=[Int](repeating:0,count:slots)
                    for k in 0..<slots {
                        let point=f.frames[low+1+j+k].point
                        let score=costs[k]+simd_distance_squared(point,step.point)
                        if score<best { best=score; offset=k }
                        costs[k]=best
                        row[k]=offset
                    }
                    choices.append(row)
                }
                var offset=slots-1
                for j in steps.indices.reversed() {
                    offset=choices[j][offset]
                    let start=low+1+j+offset
                    for k in start..<end { names[k]=steps[j].to }
                    end=start
                }
            }
            for k in low..<end { names[k]=line }
            return steps.map { .init(point:tr.world($0.point),from:$0.from,to:$0.to,direction:$0.direction.rawValue) }
        }
        inbound=guide(true)
        outbound=guide(false)
        guidance=names
    }
}

extension EstuaryAirport.Flight {
    public func sample(at seconds:Double) -> EstuaryAirport.Pose? {
        guard seconds>=start,seconds<=end else { return nil }
        let t=(seconds-start)*2, frames=motion.frames, plane=motion.plane
        let i=min(frames.count-1,Int(t)), j=min(frames.count-1,i+1)
        let a=frames[i],b=frames[j]
        let chord=simd_distance(a.point,b.point)*2
        var u=t-Double(i), speed=chord
        // A half-second command is an interval average. Interpolate the
        // station monotonically between reserved ticks, matching velocity
        // on either side, including a true zero at a stop. The aircraft,
        // hitch, odometer and struts all use the same fraction.
        if chord>0 && (a.phase == .taxiIn || a.phase == .taxiOut || a.phase == .lineUp || a.phase == .pushback) {
            let previous=2*abs(stations[i]-stations[max(0,i-1)])
            let next=2*abs(stations[min(j+1,frames.count-1)]-stations[j])
            let m=2*previous/(previous+chord), n=2*next/(next+chord)
            let linear=3-2*m-n, quadratic=m+n-2
            speed=chord*(m+u*(2*linear+3*u*quadratic))
            u=u*(m+u*(linear+u*quadratic))
        }
        let p=a.point+u*(b.point-a.point)
        let delta=b.yaw-a.yaw, yaw=a.yaw+u*atan2(sin(delta),cos(delta))
        let distance=stations[i]+u*(stations[j]-stations[i])
        let height=transform.level+a.height+u*(b.height-a.height)
        let phase=a.phase
        let angle=atan2(sin(delta),cos(delta))
        let sign=phase == .pushback ? -1.0:1.0
        let steering=sign*atan(2*angle*plane.wheelbase/max(1,chord))*180/Double.pi
        let jumbo=aircraft.hasPrefix("b74")
        let bodySteer=aircraft=="a388" && speed>0 && speed<=30*1852.0/3600 && phase != .pushback
        let threshold=(jumbo && speed<10.29) || bodySteer ? 20.0:aircraft=="b779" || aircraft=="b77w" ? 13.0:90
        let main=abs(steering)>threshold ? (abs(steering)-threshold)/(70-threshold):0
        let atGate=seconds-time("parked")!, untilPush=time("pushback")!-seconds
        let untilTaxi=time("taxiOut")!-seconds
        let facing=Point(cos(yaw),sin(yaw)), port=Point(facing.y,-facing.x)
        let nose=p+facing*plane.reference
        let root=transform.world(stand.nose-stand.outward*(plane.heavy ? 20:16)+stand.port*10)
        let door=transform.world(stand.nose+stand.outward*plane.door.x+stand.port*plane.door.z)
        let extensionAmount=max(0,min(1,(atGate-12)/16,(untilPush-12)/16))
        var crew=[EstuaryAirport.Actor]()
        var clearance:String
        func actor(_ model:String,_ q:Point,_ direction:Double,_ signal:String="",boom:Double=0) {
            crew.append(.init(model:model,point:transform.world(q),height:height,
                              heading:transform.heading(direction),signal:signal,boom:boom))
        }
        switch phase {
        case .final: clearance=a.missed ? "Go around and rejoin "+arrival:"Cleared to land "+arrival
        case .landing: clearance="Roll out "+arrival
        case .taxiIn: clearance="Taxi to "+gate
        case .parked: clearance=untilPush<28 ? "Clear bridge and attach tug":"Chocks in"
        case .pushback: clearance=untilTaxi<=18 ? "Detach and clear tug":"Push approved"
        case .taxiOut: clearance="Taxi to "+departure
        case .queue: clearance="Wait in sequence"
        case .holdShort: clearance="Hold short "+departure
        case .lineUp: clearance="Line up "+departure
        case .takeoff,.climb: clearance="Cleared for takeoff "+departure
        }
        if let strip=crossings[i] { clearance="Cleared to cross "+strip }
        if (phase == .taxiIn && simd_distance(nose,stand.nose)<140) || (phase == .parked && atGate<14) {
            let stop=phase == .parked
            let axis=stand.outward
            let retreat=min(8,max(0,atGate-7)*1.5)
            let direction=atan2(axis.y,axis.x)
            actor("marshaller",stand.nose-axis*11-stand.port*retreat,direction,stop ? "stop":"forward")
            if !stop { clearance="Follow marshaller "+gate }
            for side in [-1.0,1] {
                actor("walker",stand.nose+axis*plane.mainGear+stand.port*(side*(plane.span/2+3)),direction)
            }
        }
        if phase == .parked && atGate>=14 && untilPush>=28 {
            let gap=max(0,1-min(atGate-14,untilPush-28)/7)*9
            if aircraft=="a388" {
                // Bulk hatch station 50.83827 plus the GLB's 274 mm offset.
                // Keep the raised handrail clear of the curved fuselage.
                // Approach with the belt down, lift over 4 s, stow before retreat.
                let t=max(0,min(1,(atGate-21)/4,(untilPush-35)/4))
                actor("belt",nose-facing*51.11227-port*(1.94+gap),yaw-Double.pi/2,
                      boom:0.90352530*t*t*(3-2*t))
            } else {
                actor("belt",nose-facing*(plane.length*0.72)-port*(plane.door.z+gap),yaw-Double.pi/2)
            }
        }
        if (phase == .parked && untilPush<=12) || (phase == .pushback && untilTaxi>2) {
            // Solve the tug from the actual nose gear. The hitch sits on the
            // wheel tangent. After the tow, disconnect, then drive off to the side.
            let hitchYaw=yaw+steering*Double.pi/180
            let pull=max(0,untilPush-4)+max(0,15-untilTaxi)*1.8
            let turn=min(1,max(0,15-untilTaxi)/5)*Double.pi/2
            let axle=nose-facing*plane.noseGear
            let length=5.49+(plane.heavy ? 8.382:4.672)
            let tractor=axle+Point(cos(hitchYaw),sin(hitchYaw))*length
            let q=tractor+facing*(min(pull,6))-port*max(0,pull-6)
            actor(plane.heavy ? "heavy":"pushback",q,hitchYaw+turn,untilTaxi>15 ? "tow":"clear")
            for side in [-1.0,1] {
                actor("walker",nose-facing*plane.mainGear+port*(side*(plane.span/2+3+pull/3)),yaw)
            }
        }
        return .init(point:transform.world(p),height:height,heading:transform.heading(yaw),speed:speed,
                     steering:max(-1,min(1,steering/42)),mainSteering:steering<0 ? -main:main,
                     wheelDistance:distance,phase:phase.rawValue,taxiway:guidance[i],clearance:clearance,
                     bridge:extensionAmount,bridgeRoot:.init(root.x,transform.level+4,root.y),
                     bridgeDoor:.init(door.x,transform.level+frames[events["parked"]!].height+plane.door.y,door.y),crew:crew)
    }
}
