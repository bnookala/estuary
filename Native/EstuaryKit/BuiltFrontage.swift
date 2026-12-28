import simd

/// An infill owner sees the buildings that survived subdivision, rail,
/// grade and right-of-way checks. Only keep statistics near a destination,
/// never a second copy of a city's private building stock.
struct BuiltFrontage {
    struct Sample {
        private(set) var count = 0
        private var bands = [Int](repeating:0,count:13)
        private var total = 0
        private(set) var homes = 0
        private(set) var urban = 0

        mutating func include(floors:Int, home:Bool, weight:Int) {
            let level = max(1,min(12,floors))
            bands[level] += weight
            total += weight
            count += 1
            if home { homes += weight }
            if !home && level>=3 { urban += weight }
        }

        var detachedShare:Double { Double(homes)/Double(max(1,total)) }
        var midRiseShare:Double { Double(urban)/Double(max(1,total)) }

        /// Weight each address, so a single tall neighbour cannot set the
        /// roofline for a street of two-storey buildings.
        func percentile(_ percent:Int) -> Int {
            guard total>0 else { return 0 }
            var running = 0
            for i in 1...12 {
                running += bands[i]
                if running*100>=total*percent { return i }
            }
            return 12
        }
    }

    private struct Lot {
        let center,axis,out:Point
        let halfWidth,halfDepth,drive:Double
        let town:Int?
    }
    private typealias Cell = SIMD2<Int>
    private var lots = [Lot]()
    private var grid = [Cell:[Int]]()
    private var observations = [Sample]()
    private var ids = [Point:Int]()
    private static func cell(_ p:Point) -> Cell {
        Cell(Int(floor(p.x/128)),Int(floor(p.y/128)))
    }

    init<S:Sequence>(_ sites:S) where S.Element == FacilitySite {
        for site in sites {
            switch site.use {
            case .hotel,.hospital,.university,.elementary,.middle,.high: break
            default: continue
            }
            let p = site.pad, i = lots.count
            let out = p.normal*site.facing
            let drive = simd_dot(site.entrance-p.center,out)-p.depth*0.5
            let lot = Lot(center:p.center,axis:p.axis,out:out,halfWidth:p.width/2,
                          halfDepth:p.depth/2,drive:drive,town:p.town)
            lots.append(lot)
            ids[p.center] = i
            observations.append(Sample())
            let radius = simd_abs(p.axis)*lot.halfWidth+simd_abs(out)*lot.halfDepth+80
            let a = Self.cell(p.center-radius), b = Self.cell(p.center+radius)
            for x in a.x...b.x { for z in a.y...b.y {
                grid[Cell(x,z),default:[]].append(i)
            } }
        }
    }

    mutating func record(_ p:Point, floors:Int, home:Bool, town:Int? = nil) {
        guard let near = grid[Self.cell(p)] else { return }
        for i in near {
            let lot = lots[i]
            guard lot.town==town else { continue }
            let v = p-lot.center
            let x = max(0,abs(simd_dot(v,lot.axis))-lot.halfWidth)
            let z = simd_dot(v,lot.out)
            let gap = max(0,abs(z)-lot.halfDepth)
            let squared = x*x+gap*gap
            guard squared<80*80 else { continue }
            // Directly opposite the gate counts more than the next row
            // behind it. A deep entrance court pushes the curb further out.
            let facing = z>lot.halfDepth && x<14 && gap<=lot.drive+47
            let weight = facing ? 4:squared<45*45 ? 2:1
            observations[i].include(floors:floors,home:home,weight:weight)
        }
    }

    func sample(_ site:FacilitySite) -> Sample? {
        guard let i = ids[site.pad.center], observations[i].count>=4 else { return nil }
        return observations[i]
    }
}

extension FacilitySite {
    mutating func adapt(to buildings:BuiltFrontage) {
        guard let s = buildings.sample(self) else { return }
        streetFloors = s.percentile(50)
        guard use == .hotel else { return }
        // The initial land-use bid estimates demand. Hotels can keep
        // their destination but change form once nearby roofs are known.
        let shoulder = s.percentile(75)
        let continuous = s.midRiseShare>=0.55 && s.detachedShare<0.40
        let mainStreet = pad.town != nil && collector && s.detachedShare<0.46 && shoulder>=3
        // Some owners retain the prevailing cornice. A busy street with
        // a second, higher roof line can support an extra setback floor.
        let key = planKey(pad.center,pad.seed ^ 0x19ca31d2)
        let bonus = key%4==0 ? 0:collector && shoulder>streetFloors && key%4==1 ? 2:1
        if mainStreet || (continuous && (streetFloors>=4 || shoulder>=5)) {
            // Reserve the large regional model for a true high-rise
            // cluster. Keep an occupied edge in a mid-rise street.
            if streetFloors<9 || lowRise {
                hotelFloors = max(4,min(10,streetFloors+bonus))
                lowRise = false
            }
        } else if !lowRise {
            if s.detachedShare>=0.55 || shoulder<=3 {
                lowRise = true
            } else if streetFloors<8 {
                hotelFloors = max(4,min(8,streetFloors+bonus))
            }
        }
    }
}
