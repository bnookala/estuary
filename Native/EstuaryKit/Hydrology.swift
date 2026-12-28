import Foundation
import simd

/// Bounded, tile-independent priority flood on the pre-development elevation model.
/// Each globally anchored half-overlapping 32 km window drains at its perimeter.
/// An artificial outlet can only *lower* a spill level, so keep the highest head
/// from all covering windows. This retains closed basins crossing a window edge.
/// One tile includes every window and upstream cell needed by its 18 km apron.
struct Hydrology {
    enum Kind: Equatable { case dry, river, lake, ocean, estuary }
    struct Sample: Equatable {
        let bed: Double
        let surface, stage: Double?
        let kind: Kind
        let flow, bank: Double
        let oceanic: Bool
    }

    private static let pitch = 512.0
    private static let side = 193
    private let origin: Point
    private let cells: [Cell]
    // Each reach is visible in nine bins. Store its 80 bytes once and
    // preserve registration order within each bin, including distance ties.
    private let reaches: [Reach]
    private let channels: [[UInt32]]
    private struct Cell {
        var ground = 0.0, head = 0.0, moisture = 0.0
        var flow = 0.0, receiver = -1, marine = false
    }
    private struct Reach {
        let start, delta: Point
        let inverse, level, rise, width, widening, flow: Double
    }

    /// Minimax elevation paths, with a sub-millimetre drop to order flats.
    /// The heap uses index order to break ties deterministically.
    static func fill(_ ground: [Double], side: Int) -> [Double] {
        let n = side
        precondition(n >= 3 && ground.count == n*n)
        var head = [Double](repeating:.infinity,count:ground.count)
        var heap = [Int]()
        heap.reserveCapacity(ground.count/3)
        func before(_ i:Int,_ j:Int) -> Bool { head[i] < head[j] || (head[i] == head[j] && i < j) }
        func push(_ i:Int,_ h:Double) {
            head[i] = h
            var k = heap.count
            heap.append(i)
            while k>0 {
                let parent = (k-1)/2
                if !before(i,heap[parent]) { break }
                heap[k] = heap[parent]
                k = parent
            }
            heap[k] = i
        }
        for i in ground.indices {
            if i < n || i >= n*(n-1) || i%n == 0 || i%n == n-1 || ground[i] <= Alignment.sea {
                push(i,max(Alignment.sea,ground[i]))
            }
        }
        while let i = heap.first {
            let tail = heap.removeLast()
            if !heap.isEmpty {
                var k = 0
                while 2*k+1 < heap.count {
                    var child = 2*k+1
                    if child+1 < heap.count && before(heap[child+1],heap[child]) { child += 1 }
                    if !before(heap[child],tail) { break }
                    heap[k] = heap[child]
                    k = child
                }
                heap[k] = tail
            }
            let x = i%n, y = i/n
            for j in max(1,y-1)...min(n-2,y+1) {
                for k in max(1,x-1)...min(n-2,x+1) {
                    let b = j*n+k
                    if head[b] == .infinity { push(b,max(ground[b],head[i]+0.000001)) }
                }
            }
        }
        return head
    }

    /// Map the channel centreline around a graded site, while leaving
    /// the watershed and its inlet/outlet elevations untouched. A rounded
    /// superellipse clears the corners without a rectangular canal.
    struct Embankment {
        let center, radius: Point
        let yaw: Double
        func divert(_ p: Point) -> Point {
            let delta = p-center
            if max(abs(delta.x),abs(delta.y))>simd_length(radius)*1.2 { return p }
            let axis = Point(cos(yaw),sin(yaw)), normal = Point(-axis.y,axis.x)
            let local = Point(simd_dot(delta,axis),simd_dot(delta,normal))/radius
            let q = local*local
            let r = sqrt(sqrt(simd_dot(q,q)))
            if r>=1.19 { return p }
            if r<0.000001 { return center+axis*radius.x }
            let theta = atan2(local.y,local.x)
            let toe = 1+0.041*sin(5*theta+0.3)+0.024*sin(9*theta)
            let out = max(toe,r)+0.069*fade(0.3,1.19,r)*fade(1.19,0.9,r)
            return center+delta*(out/r)
        }
    }

    init(seed: UInt32, around: Point, embankments:[Embankment] = []) {
        let n = Self.side, pitch = Self.pitch
        let origin = Point(floor(around.x/32768+0.5),floor(around.y/32768+0.5))*32768
        self.origin = origin
        let terrain = WorldGeography(seed:seed)
        var cells = [Cell](repeating:Cell(),count:n*n)
        func point(_ i:Int) -> Point { Point(Double(i%n-96),Double(i/n-96))*pitch+origin }
        var marine = [Int]()
        for i in cells.indices {
            let s = terrain.sample(point(i))
            cells[i].ground = s.level
            cells[i].head = max(Alignment.sea,s.level)
            cells[i].moisture = s.moisture
        }
        // Require a broad, drowned shelf before spreading salt water into
        // a bay or river mouth. One deep cell inside a small closed lake
        // is insufficient. 24 propagation steps + 4 shelf cells fit inside
        // the halo even when the tile is loaded independently.
        for i in cells.indices where cells[i].ground < -26 {
            let x = i%n, y = i/n
            if min(x,y,n-1-x,n-1-y)<4 { continue }
            var deep = 0
            for dy in stride(from:-4,through:4,by:2) {
                for dx in stride(from:-4,through:4,by:2) where cells[i+dy*n+dx].ground < -26 {
                    deep += 1
                }
            }
            if deep>=19 {
                cells[i].marine = true
                marine.append(i)
            }
        }
        let offsets = [-n-1,-n,1-n,-1,1,n-1,n,n+1]
        var cursor = 0
        for _ in 0..<24 {
            let stop = marine.count
            if cursor == stop { break }
            while cursor < stop {
                let i = marine[cursor]
                cursor += 1
                if i<n || i>=n*(n-1) || i%n==0 || i%n==n-1 { continue }
                for d in offsets where !cells[i+d].marine && cells[i+d].ground <= Alignment.sea {
                    cells[i+d].marine = true
                    marine.append(i+d)
                }
            }
        }
        var window = [Double](repeating:0,count:65*65)
        for y in stride(from:0,through:128,by:32) {
            for x in stride(from:0,through:128,by:32) {
                for j in 0...64 {
                    let row = (y+j)*n+x
                    for k in 0...64 { window[j*65+k] = cells[row+k].ground }
                }
                let head = Self.fill(window,side:65)
                for j in 1..<64 {
                    let row = (y+j)*n+x
                    for k in 1..<64 { cells[row+k].head = max(cells[row+k].head,head[j*65+k]) }
                }
            }
        }

        // Route to the steepest downslope neighbour of each filled cell.
        // Use a finite 22-step contributing area (11–16 km along the
        // valley), so no neighbour fetches or mutable global cache are needed.
        var sources = [Int]()
        let km2 = pitch*pitch*0.000001
        for j in 32...160 {
            for k in 32...160 {
                let i = j*n+k
                if cells[i].ground <= Alignment.sea { continue }
                var best = 0.0
                for d in offsets {
                    let diagonal = abs(d) != 1 && abs(d) != n
                    let drop = (cells[i].head-cells[i+d].head)*(diagonal ? 0.7071067811865475:1)
                    if drop > best {
                        best = drop
                        cells[i].receiver = i+d
                    }
                }
                sources.append(i)
                cells[i].flow = km2
            }
        }
        var pulse = cells.map { $0.flow }
        var next = [Double](repeating:0,count:n*n)
        for _ in 0..<22 {
            for i in sources where pulse[i]>0 {
                let b = cells[i].receiver
                if b<0 { continue }
                next[b] += pulse[i]
                cells[b].flow += pulse[i]
            }
            swap(&pulse,&next)
            for i in sources { next[i] = 0 }
        }

        var reaches = [Reach]()
        var channels = [[UInt32]](repeating:[],count:n*n)
        func width(_ i:Int) -> Double {
            let discharge = cells[i].flow*(0.28+cells[i].moisture)
            return min(155,23+sqrt(discharge)*6.5)
        }
        // A D8 receiver is a drainage decision, not the geometry of
        // the river. Relax the main stem through the confluence, then
        // let tributaries meet that same point. Warping the resulting
        // curve in world space avoids both octagonal corners and a
        // repeating scallop at every 512 m survey station.
        var feeder = [Int](repeating:-1,count:n*n)
        for i in sources {
            let b = cells[i].receiver
            if b>=0 && (feeder[b]<0 || cells[feeder[b]].flow<cells[i].flow) { feeder[b] = i }
        }
        // A catchment threshold identifies a perennial reach, not the
        // spring itself. Trace its dominant feeder up to four cells higher.
        // Width belongs to the shared node, so a confluence has one throat
        // regardless of the order in which its reaches are emitted.
        var radii = [Double](repeating:-1,count:n*n)
        func perennial(_ i:Int) -> Bool {
            cells[i].flow*(0.28+cells[i].moisture)>8.5
        }
        for i in sources where perennial(i) {
            let w = width(i)
            radii[i] = max(radii[i],w)
            var head = i
            for step in 1...4 {
                let a = feeder[head]
                if a<0 || perennial(a) { break }
                let taper = feeder[a]<0 ? 0 : fade(4,0.5,Double(step))
                radii[a] = max(radii[a],min(w,width(a))*taper)
                head = a
            }
            // A short drop in humidity or the bounded accumulation window
            // must not sever the lower stem. Overlap upstream extensions,
            // tapering only if this channel truly dissipates inland.
            var tail = i
            for step in 1...3 {
                let b = cells[tail].receiver
                if b<0 { break }
                // A receiver on the sea plane is not in the list of land
                // sources. Its discharge can itself exceed the threshold.
                if cells[b].receiver<0 {
                    radii[b] = max(radii[b],w)
                    break
                }
                if perennial(b) { break }
                radii[b] = max(radii[b],w*fade(3,0,Double(step)))
                tail = b
            }
        }
        var centers = cells.indices.map(point)
        for _ in 0..<2 {
            var next = centers
            for i in sources {
                let a = feeder[i], b = cells[i].receiver
                if a<0 || b<0 { continue }
                next[i] = centers[i]*0.5+(centers[a]+centers[b])*0.25
            }
            centers = next
        }
        let noise = RegionalRelief(seed:seed)
        func meander(_ p:Point) -> Point {
            let x = p.x/1150, z = p.y/1150
            let u = noise.noise(x,z)*295+noise.noise(x*2.68,z*2.68)*78
            let v = noise.noise(z-131,x+753)*295+noise.noise(z*2.68+39,x*2.68)*78
            return p+Point(u,v)
        }
        func divert(_ p: Point) -> Point {
            var result = p
            for pad in embankments { result = pad.divert(result) }
            return result
        }
        func register(_ a: Point,_ b: Point,_ level:Double,_ rise:Double,
                      _ width:Double,_ widening:Double,_ flow:Double,_ depth:Int = 0) {
            let delta = b-a
            let length2 = simd_length_squared(delta)
            guard length2>1e-10 else { return }
            // After a diversion, antipodal samples can be on opposite
            // sides of an apron. Follow its rim, never chord through it.
            if length2>220*220 && depth<7 {
                let mid = divert((a+b)/2)
                register(a,mid,level,rise/2,width,widening/2,flow,depth+1)
                register(mid,b,level+rise/2,rise/2,width+widening/2,widening/2,flow,depth+1)
                return
            }
            let reach = Reach(start:a,delta:delta,inverse:1/length2,
                              level:level,rise:rise,width:width,widening:widening,flow:flow)
            // At most 193² sources × four segments × 2^7 subdivisions.
            let id = UInt32(reaches.count)
            reaches.append(reach)
            let mid = a+delta/2-origin
            let col = Int((mid.x/pitch).rounded())+96
            let row = Int((mid.y/pitch).rounded())+96
            for j in row-1...row+1 {
                for k in col-1...col+1 { channels[j*n+k].append(id) }
            }
        }
        for i in sources where radii[i]>=0 {
            let b = cells[i].receiver
            if b<0 || radii[b]<0 { continue }
            let a = centers[i], end = centers[b], v = end-a
            let incoming = feeder[i], outgoing = cells[b].receiver
            let m0 = incoming<0 ? v:(end-centers[incoming])*0.5
            let m1 = outgoing<0 ? v:(centers[outgoing]-a)*0.5
            let w = radii[i], widthDelta = radii[b]-w
            let level = cells[i].head, rise = cells[b].head-level
            var previous = divert(meander(a))
            for t in 1...4 {
                let fraction = Double(t)/4
                let u = 1-fraction
                let stem = a+v*(fraction*fraction*(1+2*u))
                let handle = (m0*u-m1*fraction)*(fraction*u)
                let next = divert(meander(t==4 ? end : stem+handle))
                let f = fraction-0.25
                register(previous,next,level+rise*f,rise/4,w+widthDelta*f,widthDelta/4,cells[i].flow)
                previous = next
            }
        }
        self.cells = cells
        self.channels = channels
        self.reaches = reaches
    }

    /// Inspect the nearest DEM node independently of sub-cell channel carving.
    func drainage(at world: Point) -> (level: Double, area: Double, downstream: Point?) {
        let q = (world-origin)/Self.pitch
        let n = Self.side
        let x = min(191,max(1,Int(floor(q.x+0.5))+96))
        let y = min(191,max(1,Int(floor(q.y+0.5))+96))
        let cell = cells[y*n+x], b = cell.receiver
        let receiver = b<0 ? nil : origin+Point(Double(b%n-96),Double(b/n-96))*Self.pitch
        return (cell.head,cell.flow,receiver)
    }

    /// Survey the approach roads and the blocks between them before
    /// grading. Keep every probe on the same 900 m ring so a diagonal
    /// bank has the same clearance as an east–west one.
    private static let settlementProbes: [Point] = {
        let r = 900.0, d = r / sqrt(2.0)
        return [.zero, Point(r,0),Point(-r,0),Point(0,r),Point(0,-r),
                Point(d,d),Point(d,-d),Point(-d,d),Point(-d,-d)]
    }()

    func canSettle(_ p: Point,world:WorldGeography) -> Bool {
        for offset in Self.settlementProbes {
            let q = p+offset
            let h = world.height(q)
            let water = sample(q,ground:h)
            if water.kind == .lake, let stage = water.surface,
               stage-h > (offset == .zero ? 0:4) { return false }
        }
        return true
    }

    func sample(_ world: Point, ground: Double) -> Sample {
        let q = (world-origin)/Self.pitch
        let n = Self.side
        let x = min(191,max(1,Int(floor(q.x+0.5))+96)), y = min(191,max(1,Int(floor(q.y+0.5))+96))
        let i = y*n+x
        var ocean = false
        var lake: Double?
        var coverage = 0.0
        for j in y-1...y+1 {
            for k in x-1...x+1 {
                let b = cells[j*n+k]
                let dx = q.x-Double(k-96), dy = q.y-Double(j-96)
                let distance2 = dx*dx+dy*dy
                if b.marine && distance2 < 1.55 { ocean = true }
                if b.head <= Alignment.sea || b.head-b.ground < 8.5 || distance2 > 1.58 { continue }
                let strength = fade(1.58,0.48,distance2)
                if strength>coverage {
                    coverage = strength
                    lake = (b.head*1000).rounded()/1000 - 7.5
                }
            }
        }
        var bed = ground, stage = Alignment.sea, bank = 0.0
        var kind: Kind = ocean ? .ocean:.lake
        if let lake {
            // Retain a constant 7.5 m allowance below the coarse spill
            // for sub-grid saddles. Pool surfaces stay horizontal.
            if coverage > 0.3 && lake>stage { stage = lake; kind = .lake }
            bank = fade(4,0,abs(lake-ground))*coverage
        }
        var flow = 0.0
        var proximity = Double.infinity
        var riverLevel = 0.0, riverWidth = 0.0
        for id in channels[i] {
            let reach = reaches[Int(id)]
            let v = world-reach.start
            let f = min(1,max(0,simd_dot(v,reach.delta)*reach.inverse))
            let distance = simd_length(v-reach.delta*f)
            let width = reach.width+reach.widening*f
            // A 64 m terrain triangle has a 90.51 m diagonal. Cover at
            // least one of its endpoints wherever the stream crosses it.
            // For narrower springs signed depth fades toward the source.
            let border = distance-max(46,width)
            if border > 230 || border >= proximity { continue }
            proximity = border
            flow = reach.flow
            bank = max(bank,fade(145,0,border))
            riverLevel = reach.level+reach.rise*f
            riverWidth = width
        }
        // Continue the path beneath lakes, retaining the horizontal pool
        // at the inlet and outlet rather than stamping a river on top.
        if flow > 0 && ground > Alignment.sea && ground >= stage {
            let taper = min(1,riverWidth/46)
            let depth = (0.95+riverWidth*0.026)*fade(0,-max(46,riverWidth),proximity)*taper
            let channel = riverLevel-depth+max(0,proximity)*0.052
            // A smoothed bend can clip a spur above the coarse spill level.
            // Capping incision at a fixed depth leaves a dry plug there.
            // Widen the shoulders of deep gorges and keep the surveyed
            // watercourse below grade throughout, even on the outer bend.
            let shoulder = 121 + 109*fade(22,128,ground-channel)
            bed = min(ground,blend(ground,channel,fade(shoulder,0,proximity)))
            // A coarse segment can cross an incised terrace. Keep the
            // surface within the banks, avoiding perched water walls.
            let stageLimit = bed+min(3.8,-proximity*0.083)*(proximity<0 ? taper:1)
            let h = min(riverLevel,stageLimit)
            if h > stage {
                stage = h
                kind = ocean && h < 1 ? .estuary:.river
            }
        }
        let wet = bed<stage
        return Sample(bed:bed,surface:wet ? stage:nil,stage:stage,kind:wet ? kind:.dry,
                      flow:flow,bank:bank,oceanic:ocean && ground<8 && (!wet || kind != .lake))
    }
}
