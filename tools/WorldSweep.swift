import Foundation
import simd

/// Exercise the same CPU planner, terrain, geometry and publication gate that feed
/// Metal. No drawable, GPU, app bundle, fixed tour or preselected flight is involved.
@main
struct WorldSweep {
    struct Case {
        let seed: UInt32
        let x, y: Int
        var origin: Point { Point(Double(x), Double(y)) * CruiseColumn.width }
        var replay: String { "tools/sweep-worlds.sh --replay \(seed) \(x) \(y)" }
    }

    // Keep minimized reproductions that exposed publication or planning defects.
    // The full set runs in CI in addition to the variable seed batch.
    static let regressions = [
        Case(seed: 2766653016, x: 27596, y: -32211), // airfield exit too close to a lake
        Case(seed: 1034618469, x: 80356, y: -40341), // constrained road approach
        Case(seed: 3731638583, x: 1164, y: -27006),
        Case(seed: 93180043, x: 0, y: -1), // inland river immediately beyond a rail pass
        Case(seed: 230572107, x: 245, y: -265),  // no exposed land triangles
        Case(seed: 2567798687, x: 225, y: -284), // airfield without a local town
        Case(seed: 911549083, x: 553, y: -553), // hillside distributor below the tide line
        Case(seed: 4029975910, x: 6165, y: -445), // coastal approach in an airport region
        Case(seed: 199378803, x: -34471, y: 14404), // industry setback across the block
        Case(seed: 2829207999, x: 29401, y: -9406), // infeasible first survey, accepted second pass
        Case(seed: 2787697317, x: 315, y: -196), // two settlements, four road passes
        Case(seed: 964145020, x: 50816, y: -55279), // closed lake below proposed town and airfield
    ]

    struct Problem: Error, CustomStringConvertible {
        let description: String
        init(_ message: String) { description = message }
    }

    struct Options {
        var seed = UInt64.random(in: .min ... .max)
        var plans = 1024, tiles = 12
        var regressions = false
        var replay: Case?

        init() throws {
            let args = Array(CommandLine.arguments.dropFirst())
            let usage = "Usage: tools/sweep-worlds.sh [--seed N] [--plans N] [--tiles N] [--regressions] | --replay WORLD_SEED X Y"
            if args.first == "--replay" {
                guard args.count == 4, let world = UInt32(args[1]), let x = Int(args[2]), let y = Int(args[3]),
                      (-30_000_000...30_000_000).contains(x), (-30_000_000...30_000_000).contains(y)
                else { throw Problem(usage) }
                replay = Case(seed: world, x: x, y: y)
                plans = 0
                tiles = 0
                return
            }
            var iterator = args.makeIterator()
            while let flag = iterator.next() {
                if flag == "--regressions" {
                    regressions = true
                    continue
                }
                guard let value = iterator.next(), let number = UInt64(value) else { throw Problem(usage) }
                switch flag {
                case "--seed": seed = number
                case "--plans" where number <= 1_000_000: plans = Int(number)
                case "--tiles" where number <= 1_000_000: tiles = Int(number)
                default: throw Problem(usage)
                }
            }
            guard plans + tiles > 0 || regressions else { throw Problem(usage) }
        }
    }

    // Separate streams keep the Nth full tile stable when the survey budget changes.
    struct Draw {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9e37_79b9_7f4a_7c15
            var h = state
            h = (h ^ (h >> 30)) &* 0xbf58_476d_1ce4_e5b9
            h = (h ^ (h >> 27)) &* 0x94d0_49bb_1331_11eb
            return h ^ (h >> 31)
        }

        mutating func sample(_ index: Int) -> Case {
            let seed = UInt32(truncatingIfNeeded: next())
            let x = Int(next() % 200_001) - 100_000
            let y = Int(next() % 200_001) - 100_000
            let random = Case(seed: seed, x: x, y: y)
            // Half the draws are unconditional. Also stress the expensive end
            // of the distribution without requesting any particular city type.
            if index % 4 >= 2 { return random }
            let atlas = SettlementAtlas(seed: seed, around: random.origin)
            guard atlas.urbanWeight > 0 else { return random }
            let site = index % 4 == 1 && atlas.hasAirport ? atlas.airport : atlas.center
            let k = EstuaryCruise.index(site)
            return Case(seed: seed, x: k.x, y: k.y)
        }
    }

    var failures = 0, surveys = 0, empty = 0, towns = 0, accepted = 0, revised = 0, warned = 0
    var roadGrade = 0.0, railGrade = 0.0
    var features = Features()

    struct Features {
        var junctions = 0, connectors = 0, metrosWithPass = 0
        var served = 0.0, surveyed = 0.0
        var gradeSeparated = 0, crossTown = 0
        var residentialCourts = 0, freightCourts = 0
        var inlandTiles = 0, waterTriangles = 0, piers = 0
        var urban = 0.0, wild = 0.0

        private var uses = [Facility:Int]()
        private var measuredSites = 0, streetHotels = 0, plantedSites = 0
        private var inns = 0, lowWards = 0, separateSchoolGates = 0, hospitalWalks = 0

        /// Check the actual placements, including pairs chosen in different
        /// passes (e.g. a town hospital and the adjacent metro district).
        private mutating func checkFacilities(_ sites:[FacilitySite]) throws {
            var centres = [Facility:[Point]](), schools = [Point]()
            for site in sites {
                let use = site.use, p = site.pad.center
                let distance = CivicDistricts.spacing(use)
                if centres[use]?.contains(where:{ simd_distance_squared($0,p)<distance*distance }) == true {
                    throw Problem("Closely spaced \(use.rawValue) sites near \(p)")
                }
                if use == .hospital && !site.collector {
                    throw Problem("Hospital without collector frontage at \(p)")
                }
                if use == .elementary || use == .middle || use == .high {
                    if schools.contains(where:{ simd_distance_squared($0,p)<460*460 }) {
                        throw Problem("Overlapping school catchments near \(p)")
                    }
                    schools.append(p)
                }
                if site.streetFloors>0 { measuredSites += 1 }
                if !site.avenueTrees.isEmpty { plantedSites += 1 }
                if let floors = site.hotelFloors {
                    guard use == .hotel, !site.lowRise, (4...10).contains(floors), site.streetFloors>0 else {
                        throw Problem("Invalid street hotel at \(p)")
                    }
                    streetHotels += 1
                }
                if site.lowRise {
                    if use == .hotel { inns += 1 }
                    if use == .hospital { lowWards += 1 }
                }
                if let other = site.sideAccess {
                    let pad = site.pad
                    let gate = pad.point(other.offset,site.facing*pad.depth/2)
                    let length = simd_distance(gate,other.end)
                    let walk = use == .hospital
                    let half = walk ? 1.0:3.05
                    guard length>0.8, length<62, abs(other.offset)+half<=pad.width/2,
                          abs(simd_dot(other.end-gate,pad.axis))<0.001,
                          simd_dot(other.end-gate,pad.normal)*site.facing>0,
                          abs(other.offset)>half+(walk ? 3.05:1.4)
                    else { throw Problem("Conflicting pedestrian and vehicle gates at \(p)") }
                    if walk { hospitalWalks += 1 } else { separateSchoolGates += 1 }
                }
                centres[use,default:[]].append(p)
                uses[use,default:0] += 1
            }
        }

        /// Verify the published road graph independently of the planner's
        /// district labels. One flood from all regional roads covers every
        /// court, even on tiles with hundreds of thousands of street edges.
        private mutating func checkCourts(_ roads: StreetNetworkMap) throws {
            guard !roads.turningCourts.isEmpty else { return }
            // Each endpoint heads a linked list of incident edges. Store
            // both directions together to avoid an allocation per junction.
            var first = [Point:Int](), next = [Int](), stack = [Point]()
            first.reserveCapacity(roads.edges.count)
            next.reserveCapacity(2 * roads.edges.count)
            for edge in roads.edges {
                next.append(first.updateValue(next.count, forKey: edge.a) ?? -1)
                next.append(first.updateValue(next.count, forKey: edge.b) ?? -1)
                if edge.kind == .regional { stack.append(edge.a) }
            }
            var heads = Set<Point>(), freight = 0
            for court in roads.turningCourts {
                let p = ApproachIndex.node(court.center)
                guard heads.insert(p).inserted, let i = first[p],
                      next[i] == -1, roads.edges[i / 2].kind == .metro else {
                    throw Problem("Expected a unique turning court at a single metro endpoint at \(p)")
                }
                if court.industrial { freight += 1 }
            }
            while !heads.isEmpty, let p = stack.popLast() {
                guard var i = first.removeValue(forKey: p) else { continue }
                heads.remove(p)
                while i >= 0 {
                    let edge = roads.edges[i / 2]
                    let q = i.isMultiple(of: 2) ? edge.b : edge.a
                    if first[q] != nil { stack.append(q) }
                    i = next[i]
                }
            }
            if let p = roads.turningCourts.lazy.map({ ApproachIndex.node($0.center) }).first(where: heads.contains) {
                throw Problem("\(heads.count) turning courts without a regional road connection, first at \(p)")
            }
            residentialCourts += roads.turningCourts.count - freight
            freightCourts += freight
        }

        mutating func record(_ tile: CruiseBake) throws {
            let d = tile.directory, c = tile.column
            guard let roads = d.streetNetwork, let coast = d.waterfront,
                  roads.metroMetres.isFinite, roads.servedMetres >= 0,
                  roads.servedMetres <= roads.metroMetres + 0.001,
                  coast.urbanMetres.isFinite, coast.wildMetres.isFinite,
                  coast.urbanMetres >= 0, coast.wildMetres >= 0,
                  coast.piers == 0 || coast.urbanMetres > 0
            else { throw Problem("Missing or inconsistent street or shoreline survey") }
            try checkCourts(roads)
            try checkFacilities(d.facilities)
            junctions += roads.regionalJunctions
            connectors += roads.connectors
            gradeSeparated += roads.bridgeConnectors
            crossTown += roads.crossTownLinks
            // Measure street length on tiles with an intercity pass. Include
            // even a completely disconnected metro in the denominator.
            let intercity = c.roadWest != nil || c.roadEast != nil || c.northPass != nil || c.southPass != nil
            if intercity && roads.metroMetres > 0 {
                metrosWithPass += 1
                served += roads.servedMetres
                surveyed += roads.metroMetres
                WorldSweep.log("  metroMetres=\(Int(roads.metroMetres)) unserved=\(Int(roads.metroMetres-roads.servedMetres))" +
                               " elevated=\(roads.bridgeConnectors) crossTown=\(roads.crossTownLinks)")
            }
            if let water = d.inlandWater {
                inlandTiles += 1
                waterTriangles += water.count / 3
            }
            urban += coast.urbanMetres
            wild += coast.wildMetres
            piers += coast.piers
        }

        var summary: String {
            let coverage = surveyed > 0 ? String(format: "%.2f%%", 100 * served / surveyed) : "n/a"
            let counts = Facility.allCases.map { "\($0.rawValue)=\(uses[$0, default: 0])" }.joined(separator: " ")
            return "junctions=\(junctions) connectors=\(connectors) metroTilesWithPass=\(metrosWithPass)" +
                " servedMetres=\(Int(served)) metroMetres=\(Int(surveyed)) served=\(coverage)" +
                " elevated=\(gradeSeparated) crossTown=\(crossTown)" +
                " residentialCourts=\(residentialCourts) freightCourts=\(freightCourts)" +
                " measuredSites=\(measuredSites) streetHotels=\(streetHotels) plantedSites=\(plantedSites)" +
                " inns=\(inns) lowWards=\(lowWards) schoolGates=\(separateSchoolGates) hospitalWalks=\(hospitalWalks)" +
                " inlandTiles=\(inlandTiles) waterTriangles=\(waterTriangles)" +
                " urbanShoreMetres=\(Int(urban)) wildShoreMetres=\(Int(wild)) piers=\(piers) " + counts
        }
    }

    /// Stream a replay command *before* work, including in the event of a trap.
    static func log(_ message: String) {
        FileHandle.standardOutput.write(Data((message + "\n").utf8))
    }

    // Verify against the original terrain function, independently of the planner's
    // own validation. A town, runway or connector must never reshape a shared rim.
    static func checkRim(_ tile: CruiseBake, terrain: WorldGeography) throws {
        let d = tile.directory
        let last = d.side - 1
        let water = Hydrology(seed:UInt32(d.seed),around:tile.column.origin)
        try tile.bytes.withUnsafeBytes { (data: UnsafeRawBufferPointer) in
            func check(_ i: Int, _ j: Int) throws {
                let local = Point(Double(i), Double(j)) * Double(d.step) - CruiseColumn.width / 2
                let world = tile.column.origin + local
                let expected = Float(water.sample(world,ground:terrain.height(world)).bed)
                let offset = d.vertices + ((j * d.side + i) * 7 + 1) * MemoryLayout<Float>.stride
                let actual = data.loadUnaligned(fromByteOffset: offset, as: Float.self)
                if expected != actual { throw Problem("Terrain seam at vertex \(i),\(j)") }
            }
            for i in 0...last {
                try check(0, i)
                try check(last, i)
                try check(i, 0)
                try check(i, last)
            }
        }
    }

    mutating func run(_ sample: Case, assets: Directory?) {
        Self.log("\(assets == nil ? "plan" : "bake")  \(sample.replay)")
        do {
            let p = sample.origin
            let terrain = WorldGeography(seed: sample.seed)
            let atlas = SettlementAtlas(seed: sample.seed, around: p)
            let sites = atlas.towns(around: p)
            let second = SettlementAtlas(seed: sample.seed, around: p + Point(-1, 1))
            guard sites == second.towns(around: p), atlas.center == second.center,
                  atlas.hints == second.hints, atlas.airport == second.airport,
                  atlas.urbanWeight == second.urbanWeight else { throw Problem("Non-repeatable settlement") }
            guard atlas.urbanWeight > 0 ? terrain.height(atlas.center) > 0 :
                    (!atlas.hasAirport && atlas.hints.isEmpty) else { throw Problem("Invalid capital") }
            guard Set(sites.map(\.name)).count == sites.count,
                  Set(sites.map(\.template)).count == sites.count else { throw Problem("Duplicate settlement") }
            for site in sites {
                guard site.population > 0, site.elevation > 0, site.elevation == terrain.height(site.location),
                      EstuaryCruise.index(site.location) == RegionIndex(sample.x, sample.y)
                else { throw Problem("Invalid settlement placement") }
            }
            surveys += 1
            towns += sites.count
            if sites.isEmpty { empty += 1 }
            guard var base = assets else { return }
            base.seed = Int(sample.seed)
            let tile = try CruiseBake(sample.x, row: sample.y, directory: base)
            let check = tile.validation
            guard tile.column.procedural, tile.column.origin == p, tile.directory.seed == base.seed,
                  check.isValid, check.maxRoadGrade <= 0.070001, check.maxRailGrade <= 0.030001
            else { throw Problem("Invalid published tile \(check.failures)") }
            try Self.checkRim(tile, terrain: terrain)
            try features.record(tile)
            accepted += 1
            roadGrade = max(roadGrade, check.maxRoadGrade)
            railGrade = max(railGrade, check.maxRailGrade)
            if !tile.repairs.isEmpty { revised += 1 }
            if !check.warnings.isEmpty { warned += 1 }
            Self.log("  towns=\(tile.column.towns.count) buildings=\(tile.buildings) roads=\(check.roadPieces) rail=\(check.railPieces) repairs=\(tile.repairs) warnings=\(check.warnings)")
        } catch {
            failures += 1
            Self.log("FAIL \(sample.replay)   \(error)")
        }
    }

    static func main() {
        do {
            let options = try Options()
            let url = URL(fileURLWithPath: "Native/Assets/Port.esk")
            let (assets, _) = try Directory.cruiseAssets(url: url, seed: 1)
            var sweep = Self()
            var survey = Draw(state: options.seed)
            var bake = Draw(state: options.seed ^ 0xdf93_a165_d731_149b)
            if let replay = options.replay {
                sweep.run(replay, assets: assets)
            } else {
                log("Batch seed=\(options.seed) plans=\(options.plans) tiles=\(options.tiles) regressions=\(options.regressions)")
                for i in 0..<options.plans { sweep.run(survey.sample(i), assets: nil) }
                if options.regressions {
                    for item in regressions { sweep.run(item, assets: assets) }
                }
                for i in 0..<options.tiles {
                    autoreleasepool { sweep.run(bake.sample(i), assets: assets) }
                }
            }
            if sweep.accepted > 0 { log("Features \(sweep.features.summary)") }
            log("Surveys=\(sweep.surveys) noTowns=\(sweep.empty) towns=\(sweep.towns) accepted=\(sweep.accepted) revised=\(sweep.revised) warned=\(sweep.warned) maxRoadGrade=\(sweep.roadGrade) maxRailGrade=\(sweep.railGrade) failures=\(sweep.failures)")
            if sweep.failures != 0 { exit(1) }
        } catch {
            log("ERROR \(error)")
            exit(2)
        }
    }
}
