import Foundation
import simd

/// Offline diagnostic for the metropolitan layer only. Compile with the
/// exact EstuaryKit source under test. The application never links this file.
@main struct Measure {
    static let pitch = 5.0, radius = 10000.0, side = 4000
    static func main() throws {
        let data = try Data(contentsOf:URL(fileURLWithPath:"Native/Assets/Port.esk"))
        let end = 8 + data.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset:4,as:UInt32.self)) }
        var base = try JSONDecoder().decode(Directory.self,from:data[8..<end])
        let seeds = CommandLine.arguments.dropFirst().compactMap { UInt32($0) }
        print("seed,reference,inner_m,outer_m,covered_pct,mean_roof_m,p90_m,p99_m,over_100m_pct")
        for seed in seeds.isEmpty ? [1847]:seeds {
            base.seed = Int(seed)
            for m in MetroScale.destinations(seed:seed) {
                try autoreleasepool {
                    let k = EstuaryCruise.index(m.center)
                    for attempt in 0...3 {
                        var d = base
                        let region = CruiseColumn(k.x,row:k.y,revision:attempt,directory:&d)
                        let terrain = Landscape(directory:d,cruise:region)
                        let profiles = Dictionary(uniqueKeysWithValues:terrain.activeSites.map {
                            ($0.name,SettlementProfile.defaults($0,seed:region.seed))
                        })
                        let builder = Settlements(map:terrain,profiles:profiles)
                        var bytes = Data()
                        do { try builder.corridor(region,to:&bytes,directory:&d) }
                        catch WorldError.invalidScene where attempt<3 { continue }
                        let start = d.draws.count
                        _ = UrbanFabric.emit(region,terrain,roads:builder.roads,addresses:builder.addresses,
                                             to:&bytes,directory:&d)
                        let focus = m.center-region.origin
                        precondition(max(abs(focus.x),abs(focus.y))+radius+100<CruiseColumn.width/2)
                        var raster = [Float](repeating:0,count:side*side)
                        for g in d.draws[start...] where g.mesh=="block" || g.mesh=="residence" {
                            bytes.withUnsafeBytes { raw in
                                let t = raw.baseAddress!.advanced(by:g.offset).assumingMemoryBound(to:Float.self)
                                for i in stride(from:0,to:g.count*16,by:16) {
                                    let p = Point(Double(t[i]),Double(t[i+2]))
                                    let center = p-focus
                                    let w = Double(t[i+4])/2, depth = Double(t[i+6])/2
                                    let r = hypot(w,depth)
                                    if simd_length(center)>radius+r { continue }
                                    let h = t[i+1]+t[i+5]-Float(terrain.ground(p))
                                    let angle = Double(t[i+3])
                                    let right = Point(cos(angle),sin(angle)), down = Point(-right.y,right.x)
                                    let l = max(0,Int((center.x+radius-r)/pitch))
                                    let u = min(side-1,Int((center.x+radius+r)/pitch))
                                    let a = max(0,Int((center.y+radius-r)/pitch))
                                    let b = min(side-1,Int((center.y+radius+r)/pitch))
                                    if l>u || a>b { continue }
                                    for z in a...b {
                                        for x in l...u {
                                            let d = (Point(Double(x),Double(z))+0.5)*pitch-radius-center
                                            if abs(simd_dot(right,d))<=w && abs(simd_dot(down,d))<=depth {
                                                raster[z*side+x] = max(raster[z*side+x],h)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        let ends = [0,2000,6000,10000]
                        var hist = Array(repeating:[Int](repeating:0,count:1024),count:3)
                        for z in 0..<side {
                            for x in 0..<side {
                                let p = (Point(Double(x),Double(z))+0.5)*pitch-radius
                                let r = simd_length_squared(p)
                                if r>=1e8 { continue }
                                let ring = r<4e6 ? 0:r<36e6 ? 1:2
                                hist[ring][min(1023,Int(raster[z*side+x].rounded()))] += 1
                            }
                        }
                        for (i,counts) in hist.enumerated() {
                            let total = counts.reduce(0,+), roofs = total-counts[0]
                            func q(_ level:Double) -> Int {
                                var mass = 0
                                for (h,n) in counts.enumerated().dropFirst() {
                                    mass += n
                                    if Double(mass)>=level*Double(roofs) { return h }
                                }
                                return 0
                            }
                            func pct(_ a:Int,_ b:Int) -> String { String(format:"%.2f",Double(a)*100/Double(max(1,b))) }
                            let mean = Double(counts.enumerated().reduce(0){$0+$1.offset*$1.element})/Double(max(1,roofs))
                            print(seed,m.reference,ends[i],ends[i+1],pct(roofs,total),String(format:"%.2f",mean),
                                  q(0.90),q(0.99),pct(counts[101...].reduce(0,+),roofs),separator:",")
                        }
                        break
                    }
                }
            }
        }
    }
}
