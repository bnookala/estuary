import Foundation
import simd

/// Audit the completed, CPU-side tile before allocating its Metal buffer.
/// Failures invalidate the candidate. Warnings identify planning heuristics
/// where a centreline or an address alone cannot prove an intersection.
struct WorldValidation {
    private(set) var failures = [String]()
    private(set) var warnings = [String]()
    private(set) var roadPieces = 0, railPieces = 0
    private(set) var maxRoadGrade = 0.0, maxRailGrade = 0.0
    private(set) var waterSpans = 0
    var isValid: Bool { failures.isEmpty }
    func requireValid() throws {
        guard isValid else { throw WorldError.invalidScene }
    }

    private mutating func fail(_ message: String) {
        if !failures.contains(message) { failures.append(message) }
    }
    static func inspect(_ tile: CruiseColumn, _ map: Landscape, roads: [RoadEdge],
                        addresses: [Address], directory d: Directory, bytes: Data,
                        plots: [BuildingPlan] = []) -> Self {
        var result = Self()
        if tile.procedural && d.streetNetwork?.isValid != true { result.fail("Street graph contract") }
        if let water = d.inlandWater, !water.valid(in:bytes) { result.fail("Invalid inland water mesh") }
        if !RouteContinuity.servesTowns(tile,roads:roads) {
            result.fail("Road network fails to connect its destinations")
        }
        if plots.contains(where:{ !$0.lot.travel.isFinite || !$0.lot.edge.form.tier.frontage }) {
            result.fail("Unserved building lot")
        }
        if !result.disjoint(plots) { result.fail("Overlapping surveyed buildings") }
        for pass in [tile.roadWest,tile.roadEast,tile.northPass,tile.southPass].compactMap({ $0 }) {
            if !roads.contains(where: { simd_distance_squared($0.a,pass)<1e-6 || simd_distance_squared($0.b,pass)<1e-6 }) {
                result.fail("Disconnected road pass")
            }
        }
        if let airport = tile.airport {
            for strip in airport.runways {
                for x in stride(from:strip.start,through:strip.end,by:32) {
                    let ground = map.ground(airport.world(Point(x,strip.z)))
                    if abs(ground-airport.elevation)>0.01 { result.fail("Uneven runway") }
                }
            }
        }
        result.inspectLandUse(roads, addresses, d.publicSpaces + d.facilities.map(\.pad), tile.airport)
        result.inspectRail(tile, map, d)
        result.inspectGeometry(d, bytes, map)
        return result
    }

    /// The detailed town planner can rotate two adjacent grants independently.
    /// Sweep east and test the four separating axes of nearby foundations.
    /// A shared party wall is legal. Overlapping floor plates are not.
    private func disjoint(_ plans: [BuildingPlan]) -> Bool {
        let ordered = plans.sorted { $0.center.x < $1.center.x }
        let radii = ordered.map { hypot($0.width,$0.depth)*0.5 }
        guard let maxRadius = radii.max() else { return true }
        func extent(_ p: BuildingPlan,_ axis: Point) -> Double {
            (abs(simd_dot(p.lot.axis,axis))*p.width + abs(simd_dot(p.lot.inward,axis))*p.depth)*0.5
        }
        for (i,a) in ordered.enumerated() {
            for j in (i+1)..<ordered.count {
                let b = ordered[j], delta = b.center-a.center
                if delta.x > radii[i]+maxRadius { break }
                if abs(delta.y) > radii[i]+radii[j] { continue }
                let axes = [a.lot.axis,a.lot.inward,b.lot.axis,b.lot.inward]
                if axes.allSatisfy({ abs(simd_dot(delta,$0)) < extent(a,$0)+extent(b,$0)-0.001 }) {
                    return false
                }
            }
        }
        return true
    }

    private mutating func inspectRail(_ tile: CruiseColumn, _ map: Landscape, _ d: Directory) {
        for line in d.metroRail?.lines ?? [] {
            for (a,b) in zip(line.nodes,line.nodes.dropFirst()) {
                checkGrade(.railway, run:simd_distance(a.p,b.p), rise:b.y-a.y)
                if tile.airport?.contains(a.p)==true || tile.airport?.contains(b.p)==true {
                    fail("Metro on airfield")
                }
            }
        }
        guard let rail = d.regionalRail, !rail.links.isEmpty else {
            if tile.railWest != nil || tile.railEast != nil {
                fail("Disconnected rail pass")
            }
            return
        }
        guard rail.stops.count == rail.links.count+1 else {
            fail("Regional rail stop count")
            return
        }
        for east in [false,true] {
            let stop = rail.stops[east ? rail.links.count : 0]
            if (stop.role == .boundary) != ((east ? tile.railEast : tile.railWest) != nil) {
                fail("Disconnected rail pass")
            }
            if stop.role == .boundary {
                let pass = RegionalRail.boundary(tile,east:east,map:map)
                if stop.p != pass.p || stop.level != pass.level || stop.axis != pass.axis {
                    fail("Regional rail seam")
                }
            }
        }
        for (i,link) in rail.links.enumerated() {
            let a = rail.stops[i], b = rail.stops[i+1], samples = link.route.samples
            guard samples.count >= 2, let first = samples.first, let last = samples.last,
                  simd_distance(first.point,a.at(a.half)) < 1e-5,
                  simd_distance(last.point,b.at(-b.half)) < 1e-5,
                  abs(first.level-a.level)<1e-5, abs(last.level-b.level)<1e-5 else {
                fail("Disconnected regional rail")
                continue
            }
            for (u,v) in zip(samples,samples.dropFirst()) {
                checkGrade(.railway, run:simd_distance(u.point,v.point), rise:v.level-u.level)
                if tile.airport?.contains(u.point)==true || tile.airport?.contains(v.point)==true {
                    fail("Regional rail on airfield")
                }
                if v.creek && !v.water {
                    waterSpans += 1
                    for t in [0.0,0.5,1.0] {
                        let p = u.point+(v.point-u.point)*t
                        if let stage = map.waterLevel(p), stage>Alignment.sea,
                           blend(u.level,v.level,t)<stage+Alignment.inlandClearance-0.01 {
                            fail("Low inland rail bridge")
                        }
                    }
                }
                // RoutePlanner records open water on the downstream sample.
                if v.water {
                    waterSpans += 1
                    if min(u.level,v.level)<Alignment.deck-1e-6 { fail("Low rail bridge") }
                }
            }
        }
    }

    mutating func inspectLandUse(_ roads:[RoadEdge], _ addresses:[Address],
                                 _ parks:[PublicSpace], _ airport: AirportPlan?) {
        func local(_ p:Point) -> Bool { abs(p.x)<2*CruiseColumn.width && abs(p.y)<2*CruiseColumn.width }
        func cell(_ p:Point) -> RegionIndex { RegionIndex(Int(floor(p.x/70)),Int(floor(p.y/70))) }
        var industry = [RegionIndex:[Point]]()
        var occupied = Set<Point>()
        var duplicates = 0, setbacks = 0, parkConflicts = 0
        for e in roads {
            if !local(e.a) || !local(e.b) { fail("Invalid road coordinates") }
            // The airport distributor terminates exactly on the fence.
            if let airport, airport.contains(e.a,margin:-0.1) || airport.contains(e.b,margin:-0.1) ||
                airport.contains((e.a+e.b)/2,margin:-0.1) {
                fail("Road on airfield")
            }
        }
        for a in addresses {
            guard local(a.point), a.floors > 0 else { fail("Invalid address"); continue }
            if !a.access.frontage { fail("Arterial or highway frontage") }
            if airport?.contains(a.point)==true { fail("Address on airfield") }
            if a.use == .industry { industry[cell(a.point),default:[]].append(a.point) }
            if !occupied.insert(a.point).inserted { duplicates += 1 }
        }
        // Only index industry, then query the nine surrounding 70 m cells.
        // Avoid a quadratic all-homes/all-factories pass on large squares.
        for a in addresses where local(a.point) {
            if !industry.isEmpty && (a.use == .detached || a.use == .row || a.use == .apartment) {
                let c = cell(a.point)
                search: for x in -1...1 {
                    for z in -1...1 {
                        if industry[c &+ RegionIndex(x,z)]?.contains(where:{
                            simd_distance_squared($0,a.point)<70*70
                        }) == true {
                            setbacks += 1
                            break search
                        }
                    }
                }
            }
            for park in parks where park.town == a.site {
                let q = a.point-park.center
                if abs(simd_dot(park.axis,q))<park.width/2 && abs(simd_dot(park.normal,q))<park.depth/2 {
                    parkConflicts += 1
                    break
                }
            }
        }
        if duplicates > 0 { fail("Coincident addresses: \(duplicates)") }
        if setbacks > 0 { warnings.append("Homes within 70 m of industry: \(setbacks)") }
        if parkConflicts > 0 { fail("Addresses inside park bounds: \(parkConflicts)") }
    }

    mutating func checkGrade(_ mode:Alignment, run:Double, rise:Double) {
        guard run.isFinite, run>0, rise.isFinite else { fail("Invalid alignment"); return }
        let grade = abs(rise)/run
        if mode == .railway { maxRailGrade = max(maxRailGrade,grade) }
        else { maxRoadGrade = max(maxRoadGrade,grade) }
        // One tenth of a millimetre allows for quantization of the GPU data.
        if abs(rise) > mode.grade*run+0.0001 { fail(mode == .railway ? "Rail grade" : "Road grade") }
    }

    /// A low ramp may reach the water before its midpoint. Clip the road
    /// centreline to the portion below deck clearance, then test every edge
    /// of the rendered height mesh it crosses. Between edges the surface is
    /// planar, so these samples include its lowest point.
    static func lowRoad(_ a: Point, _ b: Point, start: Double, end: Double,
                        step: Double, ground: (Point) -> Double) -> Bool {
        let limit = Alignment.deck-0.01
        guard min(start,end)<limit else { return false }
        var u = a, v = b
        if max(start,end)>=limit {
            let cut = a+(b-a)*((limit-start)/(end-start))
            if end>start { v = cut } else { u = cut }
        }
        if ground(u)<Alignment.sea || ground(v)<Alignment.sea { return true }
        func crosses(_ x: Double, _ y: Double) -> Bool {
            var edge = (floor(min(x,y)/step)+1)*step
            while edge<max(x,y) {
                let p = u+(v-u)*((edge-x)/(y-x))
                if ground(p)<Alignment.sea { return true }
                edge += step
            }
            return false
        }
        return crosses(u.x,v.x) || crosses(u.y,v.y) || crosses(u.x+u.y,v.x+v.y)
    }

    /// A fully submerged square draws only the sea plane. Its empty
    /// index slice can legally begin at the end of the byte buffer.
    static func terrainIndicesFit(offset:Int, count:Int, patches:[Directory.Patch], length:Int) -> Bool {
        guard offset>=0, offset%256==0, offset<=length, count>=0,
              count<=(length-offset)/4 else { return false }
        if count==0 { return patches.isEmpty }
        return !patches.isEmpty && patches.allSatisfy {
            $0.start>=0 && $0.len>0 && $0.start<=count-$0.len
        }
    }

    // Unlike the main scene, mesh definitions, tour and land are in a
    // separate shared buffer. Validate only tile-local slices here.
    private mutating func inspectGeometry(_ d:Directory, _ bytes:Data, _ map:Landscape) {
        func fits(_ offset:Int, _ count:Int, _ stride:Int) -> Bool {
            offset >= 0 && offset % 256 == 0 && offset < bytes.count &&
                count > 0 && count <= (bytes.count-offset)/stride
        }
        guard d.bytes==bytes.count, (2...8192).contains(d.side), d.vertexCount==d.side*d.side,
              d.step.isFinite, d.step>=1,
              fits(d.vertices,d.vertexCount,28),
              Self.terrainIndicesFit(offset:d.indices,count:d.indexCount,patches:d.patches,length:bytes.count),
              d.draws.allSatisfy({ fits($0.offset,$0.count,64) && $0.x.isFinite && $0.z.isFinite &&
                  (0...3).contains($0.level) && d.meshes[$0.mesh] != nil }),
              d.tracks.allSatisfy({ fits($0.offset,$0.count,16) && $0.period>0 && $0.period.isFinite &&
                  ($0.departure?.isFinite ?? true) &&
                  $0.w.isFinite && $0.h.isFinite && $0.d.isFinite && d.meshes[$0.mesh] != nil })
        else { fail("Invalid tile buffer layout"); return }
        var approaches = 0, lowRoads = 0
        bytes.withUnsafeBytes { (raw:UnsafeRawBufferPointer) in
            guard let base = raw.baseAddress else { fail("Missing tile data"); return }
            let vertices = base.advanced(by:d.vertices).assumingMemoryBound(to:Float.self)
            guard Self.allFinite(vertices,count:d.vertexCount*7) else { fail("Nonfinite terrain"); return }
            let indices = base.advanced(by:d.indices).assumingMemoryBound(to:UInt32.self)
            for i in 0..<d.indexCount where indices[i]>=UInt32(d.vertexCount) {
                fail("Terrain index out of bounds")
                return
            }
            for t in d.tracks {
                let path = base.advanced(by:t.offset).assumingMemoryBound(to:Float.self)
                if !Self.allFinite(path,count:t.count*4) { fail("Nonfinite motion track") }
            }
            for batch in d.draws {
                let f = base.advanced(by:batch.offset).assumingMemoryBound(to:Float.self)
                guard Self.allFinite(f,count:batch.count*16) else { fail("Nonfinite transform"); continue }
                let building = batch.skyline != nil && batch.mesh != "surface" && batch.mesh != "crown"
                if !building && batch.mesh != "surface" && batch.mesh != "block" { continue }
                for k in stride(from:0,to:batch.count*16,by:16) {
                    let kind = f[k+7]
                    if kind==5 || kind==7 || (28...33).contains(kind) || kind==42 || kind==43 || kind==59 || kind==60 || kind==64 {
                        // UrbanFabric extends the surface by 65 cm at each
                        // end to hide raster cracks at intersections.
                        let run = Double(f[k+6])-(kind==42 || kind==43 ? 1.3:0)
                        let rise = Double(f[k+14])
                        if kind==7 { railPieces += 1 } else { roadPieces += 1 }
                        // The circulating lane takes every heading on
                        // the plate. Check its steepest tangent.
                        let height = kind==64 ? hypot(rise,Double(f[k+15])):rise
                        checkGrade(kind==7 ? .railway:.road,run:run,rise:height)
                        if kind != 7 {
                            let p = Point(Double(f[k]),Double(f[k+2]))
                            guard max(abs(p.x),abs(p.y),run)<CruiseColumn.width else {
                                fail("Road outside survey")
                                continue
                            }
                            if map.isWet(p) { waterSpans += 1 }
                            let start = Double(f[k+1])
                            if start+min(0,rise)<Alignment.deck-0.01 {
                                let yaw = Double(f[k+3])
                                let half = Point(-sin(yaw),cos(yaw))*(Double(f[k+6])/2)
                                if Self.lowRoad(p-half,p+half,start:start,end:start+rise,
                                                step:Double(d.step),ground:map.apronHeight) { lowRoads += 1 }
                            }
                        }
                    } else if building, let airport = map.airport,
                              kind==2 || kind==3 || kind==12 || kind==13 || kind==19 || kind==40 || kind==41 {
                        let q = simd_abs(airport.local(Point(Double(f[k]),Double(f[k+2]))))
                        if q.x<airport.halfSize.x && q.y<airport.halfSize.y { fail("Urban building on airfield") }
                        if q.y<1220 && q.x<7100 {
                            let limit = airport.elevation+11+max(0,q.x-2310)*0.028
                            if Double(f[k+1]+f[k+5])>limit+0.1 { approaches += 1 }
                        }
                    }
                }
            }
        }
        if approaches>0 { fail("Urban masses above approach envelope: \(approaches)") }
        if lowRoads>0 { fail("Low road spans over submerged terrain: \(lowRoads)") }
    }

    static func allFinite(_ f:UnsafePointer<Float>, count:Int) -> Bool {
        // Strip the sign bit and reduce as integers so NaNs cannot be
        // silently discarded by a floating-point maximum.
        var largest = SIMD4<UInt32>.zero
        let end = count & ~3
        for i in stride(from:0,to:end,by:4) {
            let bits = UnsafeRawPointer(f+i).loadUnaligned(as:SIMD4<UInt32>.self)
            largest = simd_max(largest,bits & 0x7fff_ffff)
        }
        if largest.max() >= 0x7f80_0000 { return false }
        for i in end..<count where !f[i].isFinite { return false }
        return true
    }
}
