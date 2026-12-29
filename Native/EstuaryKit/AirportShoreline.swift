import Foundation
import simd

extension AirportReclamation {
    /// Prefer transverse strips on the west when the east end faces
    /// shallows. A shelf open to the east can take a long outer spit.
    var layout: AirportPlan.CrossingLayout {
        if coastBias > 0.6 { return .offset }
        if coastBias > 0.08 { return .grid }
        if coastBias < -0.72 { return .diagonal }
        return .parallel
    }
}

extension AirportPlan.CrossingLayout {
    /// Offshore thresholds have their own stations. The terminal collector
    /// stays fixed so all the large terminal families can share each plan.
    var islandStrips: [AirportPlan.Runway] {
        var result = strips
        func long(_ i: Int, _ west: Double, _ east: Double, _ z: Double) {
            result[i] = .init(x:(west+east)/2,z:z,length:east-west,width:result[i].width,
                              suffix:result[i].suffix,exits:6)
        }
        func extend(_ i: Int, by extra: Double) {
            let r = result[i], p = r.point(r.x + extra/2)
            result[i] = .init(x:p.x,z:p.y,length:r.length+extra,width:r.width,
                              suffix:r.suffix,exits:r.exits,angle:r.angle)
        }
        switch self {
        case .parallel:
            long(0,-2250,1980,-2350)
        case .grid:
            long(0,-2080,2400,-1600)
            long(1,-2050,2160,-1230)
            extend(2,by:600)
            extend(3,by:540)
        case .offset:
            extend(2,by:750)
            extend(3,by:360)
        case .diagonal:
            long(0,-2030,2340,-2130)
            extend(2,by:650)
        }
        return result
    }
}

/// Clockwise survey stations in the airport's X,Z frame. Every breakwater
/// encloses a separate dry polygon. Passage through a channel is modelled
/// by decks, never by filling the water underneath them.
struct AirportShoreline {
    static let taxiways: [Double] = [-810,0,820,1160]
    static let northBank = -1960.0, southBank = -1270.0
    static let service = 1227.0, dock = 2050.0
    let contours: [[Point]]
    var crossings: [(x: Double, width: Double, start: Double, end: Double)] {
        guard contours.count > 1 else { return [] }
        return Self.taxiways.map { ($0,63,Self.northBank,Self.southBank) }
            + [(Self.service,12,Self.northBank,Self.southBank)]
    }

    init(project: AirportReclamation, layout: AirportPlan.CrossingLayout) {
        let strips = layout.islandStrips
        let outer = strips[0], inner = strips[1]
        let bias = project.coastBias
        var land = [[Point]](), bank = [Point]()
        func add(_ x: Double, _ z: Double) { bank.append(Point(x,z)) }
        switch layout {
        case .parallel:
            // Detached strip with a through channel and tapered abutments.
            let a = outer.start-310, b = outer.end+310, z = outer.z
            add(a,z-90); add(a+90,z-190); add(a+260,z-220)
            add(b-330,z-220); add(b-95,z-190); add(b,z-100)
            add(b,z+155); add(b-90,z+245); add(1690+bias*140,z+245)
            add(1490,Self.northBank); add(-1160,Self.northBank)
            add(-1390+bias*120,z+250); add(a+150,z+250); add(a,z+130)
            land.append(bank)
            bank = []
            add(inner.start-320,inner.z-85); add(inner.start-180,inner.z-205)
            add(-1500,inner.z-205); add(-1270,Self.southBank)
            add(1460,Self.southBank); add(1650,inner.z-220)
            add(inner.end+180,inner.z-220); add(inner.end+340,inner.z-55)
            add(inner.end+340,-810); add(2100,-720)
        case .grid:
            // Paired headlands meet at the runway crossings. The harbour
            // reaches back beneath the eastern thresholds.
            let a = strips[2], b = strips[3]
            let north = a.point(a.end).y-295, tip = outer.end+305
            add(a.x-205,north+100); add(a.x-110,north); add(b.x+110,north)
            add(b.x+315,b.point(b.end).y-190); add(b.x+315,outer.z-390)
            add(-870+bias*140,outer.z-205); add(tip-220,outer.z-205)
            add(tip-50,outer.z-155); add(tip,outer.z-50)
            add(tip,inner.z+110); add(tip-175,inner.z+285)
            add(1560+bias*170,inner.z+285); add(1370,-850); add(1440,-740)
            add(2130,-740)
        case .offset:
            // Two unequal extensions with a tidal inlet between them.
            let a = strips[2], b = strips[3]
            for r in [a,b] {
                let head = r.point(r.end).y-300
                add(r.x-195,head+160); add(r.x-125,head+40)
                add(r.x-30,head); add(r.x+160,head)
                add(r.x+268,head+65); add(r.x+300,head+190)
                add(r.x+300,outer.z-275)
                if r.x == a.x {
                    add(r.x+380,outer.z-172); add(b.x-280,outer.z-172)
                    add(b.x-195,outer.z-260)
                }
            }
            add(-990,outer.z-205); add(outer.end+95,outer.z-205)
            add(outer.end+305,outer.z-50); add(outer.end+305,outer.z+125)
            add(outer.end+190,outer.z+280); add(1960,outer.z+280)
            add(1890,-915); add(2000,-735); add(2190,-735)
        case .diagonal:
            // An oblique crosswind strip braces the root of a long spit.
            let r = strips[2], apex = r.point(r.end+285)
            add(outer.start-280,outer.z-80); add(outer.start-145,outer.z-210)
            add(apex.x-315,outer.z-210); add(apex.x-185,apex.y)
            add(apex.x+185,apex.y); add(apex.x+355,outer.z-210)
            add(outer.end+130,outer.z-210); add(outer.end+310,outer.z-80)
            add(outer.end+310,outer.z+145); add(outer.end+145,outer.z+295)
            add(1540+bias*130,outer.z+295); add(1300,-1690)
            add(1300,-1310); add(1540,-1120); add(1640,-1040)
            add(1640,-850); add(1780,-735); add(2150,-735)
        }
        // The rescue apron, fuel farm and freight sheds have independent
        // quay lines. Skew the exposed shoulders with the surveyed coast.
        add(2440,-635); add(2550,-455); add(2670-bias*60,-95)
        add(2670-bias*60,245+bias*105); add(2565,470)
        add(2565,820); add(2510,1410); add(2440,1745)
        add(2320,1830+bias*44); add(1660,1830+bias*44)
        add(1550,1610); add(1475,1610); add(1270,1800)
        add(1060,1860); add(950,2005); add(310+bias*150,2005)
        add(110,2100); add(-110,2100); add(-340,Self.dock)
        add(-1100,Self.dock)
        switch layout {
        case .parallel:
            add(-1360,1950); add(-1950,1950); add(-2210,2040)
            add(-2620,2040); add(-2730,1870); add(-2730,655)
            add(-2600,460); add(-2695,-115); add(-2510,-305)
            add(-2180,-305); add(-2110,-540); add(inner.start-320,-770)
        case .grid:
            add(-1180,1530); add(-1500,1485); add(-1690,1200)
            add(-1930,1100); add(-1990,945); add(-1990,-740+bias*130)
            add(-2340,-955); add(-2420,-1190); add(-2420,-1620)
            add(-2270,-1810); add(-1985,-1900)
        case .offset:
            add(-1340,1870); add(-1595,1805); add(-1710,1470)
            add(-1870,1300); add(-2320,1300); add(-2515,1125)
        case .diagonal:
            add(-1210,1690); add(-1210,660); add(-1380,440)
            add(-1850,600+bias*75); add(-2220,480); add(-2300,280)
            add(-2180,-430); add(-2410,-705); add(-2410,-1010)
            add(-2200,-1160); add(-1930,-1160); add(-1720,-1630)
            add(-1790,-1815); add(-2170,-1815); add(outer.start-280,-1970)
        }
        land.append(bank)
        contours = land
    }

    /// Signed metres to the nearest wall. Negative on fill.
    func signedDistance(_ p: Point) -> Double {
        var distance = Double.infinity, inside = false
        for bank in contours {
            var a = bank.last!
            for b in bank {
                let u = b-a, v = p-a
                let t = max(0,min(1,simd_dot(u,v)/simd_length_squared(u)))
                distance = min(distance,simd_length_squared(v-u*t))
                if (a.y > p.y) != (b.y > p.y), v.x < u.x*v.y/u.y { inside.toggle() }
                a = b
            }
        }
        return inside ? -sqrt(distance) : sqrt(distance)
    }
}

extension AirportPlan {
    /// Two halves of a unit square. These stay instanced even when the
    /// airport is a shuffled composition in the model viewer.
    static func installShoreMeshes(to bytes: inout Data, directory d: inout Directory) {
        for side: Float in [-1,1] {
            let name = side < 0 ? "shoreLeft" : "shoreRight"
            guard d.meshes[name] == nil else { continue }
            let x = side/2
            var vertices: [Float] = [x,0,-0.5,0,1,0,0]
            let corner: [Float] = [x,0,0.5,0,1,0,0]
            let end: [Float] = [-x,0,-0.5,0,1,0,0]
            vertices += side < 0 ? corner+end : end+corner
            d.meshes[name] = .init(offset:bytes.store(vertices),count:3)
        }
    }
}

extension Airfield {
    /// Split a concave polygon into horizontal trapezoids. Drop an altitude
    /// to each triangle's longest edge for an exact pair of mesh instances.
    func reclaim(_ polygon: [Point]) {
        func triangle(_ p: Point, _ q: Point, _ r: Point) {
            let pq = simd_distance_squared(p,q), qr = simd_distance_squared(q,r)
            let rp = simd_distance_squared(r,p)
            var (a,b,c) = (p,q,r)
            if qr > pq && qr >= rp { (a,b,c) = (q,r,p) }
            else if rp > pq { (a,b,c) = (r,p,q) }
            let u = simd_normalize(b-a), n = Point(-u.y,u.x)
            let depth = simd_dot(c-a,n)
            guard depth > 0.001 else { return }
            let foot = c - n*depth
            for (end,mesh) in [(a,"shoreRight"),(b,"shoreLeft")] {
                let width = simd_distance(foot,end)
                if width > 0.001 {
                    part(mesh,(end+c)/2,0,width,1,depth,0x879655,atan2(u.y,u.x),4)
                }
            }
        }
        let levels = Set(polygon.map { $0.y }).sorted()
        for (low,high) in zip(levels,levels.dropFirst()) {
            var edges = [(Double,Double)]()
            var a = polygon.last!
            for b in polygon {
                if (a.y >= high) != (b.y >= high) {
                    let dx = (b.x-a.x)/(b.y-a.y)
                    edges.append((a.x+(low-a.y)*dx,a.x+(high-a.y)*dx))
                }
                a = b
            }
            edges.sort { $0.0+$0.1 < $1.0+$1.1 }
            for j in stride(from:0,to:edges.count,by:2) {
                let left = edges[j], right = edges[j+1]
                let a = Point(left.0,low), c = Point(right.1,high)
                triangle(a,Point(right.0,low),c)
                triangle(a,c,Point(left.1,high))
            }
        }
    }
}
