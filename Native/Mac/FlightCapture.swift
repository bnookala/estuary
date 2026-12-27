import Foundation
import simd

/// Absolute camera coordinates in metres. Lens, time and heading are
/// independent of the generator, so a survey replays on another revision.
struct FlightCapture: Codable {
    let id: String
    let east, south: Double
    let altitude, yaw, tilt, fov, seconds: Float
    var point: Point { Point(east,south) }
    var camera: WorldCamera {
        WorldCamera(eye:SIMD3(0,altitude,0),azimuth:yaw,tilt:tilt,fov:fov)
    }

    static func load(_ path:String) throws -> [Self] {
        let data = try Data(contentsOf:URL(fileURLWithPath:path))
        let shots = try JSONDecoder().decode([Self].self,from:data)
        var names = Set<String>()
        for shot in shots {
            guard !shot.id.isEmpty, shot.id.utf8.count<100,
                  shot.id.allSatisfy({ $0.isLetter || $0.isNumber || $0=="-" || $0=="_" }),
                  names.insert(shot.id).inserted,
                  max(abs(shot.east),abs(shot.south))<9.9e11,
                  (1...155).contains(shot.fov), (1...100_000).contains(shot.altitude)
            else { throw WorldError.invalidScene }
        }
        guard !shots.isEmpty else { throw WorldError.invalidScene }
        return shots
    }
}

/// Search adjacent inhabited squares in the seed's atlas. A tile pair is
/// optional for reproducible scouting. Neither the search nor the flight
/// changes a settlement, road or terrain sample.
struct IntercityFlight {
    let a, b: SettlementAtlas.Town
    let seed: UInt32

    init(seed:UInt32, pair:String?) throws {
        var origins = [(RegionIndex,RegionIndex)]()
        if let pair {
            let coords = pair.split(separator:",").compactMap { Int($0) }
            guard coords.count==4, coords.allSatisfy({ (-29_999_999...29_999_999).contains($0) }),
                  abs(coords[0]-coords[2])+abs(coords[1]-coords[3])==1 else { throw WorldError.invalidScene }
            origins.append((RegionIndex(coords[0],coords[1]),RegionIndex(coords[2],coords[3])))
        } else {
            for i in 0..<360 {
                let x = Int(planKey(Point(Double(i),27),seed)%12001)-6000
                let y = Int(planKey(Point(117,Double(i)),seed)%12001)-6000
                let start = RegionIndex(x,y)
                origins.append((start,start &+ (i%2==0 ? RegionIndex(1,0):RegionIndex(0,1))))
            }
        }
        var best: (Double,SettlementAtlas.Town,SettlementAtlas.Town)?
        for (i,j) in origins {
            let origin = Point(Double(i.x),Double(i.y))*CruiseColumn.width
            let target = Point(Double(j.x),Double(j.y))*CruiseColumn.width
            let home = SettlementAtlas(seed:seed,around:origin)
            let towns = home.towns(around:origin)
            if towns.isEmpty { continue }
            let other = SettlementAtlas(seed:seed,around:target)
            let destinations = other.towns(around:target)
            if destinations.isEmpty { continue }
            let road = WatershedRoutes(seed:seed,tile:origin,atlas:home)
            let pass = i.x<j.x ? road.east : i.x>j.x ? road.west : i.y<j.y ? road.south:road.north
            if pass==nil { continue }
            for start in towns {
                for end in destinations where start.name != end.name {
                    let span = simd_distance(start.location,end.location)
                    guard (15000...52000).contains(span) else { continue }
                    let residents = Double(min(start.population,end.population))
                    let score = residents + home.urbanWeight*5500 - abs(span-33000)*0.1
                    if score > (best?.0 ?? -.infinity) { best = (score,start,end) }
                }
            }
        }
        guard let best else { throw WorldError.invalidScene }
        self.seed = seed
        a = best.1
        b = best.2
    }

    func shots(_ count:Int) throws -> [FlightCapture] {
        guard (2...14400).contains(count) else { throw WorldError.invalidScene }
        let span = simd_distance(a.location,b.location)
        let axis = (b.location-a.location)/span
        let side = Point(-axis.y,axis.x)
        let heading = atan2(axis.x,-axis.y)
        let core = SettlementAtlas(seed:seed,around:a.location).center-a.location
        let along = min(0.72,max(0.28,simd_dot(core,axis)/span))
        let draw = min(3100,max(-800,-simd_dot(core,side)*0.65))
        let world = WorldGeography(seed:seed)
        var shots = [FlightCapture]()
        for i in 0..<count {
            let t = Double(i)/Double(count-1)
            let u = t-0.54*sin(2*Double.pi*t)/(2*Double.pi)
            let h = sin(u*Double.pi)
            let turn = (u-along)/0.165
            let k = exp(-turn*turn)
            let range = u*(span+1950)-1580
            let lateral = 1230-draw*k+280*h
            let eye = a.location + axis*range + side*lateral
            let yaw = heading-0.78-0.36*k-0.27*h-0.20*t
            let altitude = max(910+980*h+88*k,world.height(eye)+725)
            shots.append(FlightCapture(id:String(format:"Flight-%04d",i),east:eye.x,south:eye.y,
                altitude:Float(altitude),yaw:Float(yaw),tilt:Float(0.57+0.125*h+0.035*t),
                fov:55,seconds:Float(42+80*t)))
        }
        return shots
    }
}
