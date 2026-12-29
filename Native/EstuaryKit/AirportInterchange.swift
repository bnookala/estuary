import Foundation

/// The public side of a graded airport. Coordinates are in the same metres
/// as the airfield, with +Z toward the city. Each frontage gets a transfer
/// hall on the far side of the coach loop. A cross street at Z=770 serves
/// the lots, hotels and station without crossing a single rail at grade.
struct AirportInterchange {
    private let seed: UInt32
    private let stationX: Double
    private let services: [Service]
    private let lotsPerSide: Int
    private let garages: [Double]
    private let glass = 0x497987, ivory = 0xe0e3db, stone = 0xc6bda9
    private let road = 0x525759, green = 0x517741, teal = 0x23747c
    private var regional: Bool { services.first == .shuttle }
    // The longest platform leaves 315 m to reach the portal. A 10.8 m
    // deck gives the express a 9.27 m fall (2.94%) while its underside
    // still clears the distribution road by more than eight metres.
    private var deck: Double { regional ? 8.2 : 10.8 }

    private enum Service {
        case shuttle, metro, express
        var length: Double {
            switch self {
            case .shuttle: return 96
            case .metro: return 120
            case .express: return 168
            }
        }
        var color: Int { self == .express ? 0xa24730 : 0x187f92 }
    }

    private init(_ plan: AirportPlan) {
        seed = plan.seed
        switch plan.family {
        case .regional:
            stationX = 238
            services = [.shuttle]
            lotsPerSide = 1
            garages = []
        case .radialCore,.fanCore,.midfieldCore,.boulevard,.terraces: preconditionFailure("Use coreAccess for a road loop")
        case .crescent,.rotunda,.delta,.starfish:
            stationX = 242
            services = [.metro]
            lotsPerSide = 1
            garages = [-151]
        case .piers,.courtyard,.orchard:
            stationX = 312
            services = [.express]
            lotsPerSide = 2
            garages = [-171, 171]
        case .satellites,.necklace:
            stationX = 402
            services = [.express, .metro]
            lotsPerSide = 3
            garages = [-310, -150, 150]
        }
    }

    static func bridgeOffset(_ plan: AirportPlan) -> Double { Self(plan).stationX }

    static func model(plan: AirportPlan) -> SiteModel {
        let interchange = Self(plan)
        var site = SiteModel(width: plan.halfSize.x * 2, depth: plan.halfSize.y * 2, seed: plan.seed)
        interchange.build(&site)
        return site
    }

    private func build(_ site: inout SiteModel) {
        for sign in [-1.0, 1] {
            let x = sign * stationX
            shortStay(&site, side: sign)
            if !regional || sign > 0 { skybridge(&site, x: x) }
        }
        hotel(&site, x: -stationX, linked: !regional, key: seed)
        if lotsPerSide > 1 {
            hotel(&site, x: stationX + 176, linked: false, key: seed ^ 0x83bd)
        }
        station(&site)
        taxiRank(&site)
        for (index, x) in garages.enumerated() {
            parkingStructure(&site, x: x, key: seed &+ UInt32(index * 37))
        }
    }

    // Moving cars and coaches run below the glass walks. The lift core
    // stands on the transfer island, between its two rows of coach bays.
    private func skybridge(_ site: inout SiteModel, x: Double) {
        let z = 540.0, run = 148.0
        site.box(x, z, deck - 0.6, 8.7, 0.6, run, ivory)
        site.box(x, z, deck, 8.1, 3.6, run, glass, 2)
        site.box(x, z, deck + 3.6, 9.1, 0.46, run, ivory)
        for i in -5...5 {
            let at = z + Double(i) * 13
            site.box(x, at, deck + 4.06, 3.8, 0.2, 10.5, glass, 0, 1)
            site.box(x, at - 6, deck - 0.2, 8.6, 4.2, 0.42, ivory, 0, 1)
        }
        if regional { site.plate(x - 12, 546, 42, 16, stone, 52) }
        site.box(x, 546, 0, 7, deck, 6.4, glass, 40)
        site.box(x, 546, deck + 4, 9.7, 0.97, 8, teal)
        for side in [-1.0, 1] {
            site.box(x + side * 3.65, 546, 0, 0.56, deck, 6.5, ivory)
        }
    }

    private func atrium(_ site: inout SiteModel, x: Double, width: Double) {
        site.box(x, 632, 0, width, deck + 5, 38, glass, 2)
        site.box(x, 632, deck - 0.68, width + 1, 0.68, 39, ivory)
        site.box(x, 632, deck + 5, width + 3, 0.53, 41, ivory)
        let bays = Int(width / 13)
        let span = width / Double(bays)
        for i in 0..<bays {
            let u = x + (Double(i) - Double(bays - 1) / 2) * span
            site.part("barrel", u, 632, deck + 5.53, 38, 2.2, span - 0.3, ivory, 0, 0, .pi / 2)
            site.box(u, 632, deck + 7.57, span * 0.42, 0.36, 27, glass)
        }
    }

    private func station(_ site: inout SiteModel) {
        let width = services.count == 1 ? 48.0 : 68
        site.plate(stationX, 637, width + 10, 52, stone, 52)
        atrium(&site, x: stationX, width: width)
        stationCourt(&site)
        for (i, service) in services.enumerated() {
            let x = stationX + (Double(i) - Double(services.count - 1) / 2) * 24
            platform(&site, x: x, service: service)
        }
    }

    // The same strip of land between the first track and the short-stay
    // lot serves all four scales. Place the café by the ticket hall,
    // keeping a shaded path past its terrace to the distributor.
    private func stationCourt(_ site: inout SiteModel) {
        let x = stationX - 45
        site.plate(x, 689, 31, 140, stone, 52, 0.06)
        site.plate(x + 9, 639, 26, 9, stone, 52, 0.08)
        site.box(x, 659, 0.06, 17, 4.2, 12, glass, 2)
        site.box(x, 661, 4.26, 20, 0.57, 18, ivory)
        site.box(x, 669.84, 3.81, 20, 0.58, 0.34, teal)
        site.part("roofplant", x - 3, 657, 4.83, 4.2, 1.4, 3.7, 0x929d9b)
        for side in [-1.0, 1] {
            site.box(x + side * 8, 669, 0.06, 0.43, 4.2, 0.43, ivory)
            for i in 0..<3 {
                let at = 673 + Double(i) * 7
                site.part("parasol", x + side * 5, at, 0.06, 4.2, 3.4, 4.2, i == 1 ? ivory : 0xb55f38)
                site.part("bench", x + side * 5, at + 1.3, 0.06, 2.1, 0.94, 0.76, 0x86523b, 0, 1)
            }
            let bank = x + side * 12
            site.plate(bank, 699, 4, 106, 0x748d57, 4, 0.09)
            for i in 0..<7 {
                site.part("crown", bank, 674 + Double(i) * 12, 0.09, 7, 10, 7, green, 9)
            }
        }
        site.box(x, 717, 0.06, 9, 0.31, 38, ivory)
        site.plate(x, 717, 8, 37, 0x348c9c, 62, 0.4)
    }

    /// Each island has its own pair of tracks, bumper stops, tactile strips
    /// and a sheltered walk straight into the bridge-level ticket hall.
    private func platform(_ site: inout SiteModel, x: Double, service: Service) {
        let length = service.length, center = 651 + length / 2
        let rail = deck - 1.05
        let end = max(790, 651 + length)
        let portal = 1134.0
        site.box(x, center, rail, 8.6, deck - rail, length, stone)
        for side in [-1.0, 1] {
            site.plate(x + side * 3.92, center, 0.34, length, 0xf7bb40, 0, deck + 0.04)
        }
        // Columns only on the island. Leave the outer half of each
        // carriage exposed from the air, including the cab at the tail.
        let cover = length - 21
        for i in 0...Int(cover / 12) {
            let z = 655 + Double(i) * 12
            site.box(x, z, deck, 0.7, 5, 0.7, teal)
            site.box(x, z, deck + 4.7, 10.7, 0.38, 0.47, ivory)
            if i % 2 == 1 { site.part("bench", x + 1.3, z, deck, 2, 1, 0.68, teal, 0, 1, .pi / 2) }
        }
        let z = 651 + cover / 2
        site.part("barrel", x, z, deck + 5, cover, 1.7, 11, ivory, 0, 0, .pi / 2)
        site.box(x, z, deck + 6.59, 3.8, 0.32, cover - 4, glass)
        for side in [-1.0, 1] {
            site.box(x + side * 5.4, z, deck + 4.6, 0.33, 0.59, cover, service.color)
        }

        // The deck remains level above the 18 m distributor, then falls
        // toward the tunnel. Each girder, rail and parapet takes the same
        // centre elevation and rise. The kit's material 7 draws sleepers
        // and a pair of rails at gauge along each track's local +Z.
        let fall = 0.48 - rail
        for approach in [false, true] {
            let a = approach ? end : 651, b = approach ? portal : end
            let rise = approach ? fall : 0, y = rail + rise / 2
            let z = (a + b) / 2, run = b - a
            site.box(x, z, y - 1.5, 18.8, 1.43, run, 0x989a93, rise: rise)
            for side in [-1.0, 1] {
                let track = x + side * 6.22
                site.part("surface", track, z, y, 4.14, 1, run, 0x656664, 7, rise: rise)
                site.box(x + side * 9.18, z, y - 0.1, 0.4, 1.05, run, ivory, rise: rise)
            }
        }
        // No pier in the carriageway, including both shoulders.
        for z in stride(from: 671.0, to: portal, by: 28) {
            if abs(z - 770) < 13 { continue }
            let h = rail + min(0, fall * (z - end) / (portal - end)) - 1.5
            if h > 0.7 {
                site.box(x, z, 0, 4.2, h, 2.4, 0xb1b1a8)
                site.box(x, z, h - 0.7, 15.4, 0.78, 2.4, ivory)
            }
        }
        for side in [-1.0, 1] {
            let track = x + side * 6.22
            site.box(track, 653, rail, 3.3, 1.24, 1.2, 0x565e60)
            site.box(track, 653, rail + 1.23, 3.44, 0.43, 1.2, 0xc54431)
            if side > 0 {
                let car = service == .express ? 23.0 : 19.6
                let count = Int((length - 11) / (car + 0.6))
                for i in 0..<count {
                    let at = 659 + car / 2 + Double(i) * (car + 0.6)
                    site.part("railcar", track, at, rail + 0.08, 3.04, 3.78, car, service.color)
                }
            }
        }
        // A cut-and-cover throat ends the visible rail run on airport
        // property. It does not imply a route in the regional rail graph.
        site.box(x, portal + 19, 0, 23.5, 7.2, 38, 0x989991)
        site.box(x, portal + 19, 7.2, 24, 0.8, 39, 0x738851, 4)
        for side in [-1.0, 1] {
            site.box(x + side * 6.22, portal - 0.1, 0.44, 6.75, 5.85, 0.22, 0x19232a)
            site.box(x + side * 6.22, portal - 0.8, 6.29, 7.4, 0.43, 2, ivory)
            site.part("roofplant", x + side * 5, portal + 26, 8, 5, 1.8, 7, 0xaead9e)
        }
    }

    private func hotel(_ site: inout SiteModel, x: Double, linked: Bool, key: UInt32) {
        var lodging = SiteModel.hotel(width: 104, depth: 50, seed: key, streetFloors: linked ? 12 : 8)
        let style = FacadeStyle.make(use: .hotel, neighborhood: .downtown, seed: key,
                                     overrides: .init(material: .stone, windows: .ribbon))
        lodging.finishWalls(style, includingGlass: false)
        site.plate(x, 675, 108, 60, 0xaeaa9c, 52, 0.02)
        site.append(lodging, at: x, 676, yaw: .pi)
        if linked {
            atrium(&site, x: x, width: 54)
            site.box(x, 656.5, 0, 15, deck + 4, 11, glass, 2)
            site.box(x, 656.5, deck + 4, 16, 0.45, 11, ivory)
        } else {
            site.plate(x, 616, 64, 8, stone, 52, 0.09)
            site.plate(x, 637, 5, 35, stone, 52)
            for i in -3...3 where i != 0 {
                site.part("crown", x + Double(i) * 9, 640, 0, 8, 11, 8, green, 9)
            }
        }
        // The ground-level walk turns round the hotel wing to the lobby.
        // Between the second hotel and station it skirts the taxi loop.
        let inward = x < 0 ? 1.0 : -1.0
        let link = x < 0 ? 57.0 : x - stationX
        site.plate(x + inward * link / 2, 616, link, 8, stone, 52, 0.08)
        site.plate(x + inward * 57, 662, 3, 94, stone, 52)
        site.plate(x + inward * 37, 708, 41, 3, stone, 52)
        // Two drives meet the hotel porte cochère, flanking a planted
        // court. The hotel's parking aisles open off its own forecourt.
        for side in [-1.0, 1] {
            let u = x + side * 11
            site.plate(u, 732, 8, 64, road, 6, 0.04)
            site.plate(u + side * 6, 731, 3, 60, stone, 52, 0.07)
            for i in 0..<4 {
                site.part("crown", x + side * 29, 715 + Double(i) * 12, 0, 10, 13, 10, green, 9)
            }
        }
        site.plate(x, 732, 10, 44, 0x839f61, 4)
        for i in -1...1 {
            site.part("fanpalm", x, 732 + Double(i) * 14, 0.06, 7, 12, 7, green, 9)
        }
    }

    private func taxiRank(_ site: inout SiteModel) {
        let x = stationX + 72
        // A loop to the east of the railway. The waiting line is on the
        // station side, with a wide turning head and a clear bypass lane.
        site.plate(x, 692, 52, 144, road)
        site.plate(x + 1, 705, 22, 119, stone, 52, 0.11)
        site.plate(x + 1, 703, 17, 104, 0x839953, 4, 0.15)
        site.plate(x - 37, 674, 22, 102, stone, 52, 0.09)
        site.plate(x - 48, 635, 19, 10, stone, 52, 0.1)
        for i in 0..<6 {
            site.part("crown", x + 1, 658 + Double(i) * 18, 0.15, 12, 14, 12, green, 9)
        }
        let cars = regional ? 6 : 12
        let length = Double(cars) * 6.7
        for i in 0..<cars {
            let z = 644 + Double(i) * 6.7
            site.part("saloon", x - 23, z, 0.09, 1.87, 1.56, 4.65, i % 3 == 0 ? ivory : 0xeab13f, 0, 1, .pi)
            site.plate(x - 21, z, 0.22, 3.5, ivory, 0, 0.11)
            if i % 2 == 0 {
                site.box(x - 29, z, 0.09, 0.45, 4.32, 0.45, teal)
                site.part("bench", x - 32, z, 0.09, 2.2, 1, 0.82, 0x936848, 0, 1, .pi / 2)
            }
        }
        site.box(x - 27, 640 + length / 2, 4.4, 11, 0.5, length, ivory)
        site.box(x - 21.5, 640 + length / 2, 4.07, 0.28, 0.65, length, teal)
        for i in -3...3 {
            site.plate(x - 18, 634 + Double(i) * 1.2, 16, 0.52, ivory, 0, 0.11)
        }
    }

    private func shortStay(_ site: inout SiteModel, side: Double) {
        // The first row of each lot looks onto the public footway.
        // A six-metre aisle leads to the distributor at the opposite end.
        let width = (stationX - 114) / Double(lotsPerSide)
        let span = stationX - 71
        site.plate(side * (50 + span / 2), 616, span, 8, stone, 52, 0.09)
        // Continue the terminal's crossing from the coach island over
        // the return lane. Its painted stripes stay flush with the road.
        let crossing = side * (regional ? 293.0 : 576) * 0.34
        for mark in -3...3 {
            site.plate(crossing + Double(mark) * 1.8, 585, 0.91, 55, ivory, 6, 0.12)
        }
        for i in 0..<lotsPerSide {
            let x = side * (50 + (Double(i) + 0.5) * width)
            let key = seed &+ UInt32(i) &+ (side < 0 ? 437 : 831)
            let lot = SiteModel.streetParking(width: width - 5, depth: 103, seed: key)
            site.append(lot, at: x, 678.5, yaw: .pi)
            site.plate(x, 747, 7.8, 35, road, 6, 0.04)
            site.plate(x, 624, 6, 10, stone, 52, 0.07)
            // Leave the centre aisle clear through both planted verges.
            for sign in [-1.0, 1] {
                for j in 1...3 {
                    let u = x + sign * Double(j) * (width - 12) / 7
                    site.part("crown", u, 622.5, 0, 7, 9, 7, green, 9)
                    site.part("crown", u, 747, 0, 9, 11, 9, 0x637f44, 9)
                }
            }
        }
    }

    /// Four open parking wings face one shared entrance aisle. Each wing
    /// carries its own ramps, lift shaft, roof spaces and parked cars.
    private func parkingStructure(_ site: inout SiteModel, x: Double, key: UInt32) {
        site.plate(x, 852, 146, 130, 0xa9a797, 52, 0.01)
        site.plate(x, 818, 11, 82, road, 6, 0.03)
        site.plate(x, 852, 124, 14, road, 6, 0.04)
        for side in [-1.0, 1] {
            let u = x + side * 39
            for row in [-1.0, 1] {
                // Match storey counts but give each roof a separate occupancy.
                let offset: UInt32 = (side < 0 ? 32 : 0) + (row < 0 ? 16 : 0)
                let wing = SiteModel.garage(width: 64, depth: 52, seed: key &+ offset)
                site.append(wing, at: u, 852 + row * 33, yaw: row > 0 ? 0 : .pi)
            }
            for i in 0..<5 {
                site.part("crown", x + side * (12 + Double(i) * 13), 925, 0, 11, 14, 11, green, 9)
            }
        }
        site.box(x, 883, 0, 11, 15, 40, glass, 2)
        site.box(x, 883, 15, 12, 0.8, 41, ivory)
        site.box(x, 862, 4.6, 10, 0.45, 5, teal)
    }
}
