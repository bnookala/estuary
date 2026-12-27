import Foundation
import simd

/// Scout a feature already present in the chosen world. This code only moves
/// the camera. No shot number, waypoint or subject ever enters the generator.
struct Exploration {
    enum Subject: String, CaseIterable { case city, coast, mountains, airport, town, anywhere }
    let target: Point
    let bearing, distance, altitude, speed: Double
    let subject: Subject
    let ground: Double

    init(seed: UInt32, subject: Subject) throws {
        let geo = WorldGeography(seed:seed)
        var state = UInt64(seed) ^ 0x1348_a475_6799_b7c1
        func unit() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11)/9007199254740992.0
        }
        func position() -> Double {
            (unit()<0.5 ? -1:1) * (48+floor(unit()*2300)) * MetroScale.span
        }
        self.subject = subject
        for attempt in 0..<640 {
            let base = Point(position(),position())
            let theta = unit()*2*Double.pi
            switch subject {
            case .anywhere:
                target = base+Point(unit()-0.5,unit()-0.5)*MetroScale.span
                bearing = theta
                distance = 3600
                altitude = 3200
                speed = 250
            case .mountains:
                let points = (0..<42).map { _ in base+Point(unit()-0.5,unit()-0.5)*MetroScale.span }
                guard let peak = points.max(by: { geo.height($0)<geo.height($1) }), geo.height(peak)>870 else { continue }
                target = peak
                bearing = theta
                distance = 2950
                altitude = 2060
                speed = 212
            case .airport, .town, .coast, .city:
                let atlas = SettlementAtlas(seed:seed,around:base)
                if subject == .airport {
                    guard atlas.hasAirport, !atlas.towns(around:atlas.airport).isEmpty else { continue }
                    target = atlas.airport
                    bearing = atlas.airportAngle + 0.38
                    distance = 1380
                    altitude = geo.height(target)+670
                    speed = 152
                } else if subject == .town {
                    guard let stop = atlas.towns(around:base).first, stop.population>3800,
                          simd_distance(stop.location,atlas.center)>35_000 else { continue }
                    target = stop.location
                    bearing = theta
                    distance = 1510
                    altitude = stop.elevation+885
                    speed = 136
                } else {
                    // Fall back to a smaller waterfront or wider view when
                    // the seed offers few cities directly on the coast.
                    let relaxed = subject == .coast && attempt >= 160
                    guard atlas.urbanWeight >= (relaxed ? 0.12:1) else { continue }
                    let center = atlas.center
                    if subject == .coast {
                        let range = relaxed ? 4300.0 : 1900.0
                        let dirs = (0..<24).map { i -> Point in
                            let a = Double(i)*Double.pi/12
                            return Point(sin(a),-cos(a))
                        }
                        guard let out = dirs.min(by:{ geo.height(center+$0*range)<geo.height(center+$1*range) }),
                              geo.height(center+out*range) < -5 else { continue }
                        target = center
                        bearing = atan2(-out.x,out.y)+0.43
                        distance = relaxed ? 4950:2820
                        altitude = geo.height(target)+(relaxed ? 2140:1260)
                        speed = 212
                    } else {
                        target = center
                        bearing = atlas.angle+0.36
                        distance = 1840
                        altitude = geo.height(target)+830
                        speed = 162
                    }
                }
            }
            ground = geo.height(target)
            return
        }
        throw WorldError.invalidScene
    }

    func view(at seconds: Double) -> (Point, WorldCamera) {
        let forward = Point(sin(bearing),-cos(bearing))
        let lateral = Point(cos(bearing),sin(bearing))
        let eye = target-forward*(distance-22*seconds)+lateral*(speed*seconds)
        let aim = target+lateral*(speed*seconds*0.29)-eye
        let pitch = atan2(altitude-ground,simd_length(aim))
        return (eye,WorldCamera(eye:SIMD3(0,Float(altitude),0),azimuth:Float(atan2(aim.x,-aim.y)),
                                tilt:Float(pitch),fov:54))
    }
}
