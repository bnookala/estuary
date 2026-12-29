import Foundation
import simd

/// Export the native simulation and the exact orthographic-scale plan beneath
/// it. The review tool replays these motions and selects paths from the same
/// shortest-path trees, without having to reproduce airfield logic in JS.
struct AirportPass {
    var shots = [(String,WorldCamera,Float)]()
    var exhibits = [String:EstuaryRenderer.Exhibit]()
    private var fields = [[String:Any]]()

    init(renderer:EstuaryRenderer,seed:UInt32) throws {
        for site in ReferenceSite.allCases {
            guard let plan = site.airport(seed:seed) else { continue }
            let design = ReferenceDesign(seed:seed,site:site)
            let chart = try ReferencePlot(design,base:false,renderer:renderer,staticChart:true)
            guard let net = chart.network,let traffic = chart.traffic else { throw WorldError.invalidScene }
            let id = String(describing:plan.family)
            let height = max(plan.halfSize.y*2+120,(plan.halfSize.x*2+120)*9/16)
            let camera = WorldCamera(eye:SIMD3(0,Float(height/2/tan(.pi/9)),0),azimuth:0,tilt:.pi/2,fov:40)
            for key in [id,id+"-dusk"] {
                shots.append((key,camera,0))
                exhibits[key] = chart.exhibit
            }
            let strips = plan.runways
            func point(_ p:Point)->[Int] { [Int((p.x*10).rounded()),Int((p.y*10).rounded())] }
            var stands = [[String:Any]]()
            for (i,s) in net.stands.enumerated() {
                // Index both lists by the selected runway heading. An
                // arrival leaves at the far end and may use a different lane.
                func routes(arriving:Bool) throws -> [[String:Any]] {
                    var result = [[String:Any]]()
                    for j in strips.indices {
                        for reversed in [false,true] {
                            guard let path = net.route(stand:i,runway:j,reverse:reversed,arriving:arriving) else {
                                throw WorldError.invalidScene
                            }
                            let names = net.routeNames(stand:i,runway:j,reverse:reversed,arriving:arriving)
                            result.append(["path":path.map(point),"names":names])
                        }
                    }
                    return result
                }
                stands.append(["p":point(s.nose),"gate":s.isContact,"heavy":s.isHeavy,"satellite":s.isSatellite,
                               "routes":try routes(arriving:false),"arrivals":try routes(arriving:true)])
            }
            let ends = strips.flatMap { r in [plan.designator(r,reverse:false),plan.designator(r,reverse:true)] }
            var flights = [[String:Any]]()
            for flight in traffic.flights {
                var phase = "",changes = [[Any]]()
                var positions = [[Int]]()
                for (i,f) in flight.frames.enumerated() {
                    if phase != f.phase.rawValue {
                        phase = f.phase.rawValue
                        changes.append([i,phase])
                    }
                    positions.append(point(f.point)+[Int((f.yaw*1000).rounded()),Int(f.height.rounded())])
                }
                flights.append(["aircraft":flight.plane.id,"length":flight.plane.length,
                                "start":flight.start,"stand":flight.stand,"points":positions,"changes":changes,
                                "inbound":flight.inbound,"outbound":flight.outbound])
            }
            let name = site.rawValue.components(separatedBy:" · ").last!
            fields.append(["name":name,"id":id,"height":height,"width":plan.halfSize.x*2,
                           "ends":ends,"stands":stands,"traffic":flights,"period":traffic.period,
                           "time":traffic.epoch,"reverse":traffic.reverse,"seed":Int(seed),
                           "lanes":net.lanes.map { l in [point(l.a),point(l.b),l.name,l.oneWay,l.width] as [Any] }])
            print(id,stands.count,"stands",flights.count,"turns",traffic.period/2,"seconds")
            if site == .airportHub || site == .airportDelta || site == .airportStar {
                let plot = try ReferencePlot(design,base:false,renderer:renderer)
                func shot(_ tag:String,_ eye:Point,_ y:Double,_ heading:Double,_ tilt:Double,
                          _ fov:Double,_ t:Float = 0) {
                    let key = id+"-"+tag
                    let cam = WorldCamera(eye:SIMD3(Float(eye.x),Float(y),Float(eye.y)),azimuth:Float(heading),
                                          tilt:Float(tilt),fov:Float(fov))
                    shots.append((key,cam,t))
                    exhibits[key] = plot.exhibit
                }
                let r = strips.last(where:{ !$0.isCrosswind })!
                let direction = traffic.reverse ? -1.0:1
                let start = traffic.reverse ? r.end:r.start
                let end = traffic.reverse ? r.start:r.end
                shot("final-dusk",Point(end+direction*702,r.z),48,-direction * .pi/2,0.065,28)
                shot("lineup-dusk",Point(start-direction*235,r.z+85),114,direction*1.33,0.29,40)
                if let feature = plot.featured,
                   let waiting = feature.frames.firstIndex(where:{ $0.phase == .queue }) {
                    let seconds = Float(waiting+feature.start-traffic.epoch)/2
                    let q = feature.frames[waiting].point
                    let camera = q + Point(-direction*66,119)
                    shot("queue",camera,79,direction*0.24,0.44,37,seconds)
                    shot("queue-dusk",camera,79,direction*0.24,0.44,37,seconds)
                }
                let x = start + direction*250
                shot("departure",Point(x-direction*82,r.z+72),26,direction*0.85,0.19,37,13)
                let model = plan.model()
                let boards = AirportSign.layout(plan:plan,network:net,model:model)
                for hold in [false,true] {
                    let selected = boards.filter { sign in
                        sign.panels.contains { p in
                            if case .hold = p { return hold }
                            if case .direction = p { return !hold }
                            return false
                        }
                    }
                    if let sign = selected.max(by:{ $0.width<$1.width }) {
                        let v = sign.forward
                        let p = sign.center-v*max(13,sign.width*2.05)+Point(-v.y,v.x)*3
                        let a = sign.center-p
                        shot(hold ? "hold":"sign-dusk",p,3.6,atan2(a.x,-a.y),atan2(2.4,simd_length(a)),30)
                    }
                }
            }
        }
    }
    func write(to url:URL) throws {
        let data = try JSONSerialization.data(withJSONObject:fields,options:[.sortedKeys])
        try data.write(to:url.appendingPathComponent("airports.json"))
    }
}
