import Foundation
import simd

// Compiled only alongside a temporary instrumented copy of EstuaryKit.
struct Plate: Encodable {
    let name, geo, family: String
    let i, population: Int
    let streets: [[Double]]  // x,z,x,z,width,tier in local metres, town streets only
    let forms: [[Double]]    // x,z,yaw,w,d,floors,use
}
@main struct Probe {
    static func main() throws {
        // Synthetic pond near a 24 km alignment. Compare the real planner
        // with the same code using a more conservative early return.
        func pond(_ p: Point) -> Double {
            blend(-6,23.38,fade(25,80,hypot(p.x-9,p.y+25)))
        }
        let a = Point(-12000,0), b = Point(12000,0), east = Point(1,0)
        let usual = RoutePlanner(ground:pond).route(a,b,start:24,end:24,depart:east,arrive:-east)!
        let trial = TrialPlanner(ground:pond).route(a,b,start:24,end:24,depart:east,arrive:-east)!
        for (name,route) in [("Existing",usual),("Guarded",trial)] {
            var wet = 0.0
            for (p,q) in zip(route.samples,route.samples.dropFirst()) {
                if q.water { wet += q.distance-p.distance }
                precondition(abs(q.level-p.level) <= Alignment.road.grade*(q.distance-p.distance)+1e-6)
            }
            print(name,"wet metres",wet,"cost",route.cost)
        }
        precondition(trial.cost < usual.cost && !trial.samples.contains(where: { $0.water }))
        let data = try Data(contentsOf: URL(fileURLWithPath:"Native/Assets/Port.esk"))
        let end = 8 + data.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset: 4, as: UInt32.self)) }
        let dir = try JSONDecoder().decode(Directory.self, from: data[8..<end])
        let port = try PortGround(directory:dir,data:data.dropFirst((end+255) & ~255))
        let types: [LandUse] = [.detached,.row,.apartment,.mixed,.office,.industry,.civic,.farm]
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        for arg in CommandLine.arguments.dropFirst() {
            let seed = UInt32(arg)!
            for mode in ["control","replay","shared","isolated"] {
                var d = dir
                d.seed = Int(seed)
                let map = Landscape(directory:d)
                let profiles = Dictionary(uniqueKeysWithValues:d.stops.map{ ($0.name,SettlementProfile.defaults($0,seed:seed)) })
                let builder = Settlements(map:map,profiles:profiles,port:port)
                builder.trial = mode
                var bytes = Data()
                try builder.generate(to:&bytes,directory:&d)
                precondition(builder.envelopes.count == builder.addresses.count)
                var rows = [Plate]()
                for s in d.stops.dropFirst() {
                    let streets = builder.trace.filter { $0.0 == s.i }.map { row -> [Double] in
                        let a = row.1 - s.center, b = row.2 - s.center
                        return [a.x,a.y,b.x,b.y,row.3.width,Double(row.3.tier.rawValue)]
                    }
                    var forms = [[Double]]()
                    for (idx,a) in builder.addresses.enumerated() where a.site == s.i {
                        let p = a.point - s.center, r = builder.envelopes[idx]
                        forms.append([p.x,p.y,r.0,r.1,r.2,Double(a.floors),Double(types.firstIndex(of:a.use)!)])
                    }
                    precondition(!streets.isEmpty && !forms.isEmpty && builder.first.contains(s.i))
                    rows.append(Plate(name:s.name,geo:s.geo,family:s.family,i:s.i,population:profiles[s.name]!.population,streets:streets,forms:forms))
                }
                let file = URL(fileURLWithPath:CommandLine.arguments[0]).deletingLastPathComponent().appendingPathComponent("\(seed)-\(mode).json")
                try encoder.encode(rows).write(to:file)
                print(seed,mode,builder.addresses.count)
            }
        }
    }
}
