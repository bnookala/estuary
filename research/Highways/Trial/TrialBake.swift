import Foundation
import simd

extension TrialPlan {
    // Resolve the final dry approaches against the actual street segments.
    // They are meshes for stills. They do not publish turns in StreetNetworkMap.
    mutating func join(_ map:Landscape,_ network:StreetNetworkMap?) {
        guard let network else { return }
        let ends=lines.filter{$0.kind != "ramp"}.flatMap{line in
            [(line.points[0],-line.direction(0)),(line.points.last!,line.direction(line.points.count-1))]
        }
        var goals=ends
        if let port, !ends.contains(where:{simd_distance($0.0,port.gate)<1}) {
            goals.append((port.gate,Point(-sin(port.yaw),cos(port.yaw))))
        }
        for (p,u) in goals {
            let freight=port.map {simd_distance($0.gate,p)<1} ?? false
            var best=Double.infinity, point:Point?
            for edge in network.edges {
                let delta=edge.b-edge.a
                let q=edge.a+delta*max(0,min(1,simd_dot(p-edge.a,delta)/max(0.01,simd_length_squared(delta))))
                let dist=simd_distance(q,p)
                if dist<2 {point=nil;break}
                if dist>(freight ? 2600:340) || dist>=best {continue}
                let score=dist*(1.8-0.8*simd_dot(u,(q-p)/dist))
                if score>=best {continue}
                let n=max(1,Int(ceil(dist/10)))
                var ok=true
                for k in 1...n {
                    let v=p+(q-p)*(Double(k)/Double(n))
                    if map.isWet(v) || map.airport?.contains(v)==true ||
                        map.ground(v)<1 || (freight && k*10>55 && port?.reserves(v)==true) {
                        ok=false
                        break
                    }
                }
                if ok {best=score;point=q}
            }
            if let q=point {
                let n=max(2,Int(ceil(simd_distance(q,p)/8)))
                let pts=(0...n).map{p+(q-p)*(Double($0)/Double(n))}
                let line=TrialLine(points:pts,heights:pts.map{map.ground($0)+0.32},kind:"feeder",lanes:1,seed:planKey(p,map.seed))
                for z in pts {reserve.reserve(z,7)}
                lines.append(line)
            }
        }
    }

    func finish(_ tile:CruiseColumn,_ map:Landscape,clear:inout Clearing,to bytes:inout Data,directory d:inout Directory) {
        for line in lines {
            for p in line.points {clear.reserve(p,line.kind=="main" ? 16:7)}
        }
        if let port {
            for i in -15...15 {for j in -15...15 {
                let p=port.center+Point(Double(i),Double(j))*26
                if port.reserves(p) {clear.reserve(p,19)}
            }}
            port.emit(to:&bytes,directory:&d)
        }
        if let cut {d.trialCut=cut; retain(cut,map,&bytes,&d)}
        TrialRoad.emit(lines,terrain:map,to:&bytes,directory:&d)
        guard let path=ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] else {return}
        var views=proposals
        for line in d.metroRail?.lines ?? [] {
            let n=line.nodes[line.interchange],u=line.axis(line.interchange)
            views.append(View(name:"metro",point:tile.origin+n.p,datum:n.ground,angle:atan2(u.y,u.x)))
        }
        for s in d.regionalRail?.stops ?? [] where s.passenger {
            views.append(View(name:"station",point:tile.origin+s.p,datum:s.level,angle:atan2(s.axis.y,s.axis.x)))
        }
        let id="\(map.seed)-\(tile.key)-\(tile.row)"
        let file=URL(fileURLWithPath:path).appendingPathComponent(id+".json")
        do { try JSONEncoder().encode(views).write(to:file,options:.atomic) }
        catch {print("Survey write failed",error)}
        let full=lines.filter{$0.kind=="main"}
        print("TRIAL",id,"metres",full.map{Int($0.length)},"ramps",lines.filter{$0.kind=="ramp"}.count,
              "streets",d.streetNetwork?.edges.count ?? 0,"rail",d.metroRail?.lines.count ?? 0,
              "port",port != nil,"airport",tile.airport != nil)
    }
}
