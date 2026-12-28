import Foundation
import simd

/// Fixed paths independent of generated buildings, terrain and the tour camera.
enum ReviewPasses {
    static func shots(_ d: Directory, scout: Bool) -> [(String, WorldCamera, Float)] {
        var result = [(String, WorldCamera, Float)]()
        let flights: [(Int, Float, Float, Float, Float, Float, Float)] = [
            // Site, heading, initial and final range and altitude, cross-track.
            (0, -0.39, 2240, 490, 1070, 347, -195),
            (8, 0.43, 2040, 380, 1140, 320, 110),
            (2, 2.59, 2370, 570, 1270, 355, -100),
            (4, -0.62, 2040, 440, 1080, 327, 110),
            (12, -0.41, 1870, 380, 998, 288, -125),
            (1, 0.37, 1820, 380, 965, 250, -30),
        ]
        for (id, yaw, far, near, top, low, side) in flights {
            let s = d.stops[id]
            for i in 0..<240 where !scout || i == 0 || i == 120 || i == 239 {
                let t = Float(i) / 239
                let distance = far + (near - far) * t
                let altitude = top + (low - top) * t
                let cross = side * (1.0 - 0.44 * t)
                let x = Float(s.x) - sin(yaw) * distance + cos(yaw) * cross
                let z = Float(s.z) + cos(yaw) * distance + sin(yaw) * cross
                let aim = yaw - atan2(cross, distance) * 0.76
                let cam = WorldCamera(
                    eye: SIMD3(x, Float(s.y) + altitude, z), azimuth: aim,
                    tilt: atan2(altitude, distance + 80), fov: 48)
                result.append((String(format: "%02d-%04d", id, i), cam, Float(i) / 24 + 19))
            }
        }
        return result
    }
}

/// Capture the same approaches from two builds without deriving the camera
/// from the generated streets. The companion TSV is an exact path check.
enum EvolutionPass {
    static func prepare(_ directory: Directory, scout: Bool, path: URL,
                        shots: inout [(String, WorldCamera, Float)], coordinates: inout [String:Point]) throws {
        shots.removeAll()
        let metros = MetroScale.destinations(seed:UInt32(directory.seed))
        let fixed = ReviewPasses.shots(directory,scout:false)
        var rows = ["frame\teast\tsouth\tx\ty\tz\tazimuth\ttilt\tfov\ttime"]
        // The first pass follows the original Tokyo-scale window approach.
        for (j,profile) in [4,-1,0,3,-8,8].enumerated() {
            for i in 0..<240 where !scout || [0,72,144,212,239].contains(i) {
                let name = String(format:"%02d-%04d",j,i)
                let t = Double(i)/24, f = Double(i)/239
                var cam: WorldCamera
                var clock = Float(t)+32
                if profile<0 {
                    let id = profile == -1 ? 0:8
                    let fixedShot = fixed[id==0 ? i:240+i]
                    cam = fixedShot.1
                    clock = fixedShot.2
                } else if profile==4 {
                    coordinates[name] = Point(-1750,1900)+Point(209,-108)*t
                    cam = WorldCamera(eye:SIMD3(0,1080,0),azimuth:Float(0.67-t*0.111),tilt:0.44,fov:55)
                } else {
                    guard let m = metros.first(where:{$0.profile==profile}) else {throw WorldError.invalidScene}
                    let angle = m.angle + (profile==0 ? 0.59:profile==3 ? -0.84:0.19)
                    let side = Point(cos(angle),sin(angle))
                    let ahead = Point(sin(angle),-cos(angle))
                    let dist = (profile==3 ? 2880.0:2380.0)-1540*f
                    let cross = -450+640*f
                    let altitude = (profile==3 ? 2060.0:1620.0)-820*f
                    coordinates[name] = m.center-ahead*dist+side*cross
                    cam = WorldCamera(eye:SIMD3(0,Float(altitude),0),
                        azimuth:Float(angle-atan2(cross,dist)*0.74),
                        tilt:Float(atan2(altitude,dist+210)),fov:54)
                }
                shots.append((name,cam,clock))
                let world = coordinates[name] ?? .zero
                let values = [cam.eye.x,cam.eye.y,cam.eye.z,cam.azimuth,cam.tilt,cam.fov,clock]
                rows.append(([name,String(world.x),String(world.y)]+values.map { String($0) }).joined(separator:"\t"))
            }
        }
        try rows.joined(separator:"\n").write(to:path.appendingPathComponent("path.tsv"),atomically:true,encoding:.utf8)
    }
}

/// Locate real generated sites on each run, so a bookmark survives a seed change.
enum CivicPass {
    struct Site {
        let name:String
        let p:Point
        let ground,angle,radius:Double
        let streaming:Bool
        func camera(_ t:Double = 0.72) -> (WorldCamera,Point) {
            let yaw = angle+0.54-t*0.65
            let look = Point(sin(yaw),-cos(yaw))
            let aim = p+Point(cos(angle),sin(angle))*(t-0.5)*0.37*radius
            let dist = radius*(1.29-0.60*t)
            let height = radius*(1.42-0.56*t)
            let eye = aim-look*dist
            let pos = streaming ? Point.zero:eye
            return (WorldCamera(eye:.init(Float(pos.x),Float(height+ground),Float(pos.y)),
                              azimuth:Float(yaw),tilt:Float(atan2(height,dist)),fov:49),eye)
        }
    }

    static func parks(_ d:Directory, metro:Bool) -> [Site] {
        var sites = [Site]()
        for kind in PublicSpace.Use.allCases {
            let choices = d.publicSpaces.filter { $0.use==kind && ($0.town==nil)==metro }
            let nearby = choices.sorted { simd_length_squared($0.center)<simd_length_squared($1.center) }
            guard let best = nearby.prefix(metro ? 9:3).max(by:{
                $0.width*$0.depth<$1.width*$1.depth
            }) else { continue }
            let name = (metro ? "Metro":d.stops[best.town!].name)+" "+kind.rawValue
            sites.append(Site(name:name,p:best.center,ground:best.datum,angle:best.yaw,
                              radius:max(95,best.width*0.95),streaming:metro))
        }
        return sites
    }
    static func facilities(_ d:Directory, metro:Bool) -> [Site] {
        func label(_ use:Facility) -> String {
            switch use {
            case .pool: return "Swimming pool"
            case .baseball: return "Baseball field"
            case .elementary: return "Elementary school"
            case .middle: return "Middle school"
            case .high: return "High school"
            case .fire: return "Fire station"
            case .police: return "Police station"
            case .powerPlant: return "Power plant"
            case .garage: return "Parking garage"
            case .parking: return "Parking lot"
            case .busDepot: return "Bus depot"
            case .taxiDepot: return "Taxi depot"
            case .dataCenter: return "Data center"
            default: return use.rawValue.capitalized
            }
        }
        var sites: [Site] = Facility.allCases.compactMap { use in
            let choices = d.facilities.filter { $0.use==use && ($0.pad.town==nil)==metro }
            guard let best = choices.max(by:{
                $0.pad.width*$0.pad.depth<$1.pad.width*$1.pad.depth
            }) else { return nil }
            let pad = best.pad, town = pad.town.map { d.stops[$0].name } ?? "Metro"
            // Look from the public entrance at local -Z toward the rear.
            let minimum = use == .powerPlant ? 130.0:use == .hotel ? 105:68
            let radius = max(minimum,pad.width*0.83,pad.depth*1.16)
            return Site(name:label(use)+"    ·    "+town,p:pad.center,ground:pad.datum,
                        angle:best.yaw + .pi,radius:radius,streaming:metro)
        }
        if let stop = d.regionalRail?.stops.first(where:{ $0.freight }) {
            sites.append(Site(name:"Train depot    ·    "+stop.name,p:stop.at(0,11),ground:stop.level,
                              angle:atan2(stop.axis.y,stop.axis.x)+0.16,radius:115,streaming:metro))
        }
        if let rail = d.metroRail, let depot = rail.depots.first {
            let n = rail.lines[depot.line].nodes[depot.stop]
            sites.append(Site(name:"Subway depot",p:depot.center,ground:n.y,
                              angle:atan2(depot.axis.y,depot.axis.x)-0.44,radius:71,streaming:metro))
        }
        if let dam = d.barrages.first {
            sites.append(Site(name:"River barrage",p:dam.center,ground:dam.level,
                              angle:dam.yaw,radius:dam.width,streaming:metro))
        }
        if let unit = d.turbines.first {
            sites.append(Site(name:"Wind turbine",p:unit.center,ground:unit.level+60,
                              angle:unit.yaw,radius:unit.diameter*1.65,streaming:metro))
        }
        return sites
    }
    static func stations(_ rail:MetroRail) -> [Site] {
        guard let line = rail.lines.first else { return [] }
        return line.stops.map { i in
            let n = line.nodes[i], u = line.axis(i)
            return Site(name:i==line.interchange ? "Central":"Station-\(i)",p:n.p,ground:n.y,
                        angle:atan2(u.y,u.x)+0.73,radius:i==line.interchange ? 280:165,streaming:true)
        }
    }
    static func arrival(_ line:MetroRail.Line, _ index:Int) -> Float {
        let leg = Double(line.spacing)*MetroRail.step/16+12
        return Float(index==0 ? 5:Double(index/line.spacing)*leg-21)
    }
    static func prepare(_ fixed:Directory,metro:Directory,movie:Bool,
                        shots:inout [(String,WorldCamera,Float)],coordinates:inout [String:Point]) {
        let a = parks(fixed,metro:false)
        let b = parks(metro,metro:true)
        let stops = metro.metroRail.map(stations) ?? []
        var sites = a+b+stops
        if movie {
            sites = [a.first(where:{ $0.name.hasSuffix("athletics") }),
                     a.first(where:{ $0.name.hasSuffix("football") }),
                     b.first(where:{ $0.name.hasSuffix("tennis") }),
                     b.first(where:{ $0.name.hasSuffix("allotments") }),
                     a.first(where:{ $0.name.hasSuffix("basketball") }),
                     a.first(where:{ $0.name.hasSuffix("garden") }),
                     stops.dropFirst().first,
                     stops.first(where:{ $0.name=="Central" })].compactMap { $0 }
        } else {
            sites += facilities(fixed,metro:false)+facilities(metro,metro:true)
        }
        for d in [fixed,metro] {
            print("Recreation", d.publicSpaces.count,PublicSpace.Use.allCases.map { use in
                (use.rawValue,d.publicSpaces.filter { $0.use==use }.count)
            })
        }
        for line in metro.metroRail?.lines ?? [] {
            print("Rail",line.length,"m",line.stops.count,"stations")
        }
        shots.removeAll()
        for (j,site) in sites.enumerated() {
            print(j,site.name,site.p)
            var clock = Float(42+j*3)
            if let line = metro.metroRail?.lines.first, let n = stops.firstIndex(where:{ $0.name==site.name }) {
                clock = arrival(line,line.stops[n])
            }
            for k in 0..<168 where movie || k==120 {
                let name = String(format:"%02d-%04d",j,k)
                let (camera,eye) = site.camera(Double(k)/167)
                if site.streaming { coordinates[name] = eye }
                shots.append((name,camera,Float(k)/24+clock))
            }
        }
    }
}

enum RailPass {
    // A seed 1847 bookmark. The survey locates the port and the ship.
    static let harborRegion = Point(-5*CruiseColumn.width,0)
    static func harbor(_ tile:CruiseTile) -> CivicPass.Site? {
        guard let stop = tile.directory.regionalRail?.stops.first(where:{ $0.wharf != nil }),
              let edge = stop.wharf else { return nil }
        return .init(name:"Harbor freight",p:stop.at(0,edge*0.47),ground:stop.level,
                     angle:atan2(stop.axis.y,stop.axis.x)+Double.pi-0.49,radius:342,streaming:true)
    }

    static func sites(_ d:Directory,streaming:Bool) -> [CivicPass.Site] {
        guard let rail = d.regionalRail else { return [] }
        var sites = [CivicPass.Site]()
        if let quay = rail.dock.first {
            sites.append(.init(name:"Quayside",p:quay.p-Point(0,155),ground:0,angle:-1.1,
                               radius:236,streaming:false))
        }
        if !streaming, rail.inherited.count>14 {
            sites.append(.init(name:"Exchange approach",p:rail.inherited[13],ground:9,angle:2.02,
                               radius:209,streaming:false))
        }
        for s in rail.stops where s.half>0 {
            let aim = s.at(0,s.freight ? 21:-5)
            let angle = atan2(s.axis.y,s.axis.x)
            sites.append(.init(name:s.name,p:aim,ground:s.level,angle:angle+0.61,
                               radius:s.freight ? 237:183,streaming:streaming))
        }
        if let link = rail.links.max(by:{ $0.route.length<$1.route.length }) {
            let nodes = link.route.samples
            let options = nodes.indices.filter { $0>1 && $0<nodes.count-1 && nodes[$0].level>nodes[$0].ground+4 }
            if let i = options.max(by:{ nodes[$0].level-nodes[$0].ground<nodes[$1].level-nodes[$1].ground }) {
                let u = nodes[i].point-nodes[i-1].point
                sites.append(.init(name:"Viaduct",p:nodes[i].point,ground:nodes[i].level,
                                   angle:atan2(u.y,u.x)-0.6,radius:368,streaming:streaming))
            }
        }
        return sites
    }

    static func arrival(_ site:CivicPass.Site,directory d:Directory,data:UnsafeRawPointer) -> Float {
        let goods = ["Quayside","North Yard","Transfer yard","Harbor freight"].contains(site.name)
        let tracks = d.tracks.filter { $0.mesh==(goods ? "flatcar":"express") }
        if tracks.isEmpty { return 0 }
        let t = tracks[tracks.count/2]
        let values = data.advanced(by:t.offset).assumingMemoryBound(to:SIMD4<Float>.self)
        var closest = Double.infinity, index = 0
        for i in 0..<(site.streaming ? t.count:t.count/2) {
            let q = Point(Double(values[i].x),Double(values[i].z))
            let distance = simd_distance_squared(q,site.p)
            if distance<closest { closest = distance; index = i }
        }
        return Float(max(0,index-(site.name=="Viaduct" ? 3:11)))*t.period/Float(t.count)
    }

    static func prepare(_ scene:EstuaryScene,tile:CruiseTile,movie:Bool,
                        shots:inout [(String,WorldCamera,Float)],coordinates:inout [String:Point]) {
        shots.removeAll()
        let fixed = sites(scene.directory,streaming:false)
        let cruise = sites(tile.directory,streaming:true)
        let visits = movie ? fixed+cruise.filter { !["Viaduct","Reedbank","Belrive"].contains($0.name) }:fixed+cruise
        for (j,site) in visits.enumerated() {
            let time = arrival(site,directory:site.streaming ? tile.directory:scene.directory,
                               data:site.streaming ? tile.buffer.contents():scene.buffer.contents())
            print("Pass",j,site.name,site.p,time)
            for k in 0..<168 where movie || k==103 {
                let key = String(format:"%02d-%04d",j,k)
                let (camera,eye) = site.camera(Double(k)/167)
                if site.streaming { coordinates[key] = eye }
                shots.append((key,camera,time+Float(k)/24))
            }
        }
    }
}
