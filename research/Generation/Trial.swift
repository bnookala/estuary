import Foundation
import simd

// This file belongs only to the standalone calibration executable.
struct Dial {
    var spacing, bend, retain, districtTurn, elongation, crescent, offset: Double
    init(_ v: [Double]) {
        spacing=v[0]; bend=v[1]; retain=v[2]
        districtTurn=v[3]; elongation=v[4]; crescent=v[5]; offset=v[6]
    }
}

struct Link {
    let a,b: Int
    let length: Double
}

struct Score {
    var histogram = [Double](repeating:0,count:36)
    mutating func add(_ v:Point,_ amount: Double = 1) {
        let k = (Int(floor(atan2(v.x,-v.y)*18 / .pi + 0.5))+36)%36
        histogram[k] += amount
        histogram[(k+18)%36] += amount
    }
    var entropy: Double {
        let sum = histogram.reduce(0,+)
        return histogram.filter { $0>0 }.reduce(0){ $0 - ($1/sum)*log($1/sum) }
    }
}

struct Network {
    var points=[Point](), index=[Point:Int](), edges=[Link](),adj=[[Int]]()
    var weighted=Score()
    mutating func node(_ p: Point)->Int {
        if let k=index[p]{return k}
        let k=points.count
        points.append(p); adj.append([]); index[p]=k
        return k
    }
    init(_ roads: [RoadEdge]) {
        for e in roads {
            let a=node(e.a), b=node(e.b), n=edges.count, v=e.b-e.a
            adj[a].append(n);adj[b].append(n)
            edges.append(Link(a:a,b:b,length:simd_length(v)))
            weighted.add(v,simd_length(v))
        }
    }
    func measures(_ sample:Bool) -> [Double]? {
        let nodes=adj.indices.filter { adj[$0].count != 2 }
        guard nodes.count>=15 else {return nil}
        var weightedChords=Score(),simple=Score(),seen=Set<Int>(), lengths=[Double](), straight=0.0
        for a in nodes {
            for j in adj[a] where !seen.contains(j) {
                var k=j,b=a,l=0.0
                while true {
                    guard seen.insert(k).inserted else{return nil}
                    let e=edges[k]
                    b=e.a==b ? e.b:e.a
                    l += e.length
                    if adj[b].count != 2 { break }
                    k=adj[b][0]==k ? adj[b][1]:adj[b][0]
                }
                let v=points[b]-points[a]
                lengths.append(l)
                if a != b { simple.add(v);weightedChords.add(v,l);straight += simd_length(v) }
            }
        }
        guard seen.count==edges.count && straight>0 else{return nil}
        lengths.sort()
        let median=(lengths[lengths.count/2]+lengths[(lengths.count-1)/2])*0.5
        let n=Double(nodes.count)
        return [simple.entropy,sample ? weightedChords.entropy:weighted.entropy,median,lengths.reduce(0,+)/straight,
                Double(nodes.filter { adj[$0].count==4 }.count)/n,
                Double(nodes.filter { adj[$0].count==1 }.count)/n,lengths.reduce(0,+)/Double(lengths.count)]
    }
}

struct Goal: Decodable {
    let name: String
    let site: Int
    let target: [Double]
    let basis: String
    let cue: String
}
struct Fit: Encodable {
    let name: String
    let template: String
    let basis: String
    let baseTrain, finalTrain, baseTest, finalTest: Double
    let steps: [Double]
    let params, before, after: [Double]
    let startMap, fitMap: [[Double]]
    let trials, fallbacks: Int
}

@main struct Optimize {
    static func main() throws {
        let data=try Data(contentsOf:URL(fileURLWithPath:"Native/Assets/Port.esk"))
        let end=8+data.withUnsafeBytes{Int($0.loadUnaligned(fromByteOffset:4,as:UInt32.self))}
        let dir=try JSONDecoder().decode(Directory.self,from:data[8..<end])
        let args=CommandLine.arguments
        let goals=try JSONDecoder().decode([Goal].self,from:Data(contentsOf:URL(fileURLWithPath:args[1])))
        let seeds:[UInt32]=[31,712,2026,1847,9013,88007,70277,98837]
        let maps=seeds.map{ seed -> Landscape in
            var d=dir
            d.seed=Int(seed)
            return Landscape(directory:d)
        }
        let training=[0,1,2,3,4], test=[5,6,7]
        var results=[Fit]()
        for g in goals {
            let town=dir.stops[g.site]
            let baseline=[1.0,1,0,0,1,0.18,0]
            let range=[0.48...1.04,0...1.20,(-0.64)...0.44,(-0.30)...0.30,0.84...1.30,0.0...0.94,0.0...0.95]
            var trials=0, fallbacks=0
            func run(_ params:[Double],_ seed:Int)->[RoadEdge]?{
                let profile=SettlementProfile.defaults(town,seed:seeds[seed])
                let generator=Settlements(map:maps[seed],profiles:[town.name:profile])
                return generator.study(town,Dial(params))
            }
            func evaluate(_ p:[Double],_ set:[Int])->(Double,[Double]){
                var average=[Double](repeating:0,count:7)
                var total=0.0
                for s in set {
                    let candidate=run(p,s)
                    if candidate==nil && set==test && p != baseline { fallbacks+=1 }
                    guard let edges=candidate ?? (set==test ? run(baseline,s):nil),let m=Network(edges).measures(g.basis=="OSM sample") else{return (.infinity,[])}
                    // Equal weight for bearing (split between raw and simplified),
                    // spacing, circuity and four-way share. Dead ends are reported only.
                    let norm=[0.45,0.45,30,0.05,0.15]
                    for i in 0..<7 {
                        average[i]+=m[i]/Double(set.count)
                        if g.basis=="NYC" {
                            if i==6 || i==3 || i==4 {
                                total += (4.0/3)*abs(m[i]-g.target[i])/(i==6 ? 30:norm[i])
                            }
                        } else if i<5 {total += (i<2 ? 0.5:1)*abs(m[i]-g.target[i])/norm[i]}
                    }
                }
                return (total/Double(set.count*4),average)
            }
            let start=evaluate(baseline,training).0
            var winner=baseline,bestLoss=start,bestHistory=[start]
            // A second starting point tries offset junctions before
            // narrowing blocks. Only the training score chooses the winner.
            for initial in [baseline,[0.88,0.96,-0.33,0.18,1,0.38,0.84]] {
                var p=initial
                var loss=evaluate(p,training).0,history=[loss]
                if !loss.isFinite { continue }
                // Coordinate search. No tuning or cherry-picking on test seeds.
                for step in [1.0,0.5,0.25] {
                    for _ in 0..<4 {
                        var changed=false
                        for (j,d) in [0.16,0.35,0.22,0.12,0.12,0.32,0.28].enumerated() {
                            let old=p
                            for sign in [-1.0,1.0] {
                                var q=old
                                q[j]=min(range[j].upperBound,max(range[j].lowerBound,q[j]+sign*d*step))
                                if q==old{continue}
                                let candidate=evaluate(q,training).0
                                trials+=1
                                if candidate+0.000001<loss {loss=candidate;p=q;changed=true;history.append(loss)}
                            }
                        }
                        if !changed {break}
                    }
                }
                if loss<bestLoss {
                    bestLoss=loss; winner=p; bestHistory=history
                }
            }
            let p=winner,loss=bestLoss,history=bestHistory
            let (b,m)=evaluate(baseline,test), (a,f)=evaluate(p,test)
            guard b.isFinite && a.isFinite else {fatalError("invalid held-out graph for "+g.name)}
            func map(_ p:[Double])->[[Double]] {
                (run(p,3) ?? run(baseline,3))!.map{e in
                    let u=e.a-town.center,v=e.b-town.center
                    return [u.x,u.y,v.x,v.y,e.form.width,Double(e.form.tier.rawValue)]
                }
            }
            results.append(Fit(name:g.name,template:town.name,basis:g.basis,baseTrain:start,finalTrain:loss,baseTest:b,finalTest:a,
                    steps:history,params:p,before:m,after:f,startMap:map(baseline),fitMap:map(p),trials:trials,fallbacks:fallbacks))
            print(g.name,trials,history.count-1,String(format:"train %.3f -> %.3f    test %.3f -> %.3f",start,loss,b,a))
        }
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.sortedKeys]
        try encoder.encode(results).write(to:URL(fileURLWithPath:args[2]))
    }
}
