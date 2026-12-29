import Foundation
import simd

extension AirportPlan {
    /// ICAO Annex 14 §5.2.2. Use the same two digits on the pavement,
    /// runway identification signs and mandatory holding position signs.
    func designator(_ strip:Runway, reverse:Bool) -> String {
        let number = strip.number(yaw:yaw,reverse:reverse,magneticVariation:magneticVariation)
        return String(format:"%02d",number)+(reverse ? strip.reverseSuffix:strip.suffix)
    }

    /// A single upright stroke shared by all signs, oriented toward pilots.
    /// Each instance carries its own rise along local +Z for diagonal strokes.
    static func installSignMeshes(to bytes:inout Data,directory d:inout Directory) {
        guard d.meshes["signStroke"] == nil else { return }
        let a:[Float] = [0,0,-0.5,-1,0,0,0], b:[Float] = [0,0,0.5,-1,0,0,0]
        let c:[Float] = [0,1,0.5,-1,0,0,0], e:[Float] = [0,1,-0.5,-1,0,0,0]
        d.meshes["signStroke"] = .init(offset:bytes.store(a+b+c+a+c+e),count:6)
    }
}

/// A condensed stroke alphabet. Each point is a column and a row on a 6×9
/// grid, starting at bottom left. A negative value lifts the pen. Using
/// shared geometry avoids a separate draw call per letter in every bin.
private enum AirfieldType {
    static let paths:[Character:[Int]] = [
        "0":[10,50,61,68,59,19,8,1,10], "1":[7,39,30,-1,10,50],
        "2":[8,19,59,68,66,1,0,60], "3":[9,59,68,66,55,25,-1,55,64,61,50,0],
        "4":[50,59,39,3,63], "5":[69,9,5,55,64,61,50,0], "6":[69,29,7,1,10,50,61,64,55,5],
        "7":[9,69,20], "8":[15,6,8,19,59,68,66,55,15,4,1,10,50,61,64,55],
        "9":[0,40,62,68,59,19,8,5,14,64],
        "A":[0,29,49,60,-1,13,53], "B":[0,9,59,68,66,55,5,-1,55,64,61,50,0],
        "C":[68,59,19,8,1,10,50,61], "D":[0,9,49,67,62,40,0],
        "E":[69,9,0,60,-1,5,45], "F":[69,9,0,-1,5,45], "G":[68,59,19,8,1,10,50,61,64,34],
        "H":[0,9,-1,60,69,-1,5,65], "I":[9,69,-1,39,30,-1,0,60], "J":[9,69,-1,49,41,30,10,1],
        "K":[9,0,-1,69,3,-1,25,60], "L":[9,0,60], "M":[0,9,33,69,60], "N":[0,9,60,69],
        "O":[10,50,61,68,59,19,8,1,10], "P":[0,9,59,68,65,54,4],
        "Q":[10,40,62,68,59,19,8,1,10,-1,33,60], "R":[0,9,59,68,65,54,4,-1,34,60],
        "S":[68,59,19,8,6,15,54,63,61,50,10,1], "T":[9,69,-1,39,30],
        "U":[9,1,10,50,61,69], "V":[9,30,69], "W":[9,10,35,50,69], "X":[9,60,-1,0,69],
        "Y":[9,34,69,-1,34,30], "Z":[9,69,0,60], "-":[5,65],
        "<":[38,5,32,-1,5,65], ">":[38,65,32,-1,5,65]
    ]

    static func strokes(_ text:String,pitch:Double,height:Double,draw:(Point,Point)->Void) {
        for (index,c) in text.enumerated() {
            let origin = (Double(index)-Double(text.count-1)/2)*pitch
            var last:Point?
            for code in paths[c] ?? [] {
                if code<0 { last = nil; continue }
                let p = Point(origin+Double(code/10-3)*pitch/9.5,(Double(code%10)-4.5)*height/9)
                if let a = last { draw(a,p) }
                last = p
            }
        }
    }
}

extension Airfield {
    /// Runway parts are still in the strip frame. The final rotation and
    /// the intersection cut apply to every stroke in the same way as paint.
    func paintRunway(_ strip:AirportPlan.Runway, reverse:Bool) {
        let id = plan.designator(strip,reverse:reverse)
        let threshold = Point(reverse ? strip.end:strip.start,strip.z)
        let u = Point(reverse ? -1:1,0), right = Point(0,u.x)
        func paint(_ text:String,_ distance:Double) {
            let origin = threshold+u*distance
            AirfieldType.strokes(text,pitch:13.4,height:26) { a,b in
                let v = simd_normalize(b-a)
                func p(_ t:Point) -> Point { origin+right*t.x+u*t.y }
                line(p(a-v),p(b+v),2.6,white,0.58)
            }
        }
        if id.count>2 { paint(String(id.suffix(1)),78) }
        paint(String(id.prefix(2)),id.count>2 ? 119:84)
    }

    func airportSigns(_ network: inout AirportNetwork) {
        let holds = RunwayHold.positions(plan:plan,network:network)
        for hold in holds { hold.draw(in:self) }
        network.holds=holds
        network.signs=AirportSign.layout(plan:plan,network:network,model:model,holds:holds)
        for sign in network.signs {
            sign.draw(in:self)
        }
        // Mark the permitted direction between junctions. Leave the
        // centreline lights visible and the short turn fillets clear.
        for lane in network.lanes where lane.oneWay && lane.length>54 {
            let u=(lane.b-lane.a)/lane.length, right=Point(-u.y,u.x)
            let count=Int(ceil(lane.length/180))
            for i in 0..<count {
                let tip=lane.a+u*((Double(i)+0.5)*lane.length/Double(count)+5)
                for sign in [-1.0,1] {
                    line(tip-u*10+right*(sign*5),tip,1.1,yellow,0.44,1)
                }
            }
        }
    }
}

/// Locate both the stop marking and the mandatory board by intersecting
/// the actual taxi centreline with the protected strip. This marks the
/// boundary for the nose. The reference-point stop depends on the aircraft.
struct RunwayHold {
    let center, forward:Point
    let taxiway, runway:String

    static func positions(plan:AirportPlan,network:AirportNetwork) -> [Self] {
        let strips = plan.runways
        var holds = [Self]()
        for strip in strips {
            let origin = Point(strip.x,strip.z)
            let normal = strip.normal
            for lane in network.lanes {
                let v = lane.b-lane.a
                let across = simd_dot(v,normal)
                guard abs(across)>0.45*simd_length(v) else { continue }
                let a = simd_dot(lane.a-origin,normal)
                for distance in [-75.0,75] {
                    let t = (distance-a)/across
                    guard t>=0 && t<=1 else { continue }
                    let p = lane.a+v*t
                    let heading = simd_normalize(v)*(distance*across<0 ? 1.0:-1.0)
                    let forward = abs(simd_dot(heading,normal))>0.99 ? normal*(distance>0 ? -1.0:1.0):heading
                    let intersection = p-forward*(distance/simd_dot(forward,normal))
                    // Opposing fillets can share one exit. Never duplicate a
                    // marking or paint one across the other runway's asphalt.
                    guard abs(simd_dot(intersection-origin,strip.axis)) < strip.length/2,
                          !holds.contains(where:{ simd_distance_squared($0.center,p)<24*24 }),
                          !strips.contains(where:{ other in
                              let q = p-Point(other.x,other.z)
                              return abs(simd_dot(q,other.axis)) < other.length/2+13 &&
                                  abs(simd_dot(q,other.normal)) < other.width/2+13
                          }) else { continue }
                    let reverse = simd_dot(Point(-forward.y,forward.x),strip.axis)<0
                    let first = plan.designator(strip,reverse:reverse)
                    let second = plan.designator(strip,reverse:!reverse)
                    holds.append(Self(center:p,forward:forward,taxiway:lane.name,runway:first+"-"+second))
                }
            }
        }
        return holds
    }

    /// FAA AIM 2-3-5. Two solid lines on the holding side, a dashed
    /// pair on the runway side, with a dark surround over the centreline.
    func draw(in field:Airfield) {
        let right = Point(-forward.y,forward.x)
        let angle = atan2(right.y,right.x)
        field.pad(center,25,2.65,0x232727,0.42,angle,6,1)
        for d in [0.305,0.915] {
            field.pad(center-forward*d,24.7,0.305,field.yellow,0.45,angle,6,1)
            for i in -5...5 {
                let p = center+forward*d+right*(Double(i)*2.3)
                field.pad(p,1.4,0.305,field.yellow,0.45,angle,6,1)
            }
        }
    }
}

extension AirportNetwork {
    /// One instruction per change of taxiway name. Both the controller and
    /// the physical boards use the bearing of the incoming directed edge.
    struct TaxiInstruction {
        enum Direction: String { case left, right, straight }

        let point, forward: Point
        let from, to: String
        let direction: Direction
        let distance: Double

        static func direction(_ u:Point,_ v:Point) -> Direction {
            let side = simd_dot(Point(-u.y,u.x),v)
            return side > 0.42 ? .right : side < -0.42 ? .left : .straight
        }
    }

    /// Match route points before smoothing the turns. Entry points can
    /// differ from a merged graph vertex by up to a metre on curved piers.
    func instructions(along points:[Point]) -> [TaxiInstruction] {
        guard points.count>2 else { return [] }
        let wanted = Set(points)
        var incident = [Point:[Int]]()
        for (i,lane) in lanes.enumerated() {
            if wanted.contains(lane.a) { incident[lane.a,default:[]].append(i) }
            if wanted.contains(lane.b) { incident[lane.b,default:[]].append(i) }
        }
        var last: (name:String,u:Point)?
        var result = [TaxiInstruction](), distance = 0.0
        for i in 1..<points.count {
            let a = points[i-1], b = points[i]
            let end = i==1 ? b:a
            let other = i==1 ? a:b
            var closest = 1.0001, index: Int?
            for j in incident[end] ?? [] {
                let lane = lanes[j]
                let d = simd_distance_squared(other,lane.a==end ? lane.b:lane.a)
                if d < closest { index = j; closest = d }
            }
            guard let index else { return [] }
            let lane = lanes[index]
            let forward = i==1 ? lane.b==b : lane.a==a
            let u = simd_normalize(forward ? lane.b-lane.a:lane.a-lane.b)
            if let last, last.name != lane.name {
                result.append(TaxiInstruction(point:a,forward:last.u,from:last.name,to:lane.name,
                                              direction:TaxiInstruction.direction(last.u,u),distance:distance))
            }
            distance += simd_distance(a,b)
            last = (lane.name,u)
        }
        return result
    }
}

/// Each board faces an approaching pilot. Position, inscription and heading
/// come from the same routed lane, including on diagonal runway crossings.
struct AirportSign {
    enum Panel:Equatable {
        case location(String)
        case hold(String)
        case direction(String)
        var text:String {
            switch self { case .location(let s), .hold(let s), .direction(let s):return s }
        }
        var width:Double { 0.52*Double(text.count)+0.38 }
    }
    let center, forward:Point
    let panels:[Panel]
    let paint:Point?
    var width:Double { panels.reduce(0) { $0+$1.width } }
    static let yellow = 0xffcb20, red = 0xcb201c, dark = 0x131815

    func draw(in field:Airfield) {
        let right = Point(-forward.y,forward.x)
        let heading = atan2(forward.y,forward.x), angle = heading+Double.pi/2
        let w = width
        field.box(center,0.53,w+0.12,1.17,0.22,Self.dark,angle,0,1)
        for side in [-1.0,1] {
            field.box(center+right*(side*w*0.34),0,0.11,0.55,0.11,field.metal,angle,0,1)
        }
        var x = -w/2
        for panel in panels {
            let p = center+right*(x+panel.width/2)
            let face = p-forward*0.1
            let ink:Int
            switch panel {
            case .location:
                field.box(face,0.585,panel.width,1.06,0.05,Self.yellow,angle,68,1)
                field.box(face,0.65,panel.width-0.13,0.93,0.08,Self.dark,angle,0,1)
                ink = Self.yellow
            case .hold:
                field.box(face,0.585,panel.width,1.06,0.08,Self.red,angle,68,1)
                ink = 0xfff8e4
            case .direction:
                field.box(face,0.585,panel.width,1.06,0.08,Self.yellow,angle,68,1)
                ink = Self.dark
            }
            AirfieldType.strokes(panel.text,pitch:0.52,height:0.61) { a,b in
                let delta = b-a
                let thickness = 0.088
                let mid = (a+b)/2
                let q = p-forward*0.174+right*mid.x
                // Allow for overlap at joins without extending steep strokes
                // (A, V, W) beyond the upper and lower edges of the panel.
                let span = delta.x==0 ? thickness:abs(delta.x)+thickness*0.66
                let rise = delta.x==0 ? 0:delta.y*(delta.x>0 ? 1:-1)*max(0.84,abs(delta.x)/span)
                let h = delta.x==0 ? abs(delta.y)+thickness:thickness*hypot(1,rise/span)
                field.model.part("signStroke",q.x,q.y,1.115+mid.y-h/2,1,h,span,ink,68,1,heading,rise:rise)
            }
            if let paint, case .location(let name) = panel {
                let span = 1.15*Double(name.count)+0.86
                field.pad(paint,span,5.9,Self.yellow,0.465,angle,6,1)
                field.pad(paint,span-0.30,5.54,Self.dark,0.49,angle,6,1)
                AirfieldType.strokes(name,pitch:1.15,height:4.1) { a,b in
                    func point(_ t:Point) -> Point { paint+right*t.x+forward*t.y }
                    field.line(point(a),point(b),0.25,Self.yellow,0.515,1)
                }
            }
            x += panel.width
        }
    }

    static func layout(plan:AirportPlan,network:AirportNetwork,model:SiteModel,holds:[RunwayHold]? = nil) -> [Self] {
        let strips = plan.runways
        let lanes = network.lanes
        var sites = SignSites()
        var junctions = [Point:[Int]]()
        var runs = [String:[Int]]()
        for (i,lane) in lanes.enumerated() {
            junctions[lane.a,default:[]].append(i)
            junctions[lane.b,default:[]].append(i)
            runs[lane.name,default:[]].append(i)
            sites.reserve(lane.a,lane.b,22)
        }
        for stand in network.stands {
            sites.reserve(stand.nose,stand.entry,19)
        }
        for part in model.parts {
            if part.mesh=="airliner" {
                sites.reserve(part.position,part.position,20*part.width)
            } else if part.mesh=="block" && part.height>4 && part.y<4 && part.width>5 {
                let u = part.axis*(part.width/2)
                sites.reserve(part.position-u,part.position+u,part.depth/2)
            }
        }
        var signs = [AirportSign]()
        func clear(_ p:Point,_ width:Double) -> Bool {
            let margin = width/2+0.5
            guard !strips.contains(where:{ $0.inMovementArea(p,margin:margin+4) }),
                  sites.clear(p,margin:margin) else { return false }
            return plan.contains(plan.world(p),margin: -margin-1)
        }
        func place(_ p:Point,_ u:Point,_ panels:[Panel],paint:Point? = nil) -> Bool {
            let sign = AirportSign(center:p,forward:u,panels:panels,paint:paint)
            guard clear(p,sign.width) else { return false }
            signs.append(sign)
            sites.reserve(p,p,sign.width/2+6)
            return true
        }

        // A pilot on the runway can confirm the departure direction even
        // where a nearby parallel or crossing runway has a similar heading.
        for strip in strips {
            for reverse in [false,true] {
                let s = reverse ? -1.0:1.0, u = strip.axis*s
                let threshold = reverse ? strip.end:strip.start
                let id = plan.designator(strip,reverse:reverse)
                for d in [124.0,165,104,197,240,289] {
                    let offset = -s*(strip.width/2+23)
                    let station = threshold+s*d
                    if place(strip.point(station,offset:offset),u,[.location(id)]) ||
                        place(strip.point(station,offset:-offset),u,[.location(id)]) { break }
                }
            }
        }

        let bars = holds ?? RunwayHold.positions(plan:plan,network:network)
        for bar in bars {
            let right = Point(-bar.forward.y,bar.forward.x)
            let panels:[Panel] = [.location(bar.taxiway),.hold(bar.runway)]
            for side in [-33.0,33,-39,39,-28,28] {
                if place(bar.center+right*side,bar.forward,panels) { break }
            }
        }

        // Only advertise turns that can be entered from this approach.
        func directions(_ u:Point,at end:Point,on name:String) -> [Panel] {
            var left = [String](), right = [String]()
            for i in junctions[end] ?? [] {
                let lane = lanes[i]
                guard lane.name != name, lane.permitsEntry(at:end) else { continue }
                let v = simd_normalize((lane.a==end ? lane.b:lane.a)-end)
                guard simd_dot(u,v) >= -0.5001 else { continue }
                switch AirportNetwork.TaxiInstruction.direction(u,v) {
                case .left: if !left.contains(lane.name) { left.append(lane.name) }
                case .right: if !right.contains(lane.name) { right.append(lane.name) }
                case .straight: break
                }
            }
            return left.map { Panel.direction("<"+$0) } + [.location(name)] + right.map { Panel.direction($0+">") }
        }

        // Place the advance board before the junction, also when the last
        // chord at a turn is short. Reserve roadside room before placing
        // optional repeaters along straight stretches of the same taxiway.
        let preferred = [68.0,52,83,36,99,114,28,21,13,7,119]
        for lane in lanes {
            for end in [lane.a,lane.b] where lane.permitsExit(at:end) {
                let u = (end == lane.b ? lane.b-lane.a:lane.a-lane.b)/lane.length
                let panels = directions(u,at:end,on:lane.name)
                guard panels.count>1 else { continue }
                let right = Point(-u.y,u.x)
                func attempt(_ setback:Double) -> Bool {
                    // The shorter offsets apply only to a chord whose
                    // projected tangent diverges from the curved lane.
                    for side in [-39.0,39,-32,32,-26,26,-20,20,-15,15] {
                        let center = end-u*setback+right*side
                        if place(center,u,panels) { return true }
                    }
                    return false
                }
                var placed = false
                for setback in preferred {
                    if attempt(setback) { placed = true; break }
                }
                if !placed {
                    // Short fillets can have a narrow clear area between
                    // parallel taxiways. Retry at metre intervals.
                    for setback in stride(from:120.0,through:1,by:-1) {
                        if attempt(setback) { break }
                    }
                }
            }
        }

        for name in runs.keys.sorted() {
            let candidates = runs[name]!.sorted { lanes[$0].length>lanes[$1].length }
            var installed = [Point]()
            for index in candidates {
                let lane = lanes[index]
                if !installed.isEmpty && lane.length<180 { break }
                let u = (lane.b-lane.a)/lane.length
                let n = max(1,Int(ceil(lane.length/490)))
                for i in 0..<n {
                    let step = lane.length/Double(n)
                    let end = lane.a+u*(Double(i+1)*step)
                    search: for setback in [min(step/2,77),step*0.75,step*0.25,step*0.9,step*0.1] {
                        let p = end-u*setback
                        if installed.contains(where:{ simd_distance_squared(p,$0)<350*350 }) { continue }
                        for side in [-32.0,32,-26,26,-39,39] {
                            let right = Point(-u.y,u.x)
                            let center = p+right*side
                            let paint = p+right*5.5
                            if bars.contains(where:{ simd_distance_squared($0.center,paint)<17*17 }) { continue }
                            if strips.contains(where:{ $0.inMovementArea(paint,margin:5) &&
                                abs(simd_dot(paint-Point($0.x,$0.z),$0.normal))<$0.width/2+5 }) { continue }
                            let panels:[Panel] = [.location(name)]
                            if place(center,u,panels,paint:paint) {
                                installed.append(p)
                                break search
                            }
                        }
                    }
                }
            }
        }
        return signs
    }
}

private extension AirportNetwork.Lane {
    var length:Double { simd_distance(a,b) }
}

/// Spatial index for board footprints. Never put upright panels on the
/// taxi pavement, on the jet bridge lead-ins or among parked aircraft.
private struct SignSites {
    private struct Zone {
        let a,b:Point
        let radius:Double
    }
    private var cells = [SIMD2<Int>:[Zone]]()
    private func cell(_ p:Point) -> SIMD2<Int> { SIMD2(Int(floor(p.x/80)),Int(floor(p.y/80))) }
    mutating func reserve(_ a:Point,_ b:Point,_ radius:Double) {
        let lo = cell(simd_min(a,b)-radius-8), hi = cell(simd_max(a,b)+radius+8)
        let zone = Zone(a:a,b:b,radius:radius)
        for x in lo.x...hi.x {
            for y in lo.y...hi.y { cells[SIMD2(x,y),default:[]].append(zone) }
        }
    }
    func clear(_ p:Point,margin:Double) -> Bool {
        guard let zones = cells[cell(p)] else { return true }
        for zone in zones {
            let v = zone.b-zone.a
            let t = max(0,min(1,simd_dot(p-zone.a,v)/max(0.001,simd_length_squared(v))))
            let radius = zone.radius+margin
            if simd_distance_squared(p,zone.a+v*t)<radius*radius { return false }
        }
        return true
    }
}
