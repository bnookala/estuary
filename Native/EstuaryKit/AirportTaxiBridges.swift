import Foundation
import simd

extension Airfield {
    /// The offshore strip is reached over a common channel. Model the deck
    /// below the continuous taxiway and centre line drawn by crossingTaxiways.
    /// Haneda's D-runway links have 63 m decks and separate service bridges.
    func taxiBridges(_ sea: Double) {
        let north = AirportShoreline.northBank, south = AirportShoreline.southBank
        let length = south - north
        let mid = (north + south) / 2

        // Align the long spans on every crossing to keep a through route for
        // small craft. Shorter concrete spans continue to the terminal bank.
        let channel = 260.0
        var stations = [60.0, 130, 200, channel]
        for i in 1..<12 {
            stations.append(channel + (length - channel) * Double(i) / 12)
        }

        func crossing(_ x: Double, service: Bool) {
            let width = service ? 12.0 : 63.0
            let p = Point(x, mid)
            box(p, -1.10, width, 1.2, length + 4, 0xa7aaa4)
            for bank in [north, south] {
                box(Point(x, bank), sea - 2, width + 1, 0.90 - sea, 9, 0x858c8a)
            }
            // Recessed longitudinal girders. The edge girders read as a dark
            // band below the pale coping, even from a shallow approach.
            let n = service ? 1 : 3
            let pitch = service ? 4.2 : 9.25
            for i in -n...n {
                let q = p + Point(Double(i) * pitch, 0)
                box(q, -3.49, 1.9, 2.39, length, 0x48666e)
                box(q, -3.50, 2.6, 0.24, length, 0x37575e, 0, 0, 1)
            }
            for s in stations {
                let q = Point(x, north + s)
                let marine = s < channel
                let cap = service ? 10.9 : 59.0
                box(q, -4.89, cap, 1.4, 4.6, 0x939997)
                let columns = service ? [0.0] : [-24.0, -8, 8, 24]
                for u in columns {
                    let foot = q + Point(u, 0)
                    box(foot, sea - 2, 4.3, -2.89 - sea, 4.9, 0xabb2ad)
                    if !marine { box(foot, sea - 1, 6.1, 2.75, 7.7, 0x667373) }
                }
                if marine {
                    // Dark rubbing strips and painted end caps on the larger
                    // foundations mark the two 70 m navigation openings.
                    box(q, sea - 1.4, width + 3, 3.4, 10, 0x777f80)
                    for side in [-1.0, 1] {
                        let end = q + Point(side * (width / 2 + 1.5), 0)
                        box(end, sea, 2, 2.1, 8, 0x35464c)
                        box(end, sea + 2.1, 2, 0.85, 8, 0xe6a343)
                    }
                }
            }
        }

        for x in AirportShoreline.taxiways {
            crossing(x, service: false)
            for side in [-1.0, 1] {
                let edge = Point(x + side * 30.85, mid)
                box(edge, 0.1, 1.3, 0.49, length, 0xd5d5c7)
                pad(Point(x + side * 28.7, mid), 0.7, length, 0x6c7778, 0.15, 0, 6, 1)
                // Leave the 31 m paved strip clear. Express movement joints
                // only on the exposed shoulders, with blue lamps continuing
                // past each abutment to guide aircraft onto the deck.
                for s in [0.0, 130, channel, (length + channel) / 2, length] {
                    pad(Point(x + side * 22.9, north + s), 14.6, 0.55, 0x636c69, 0.18, 0, 6, 1)
                }
                for i in -1...13 {
                    let z = north + length * Double(i) / 12
                    box(Point(x + side * 16.7, z), 0, 0.87, 0.55, 0.87, 0x338de3, 0, 0, 1)
                }
            }
        }

        // Keep the maintenance vehicles on their own crossing, connected
        // directly to the perimeter lanes 22 m behind the seawalls.
        let road = AirportShoreline.service
        crossing(road, service: true)
        pad(Point(road, mid), 10, length + 44, asphalt, 0.21)
        for z in [north - 22, south + 22] {
            pad(Point(road, z), 19, 11, asphalt, 0.19)
        }
        for side in [-1.0, 1] {
            box(Point(road + side * 5.42, mid), 0.1, 0.84, 1.19, length, metal)
            pad(Point(road + side * 4.47, mid), 0.34, length, white, 0.27, 0, 6, 1)
            let z = mid + side * 137
            part("van", Point(road + side * 2.25, z), 0.23, 2.38, 2.6, 5.7,
                 side > 0 ? white : 0xd88736, side > 0 ? 0 : .pi, 0, 1)
        }
        for z in stride(from: north + 5, to: south, by: 20.0) {
            pad(Point(road, z), 0.42, 8, white, 0.27, 0, 6, 1)
        }
    }
}
