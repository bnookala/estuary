import Foundation
import simd

extension TrialPlan {
    func finish(_ tile:CruiseColumn,_ map:Landscape,clear:inout Clearing,to bytes:inout Data,directory d:inout Directory)->[View] {
        for line in lines {
            for p in line.points {clear.reserve(p,line.kind=="main" ? 16:7)}
        }
        if let port {
            for i in -15...15 {for j in -15...15 {
                let p=port.center+Point(Double(i),Double(j))*26
                if port.reserves(p) {clear.reserve(p,19)}
            }}
            port.emit(to:&bytes,directory:&d)
            port.emitFreight(map,roads:lines.map { $0.points },clear:&clear,to:&bytes,directory:&d)
        }
        if let cut {d.trialCut=cut; retain(cut,map,&bytes,&d)}
        TrialRoad.emit(lines,terrain:map,roadside:roadside,to:&bytes,directory:&d)
        if !lines.isEmpty {
            let terminals=(d.regionalRail?.stops.filter { $0.freight }.map(\.p) ?? []) +
                [port?.gate,tile.airport?.mainland].compactMap { $0 }
            let traffic=TrialTraffic(lines) { p in
                let area=tile.metro.sample(tile.origin+p,elevation:map.ground(p))
                let trips=terminals.map { max(0,1-simd_distance($0,p)/2800) }.max() ?? 0
                return 0.58*area.density+0.48*area.jobs+0.25*area.corridor+0.31*trips
            }
            if d.traffic == nil { d.traffic=RoadTraffic() }
            d.traffic?.highways=traffic
            if ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] != nil {
                print("FLOW",map.seed,tile.key,tile.row,"turns",traffic.turns,"transfers",traffic.transfers,
                      "unmatched",traffic.misses,"services",traffic.services.count)
            }
        }
        let waters=TrialWater.emit(tile,map,plan:self,clear:&clear,to:&bytes,directory:&d)
        guard ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] != nil else {return []}
        var views=proposals.filter { $0.name != "tight" && $0.name != "diamond" }
        views += waters
        views += TrialRailSurvey.views(tile,map,d)
        for p in joining {
            views.append(View(name:"access",point:p+tile.origin,datum:map.ground(p),angle:0))
        }
        for line in d.metroRail?.lines ?? [] {
            let n=line.nodes[line.interchange],u=line.axis(line.interchange)
            views.append(View(name:"metro",point:tile.origin+n.p,datum:n.ground,angle:atan2(u.y,u.x)))
            for i in line.stops where i != line.interchange {
                let node=line.nodes[i], axis=line.axis(i)
                let name=(i==0 || i==line.nodes.count-1) ? "metro-end":"metro-local"
                views.append(View(name:name,point:tile.origin+node.p,datum:node.y,angle:atan2(axis.y,axis.x)))
            }
        }
        for s in d.regionalRail?.stops ?? [] where s.passenger {
            views.append(View(name:"station",point:tile.origin+s.p,datum:s.level,angle:atan2(s.axis.y,s.axis.x)))
        }
        let id="\(map.seed)-\(tile.key)-\(tile.row)"
        let full=lines.filter{$0.kind=="main"}
        print("ACCESS",id,"bids",requests.count,"approaches",joining.count,"districts",terminalCount,"of",districtEnds.count)
        print("TRIAL",id,"metres",full.map{Int($0.length)},"ramps",lines.filter{$0.kind=="ramp"}.count,
              "streets",d.streetNetwork?.edges.count ?? 0,"rail",d.metroRail?.lines.count ?? 0,
              "port",port != nil,"airport",tile.airport != nil)
        return views
    }

    func outdoors(_ tile:CruiseColumn,_ map:Landscape,_ mask:inout PlantingMask,
                  clear:inout Clearing,to bytes:inout Data,directory d:inout Directory)->[View] {
        var result=TrialPark.emit(tile,map,plan:self,mask:&mask,clear:&clear,to:&bytes,directory:&d)
        result += TrialRace.emit(tile,map,plan:self,mask:&mask,clear:&clear,to:&bytes,directory:&d)
        return result
    }

    func writeViews(_ tile:CruiseColumn,_ map:Landscape,_ views:[View]) {
        guard let path=ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] else {return}
        let id="\(map.seed)-\(tile.key)-\(tile.row)"
        let file=URL(fileURLWithPath:path).appendingPathComponent(id+".json")
        do { try JSONEncoder().encode(views).write(to:file,options:.atomic) }
        catch {print("Survey write failed",error)}
    }
}
