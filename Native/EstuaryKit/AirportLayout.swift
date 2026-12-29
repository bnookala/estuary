import Foundation

/// Distances are metres in the graded field's frame. The apron is at −Z,
/// the city at +Z. A passenger terminal has its own entrance and check-in
/// hall. Connecting passages, piers and satellites do not count as halls.
extension AirportPlan {
    struct Terminal {
        let x, width, height: Double
        let accent: Int
        var left: Double { x - width / 2 }
        var right: Double { x + width / 2 }
    }

    struct Pier {
        let x, tip: Double
        let sideGates: Int
        static let outerEnd = 302.0

        // A right-angle narrowbody push needs 26 m to turn and 9 m
        // to straighten. Fit the row before the shortest lane ends.
        func sideGate(_ index:Int) -> Double {
            let first = tip + 34
            let pitch = min(61,(Self.outerEnd - 35 - first)/Double(max(1,sideGates-1)))
            return first + Double(index)*pitch
        }
    }

    struct Layout {
        let terminals: [Terminal]
        let piers: [Pier]
        let satelliteBays: Int
        let crescentBays: Int
        let hangars, cargoSheds, warehouses: Int
        var customGates = 0
        var customHalls: Int?
        var hallCount: Int { customHalls ?? terminals.count }
        var frontage: Double { (terminals.last?.right ?? 0) - (terminals.first?.left ?? 0) }
        var contactStands: Int { primaryStands + HeavyApron.gateCount }
        var primaryStands: Int {
            if customGates > 0 { return customGates }
            if satelliteBays > 0 { return 4 * satelliteBays + centralGates }
            return crescentBays * 3 + piers.reduce(0) { $0 + 2 * $1.sideGates + 1 }
        }
        var centralGates: Int { satelliteBays > 0 ? 5 : 0 }
    }

    var layout: Layout {
        let teal = 0x167a82, copper = 0xc5763d, blue = 0x386295
        func fingers(_ n: Int, spacing: Double, tip: Double, step: Double) -> [Pier] {
            (0..<n).map { index in
                let key = seed &* 1_664_525 &+ UInt32(index) &* 0x9e37_79b9
                let x = (Double(index) - Double(n-1)/2) * spacing
                // Leave room for a widebody tail and passing traffic at the inner tips.
                let z=tip + Double((key >> 12) % 4) * step
                let cross = n == 2 ? -43.0 : -150
                let stop = abs(x) < spacing ? max(z,cross+180) : z
                return Pier(x:x,tip:stop,sideGates:Int((317-z)/61))
            }
        }
        switch family {
        case .regional:
            return Layout(terminals:[Terminal(x:0,width:518,height:14,accent:teal)],
                          piers:fingers(2,spacing:331,tip:123,step:21),
                          satelliteBays:0,crescentBays:0,hangars:2,cargoSheds:2,warehouses:2)
        case .radialCore,.fanCore,.midfieldCore,.boulevard,.terraces:
            let core = family.coreSchedule
            return Layout(terminals:[],piers:[],satelliteBays:0,crescentBays:0,
                          hangars:4,cargoSheds:4,warehouses:5,customGates:core.gates,customHalls:core.halls)
        case .orchard:
            return Layout(terminals:[Terminal(x:-180,width:360,height:24,accent:blue),
                                     Terminal(x:180,width:360,height:24,accent:teal)],
                          piers:[],satelliteBays:0,crescentBays:0,hangars:4,cargoSheds:3,warehouses:4,
                          customGates:family.branchGateCount)
        case .rotunda,.crescent,.delta,.starfish:
            let span = family == .starfish ? 530.0 : family == .delta ? 616 : family == .crescent ? 580 : 632
            return Layout(terminals:[Terminal(x:0,width:span,height:22,accent:copper)],
                          piers:[],satelliteBays:0,crescentBays:family.largeSite ? 0 : 11,
                          hangars:3,cargoSheds:3,warehouses:3,customGates:family.isBranch ? family.branchGateCount : family.ringGateCount)
        case .courtyard,.piers:
            let span = family.isRing ? 404.0 : 556
            return Layout(terminals:[Terminal(x:-312,width:span,height:24,accent:blue),
                                     Terminal(x:312,width:span,height:20,accent:teal)],
                          piers:family.isRing ? [] : fingers(4,spacing:361,tip:-18,step:40),
                          satelliteBays:0,crescentBays:0,hangars:4,cargoSheds:3,warehouses:4,customGates:family.ringGateCount)
        case .necklace,.satellites:
            return Layout(terminals:[Terminal(x:-419,width:316,height:20,accent:teal),
                                     Terminal(x:0,width:380,height:29,accent:blue),
                                     Terminal(x:419,width:316,height:23,accent:copper)],
                          piers:[],satelliteBays:family.isRing ? 0 : seed & 1 == 0 ? 7 : 9,crescentBays:0,
                          hangars:4,cargoSheds:4,warehouses:5,customGates:family.ringGateCount)
        }
    }

    struct Runway {
        let x, z, length, width: Double
        let suffix: String
        /// Count the threshold links as two exits. Longer strips also
        /// have two oblique turnoffs next to the middle pair of exits.
        let exits: Int
        var angle = 0.0
        var isCrosswind: Bool { angle != 0 }
        var axis: Point { Point(cos(angle),sin(angle)) }
        var normal: Point { Point(-axis.y,axis.x) }

        // Station distances and lateral offsets use the strip's own frame.
        func point(_ station:Double, offset:Double = 0) -> Point {
            Point(x,z) + axis*(station-x) + normal*offset
        }
        var rapidExits: Int { length >= 3000 ? 2 : 0 }
        var start: Double { x - length / 2 }
        var end: Double { x + length / 2 }
        var taxi: Double { z + 173 }
        var reverseSuffix: String { suffix == "L" ? "R" : suffix == "R" ? "L" : suffix }
    }

    var runways: [Runway] {
        let shift = Double(seed % 5) * 45 - 90
        let length = 3600 + Double(seed % 4) * 100
        switch family {
        case .rotunda,.courtyard,.necklace,.radialCore,.fanCore,.midfieldCore,.boulevard,.terraces,.delta,.orchard,.starfish:
            return reclamation == nil ? crossingLayout.strips : crossingLayout.islandStrips
        case .regional:
            return [Runway(x:shift,z:-850,length:2450,width:45,suffix:"",exits:4)]
        case .crescent:
            return [Runway(x:shift,z:-850,length:length,width:60,suffix:"",exits:6)]
        case .piers:
            return [Runway(x:shift,z:-850,length:length,width:60,suffix:"L",exits:6),
                    Runway(x:-shift*2,z:-429,length:3020,width:45,suffix:"R",exits:6)]
        case .satellites:
            return [Runway(x:shift,z:-1086,length:length,width:60,suffix:"L",exits:8),
                    Runway(x:-shift,z:-753,length:3020,width:45,suffix:"C",exits:6),
                    Runway(x:-shift*2,z:-420,length:3350,width:45,suffix:"R",exits:6)]
        }
    }
}

extension SiteModel {
    /// A common rental hall with a through return aisle and a vehicle
    /// inspection canopy. Each fleet lot opens onto the cross aisle.
    static func rentalCentre(seed:UInt32, large:Bool) -> SiteModel {
        let count = large ? 4 : 2
        let width = Double(count) * 72
        var site = SiteModel(width:width, depth:152, seed:seed)
        site.plate(0,-40,width,72,0x787c7c)
        site.plate(0,-10,width,12,0x525759,6,0.12)
        for i in 0..<count {
            let x = (Double(i) - Double(count-1)/2)*72
            let lot = Self.streetParking(width:68,depth:80,seed:seed &+ UInt32(i))
            site.append(lot,at:x,36,y:0.1)
        }
        for side in [-1.0,1] {
            site.plate(side*53,-46,17,60,0x525759,6,0.11)
            site.plate(side*53,-46,0.35,59,0xeac658,6,0.15)
            for lane in [-1.0,1] {
                site.part("saloon",side*53+lane*3.8,-49,0.12,1.95,1.5,4.6,0x345675,0,1)
                site.box(side*53+lane*8,-49,0.12,0.72,5,1,0x405461)
            }
            site.box(side*53,-49,5,19,0.6,16,0xf3eee1)
            site.box(side*53,-57,4.5,19,0.75,0.3,0xe5a92f)
        }
        site.box(0,-43,0,72,8.7,33,0x417786,40)
        site.box(0,-43,8.6,77,1,36,0xe2e1d7)
        site.box(0,-62,4.2,75,0.7,7,0xe5a92f)
        for i in -2...2 {
            site.part("barrel",Double(i)*14,-43,9.6,13.6,2.6,31,0xdee6e3)
        }
        return site
    }
}
