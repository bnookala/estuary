import Foundation
import simd

/// Dimensions in metres in the asset frame (aft of nose, up, port).
/// tools/airport-audit checks these against the indexed Window Seat meshes,
/// painted L1 sill, native catalogue, wheels and extended wingtip positions.
public struct AirportAircraft: Sendable {
    public let id:String
    public let reference, length, span, noseGear, mainGear, halfTrack:Double
    public let door: SIMD3<Double>
    public let touchdown, rotate, power:Double
    public var heavy:Bool { span>40 }
    public var wheelbase:Double { mainGear-noseGear }
    // The indexed A380 wing fences reach 43.937 m from the asset origin.
    // Protect the full disc through turns. The 777-9 reservation includes
    // the entire hinge arc, even while both tips are upright.
    var radius:Double { id=="a388" ? 46 : max(reference,length-reference,span/2)+2 }
    var clearanceSpan:Double { id=="b779" ? 71.90:span }
    static let tipTicks = 40  // 20 seconds at two samples per second
    func fits(heavy:Bool,width:Double) -> Bool {
        self.heavy == heavy && width >= clearanceSpan+8
    }
    var turnRadius:Double { heavy ? 43:26 }
    /// Neutral GLB wheel pair centres in metres aft of the nose and
    /// to port. Body gears, centre gears and tandem trucks are distinct.
    public var wheels:[SIMD2<Double>] {
        switch id {
        case "b38m":
            return [Point(4.09,0), Point(19.69,-2.86), Point(19.69,2.86)]
        case "a20n":
            return [Point(5.07,0), Point(17.71,-3.795), Point(17.71,3.795)]
        case "a21n":
            return [Point(5.07,0), Point(21.97,-3.795), Point(21.97,3.795)]
        case "b77w":
            return [Point(5.89,0), Point(35.65712,-5.485), Point(35.65712,5.485), Point(37.11,-5.485), Point(37.11,5.485), Point(38.5832,-5.485), Point(38.5832,5.485)]
        case "b779":
            return [Point(5.89,0), Point(36.76712,-5.41), Point(36.76712,5.41), Point(38.22,-5.41), Point(38.22,5.41), Point(39.6932,-5.41), Point(39.6932,5.41)]
        case "b789","b789rr":
            return [Point(5.41,0), Point(30.48435,-4.9), Point(30.48435,4.9), Point(31.99565,-4.9), Point(31.99565,4.9)]
        case "a359":
            return [Point(4.63,0), Point(32.27,-5.3), Point(32.27,5.3), Point(34.31,-5.3), Point(34.31,5.3)]
        case "a223":
            return [Point(3.39,0), Point(18.7,-3.365), Point(18.7,3.365)]
        case "b744","b744pw","b744rr":
            return [Point(7.75,0), Point(31.0834,-5.5), Point(31.0834,5.5), Point(32.5566,-5.5), Point(32.5566,5.5), Point(34.1534,-1.92), Point(34.1534,1.92), Point(35.6266,-1.92), Point(35.6266,1.92)]
        case "b748":
            return [Point(7.75,0), Point(35.15245,-5.5), Point(35.15245,5.5), Point(36.58755,-5.5), Point(36.58755,5.5), Point(38.22245,-1.92), Point(38.22245,1.92), Point(39.65755,-1.92), Point(39.65755,1.92)]
        case "a388":
            return [Point(4.97,0), Point(32.725,-6.228), Point(32.725,6.228),
                    Point(34.425,-6.228), Point(34.425,6.228),
                    Point(35.151,-2.632), Point(35.151,2.632), Point(36.851,-2.632),
                    Point(36.851,2.632), Point(38.551,-2.632), Point(38.551,2.632)]
        case "a343":
            return [Point(6.67,0), Point(31.0595,-5.34), Point(31.0595,5.34), Point(33.04,0), Point(33.0405,-5.34), Point(33.0405,5.34)]
        default: preconditionFailure("Unmeasured aircraft")
        }
    }

    func canDepart(length available:Double) -> Bool {
        guard let roll=Self.rolls[id] else { return false }
        return roll.length<=available*0.88
    }

    static let types = Dictionary(uniqueKeysWithValues:fleet.map { ($0.id,$0) })

    public static let fleet:[AirportAircraft] = [
        .init(id:"b38m",reference:18.1562,length:39.47,span:36.012,noseGear:4.09,mainGear:19.69,halfTrack:2.86,
              door:.init(5.03,2.77,1.65888),touchdown:67,rotate:74,power:95),
        .init(id:"a20n",reference:17.2822,length:37.585,span:35.892,noseGear:5.07,mainGear:17.71,halfTrack:3.795,
              door:.init(5.04,3.345,1.9222),touchdown:65,rotate:73,power:93),
        .init(id:"a21n",reference:20.4746,length:44.525,span:35.892,noseGear:5.07,mainGear:21.97,halfTrack:3.795,
              door:.init(5.02,3.345,1.92164),touchdown:68,rotate:77,power:94),
        .init(id:"b77w",reference:33.9756,length:73.86,span:64.89201,noseGear:5.89,mainGear:37.11,halfTrack:5.485,
              door:.init(6.74,4.88,2.8781),touchdown:72,rotate:84,power:98),
        .init(id:"b779",reference:35.2958,length:76.73,span:71.89201,noseGear:5.89,mainGear:38.22,halfTrack:5.41,
              door:.init(6.76,4.93,2.88039),touchdown:70,rotate:82,power:97),
        .init(id:"b789",reference:28.8926,length:62.81,span:60.212,noseGear:5.41,mainGear:31.24,halfTrack:4.9,
              door:.init(6.3,4.27,2.59311),touchdown:69,rotate:80,power:96),
        .init(id:"b789rr",reference:28.8926,length:62.81,span:60.212,noseGear:5.41,mainGear:31.24,halfTrack:4.9,
              door:.init(6.3,4.27,2.59311),touchdown:69,rotate:80,power:95),
        .init(id:"a359",reference:30.728,length:66.8,span:64.842,noseGear:4.63,mainGear:33.29,halfTrack:5.3,
              door:.init(6.82,5.16,2.59668),touchdown:67,rotate:79,power:94),
        .init(id:"a223",reference:17.802,length:38.715,span:35.192,noseGear:3.39,mainGear:18.7,halfTrack:3.365,
              door:.init(5.2,3.125,1.67322),touchdown:63,rotate:70,power:92),
        .init(id:"b744",reference:32.5082,length:70.67,span:64.53201,noseGear:7.75,mainGear:31.82,halfTrack:5.5,
              door:.init(9.5,4.768,2.96312),touchdown:72,rotate:83,power:97),
        .init(id:"b744pw",reference:32.5082,length:70.67,span:64.53201,noseGear:7.75,mainGear:31.82,halfTrack:5.5,
              door:.init(9.5,4.768,2.96312),touchdown:72,rotate:83,power:97),
        .init(id:"b744rr",reference:32.5082,length:70.67,span:64.53201,noseGear:7.75,mainGear:31.82,halfTrack:5.5,
              door:.init(9.5,4.768,2.96312),touchdown:72,rotate:83,power:97),
        .init(id:"b748",reference:35.075,length:76.25,span:68.492,noseGear:7.75,mainGear:35.87,halfTrack:5.5,
              door:.init(9.5,4.768,2.96312),touchdown:72,rotate:84,power:96),
        .init(id:"a343",reference:29.2974,length:63.69,span:60.392,noseGear:6.67,mainGear:32.05,halfTrack:5.34,
              door:.init(5.85,4.595,2.40868),touchdown:68,rotate:79,power:96),
        .init(id:"a388",reference:33.4558,length:72.73,span:79.75,noseGear:4.97,mainGear:33.575,halfTrack:6.228,
              door:.init(6.32,5.18,2.72675),touchdown:71,rotate:76,power:96),
    ]

    /// Same independent engine spools, pitch threshold and 20 Hz integration
    /// as the host. Keep sub-tick samples so the runway requirement is exact.
    struct Roll {
        let distances:[Double]
        let speed:Double
        var length:Double { distances.last! }
        var seconds:Double { Double(distances.count-1)/20 }
    }
    static let rolls = Dictionary(uniqueKeysWithValues:fleet.map { p -> (String,Roll) in
        var a = 45.0, b = a, pitch = 0.0, speed = 0.0, distances = [0.0]
        while pitch <= 7.5 && distances.count < 3000 {
            a += min(p.power-a,(2.6+0.24*a)*0.05)
            b += min(p.power-b,(2.6+0.24*b)*0.048)
            let thrust = ((a+b)*0.5-30)/(p.power-38)
            speed += 2.3*min(1,max(0.06,thrust))*0.05
            distances.append(distances.last!+speed*0.05)
            if speed>p.rotate { pitch += 3*0.05 }
        }
        return (p.id,Roll(distances:distances,speed:speed))
    })
}
