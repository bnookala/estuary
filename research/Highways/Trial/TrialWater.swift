import Foundation
import simd
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

/// Survey the rendered coastline before the smaller public walks are allocated.
/// Local X follows the shore. Positive Z is inland and Y is relative to the deck.
enum TrialWater {
    struct Site {
        let edge: Waterfront.Reach
        let water, demand, priority: Double
        let curbs: [Point]
        var deck: Double { water+1.65 }
        var yaw: Double { atan2(edge.axis.y,edge.axis.x) }
        func at(_ x:Double,_ z:Double)->Point { edge.coast+edge.axis*x+edge.inland*z }
    }

    static func emit(_ tile:CruiseColumn,_ map:Landscape,plan:TrialPlan,clear:inout Clearing,
                     to bytes:inout Data,directory d:inout Directory) -> [TrialPlan.View] {
        guard tile.procedural else { return [] }
        let coast=Waterfront.scan(step:Double(d.step),count:d.side-1,ground:map.ground,
                                  ocean:map.oceanShore,stage:map.waterPlane)
        guard !coast.isEmpty else { return [] }
        let neighbours=Waterfront.Neighbours(coast,d,bytes)
        func blocked(_ q:Point)->Bool {
            if clear.contains(q) || neighbours.blocked(q) || plan.blocked(q) { return true }
            if tile.airport?.reserves(q,margin:50)==true || d.metroRail?.near(q)==true { return true }
            if let line=d.regionalRail, line.near(q) || line.goods(q) { return true }
            return false
        }
        var bids=[Site]()
        for e in coast where e.length>12 {
            let p=e.coast
            guard max(abs(p.x),abs(p.y))<CruiseColumn.width/2-390, !blocked(p),
                  !map.isWet(p+e.inland*5), let water=map.waterLevel(p-e.inland*6) else { continue }
            let sample=tile.metro.sample(tile.origin+p,elevation:water+2)
            let built=neighbours.developed(p)
            let demand=min(1,sample.density*0.5+sample.jobs*0.42+(built ? 0.36:0))
            let market=plan.port.map{max(0,1-simd_distance(p,$0.center)/4500)} ?? 0
            guard built || demand>0.07 || market>0.08 else { continue }
            let curbs=neighbours.curbs(p).filter { simd_dot($0-p,e.inland)>simd_distance($0,p)*0.85 }
            let approach=curbs.first.map{1-simd_distance($0,p)/360} ?? 0
            let depth=water-map.ground(p-e.inland*90)
            guard depth>0.45 else {continue}
            let price=demand+market*0.25+approach*0.52+min(1,depth/5)*0.23
            bids.append(Site(edge:e,water:water,demand:demand,priority:price,curbs:curbs))
        }
        let streets=Streets(d.streetNetwork,shore:bids)
        var kit=CivicBatch(), views=[TrialPlan.View]()
        var allocated=[Point](), terminals=[Point](), loading=[Point](), derelict=[Point]()
        for site in bids.sorted(by:{$0.priority>$1.priority}) {
            let p=site.edge.coast, at=site.at, deck=site.deck
            guard !allocated.contains(where:{simd_distance(p,$0)<620}) else {continue}
            let commuters = site.demand>0.29 && !terminals.contains(where:{simd_distance(p,$0)<17600})
            let freight = !loading.contains(where:{simd_distance(p,$0)<2450})
            let retiring = !derelict.contains(where:{simd_distance(p,$0)<9200}) &&
                           (site.demand<0.39 || site.water-map.ground(at(0,-90))<2.8)
            if !commuters && !freight && !retiring {continue}
            func free(_ x:Double,_ z:Double,_ depth:Double=0)->Bool {
                let q=at(x,z)
                guard !blocked(q),map.ground(q)<deck-0.18 else {return false}
                if let w=map.waterLevel(q) { return abs(site.water-w)<0.33 && w-map.ground(q)>=depth }
                return depth==0
            }
            func section(_ x:Double)->Bool {
                for z in stride(from:5.3,through:-35,by:-4) where !free(x,z) {return false}
                return free(x,-36,0.28)
            }
            guard section(0), section(-6), section(6) else {continue}
            // A public or commercial berth needs a continuous landward approach.
            // Match a real sidewalk, fitting the slope along its entire length.
            var access: (QuayLanding,[Double])?
            let approaches=site.curbs.prefix(32)
            let through=commuters ? approaches.filter(streets.through):[]
            for q in through + approaches {
                guard let joint=QuayLanding(center:p,axis:site.edge.axis,grade:0,
                       deck:deck,length:15,destination:q), joint.count>=3 else {continue}
                let run=simd_length(joint.step)
                var h=[joint.level]
                for i in 1...joint.count {
                    let a=joint.start+joint.step*Double(i)
                    if map.isWet(a) || (i<joint.count-2 && blocked(a)) {break}
                    let y=max(map.ground(a)+0.31,deck-Double(i)*0.055*run)
                    if abs(y-h.last!)>0.065*run || (i==1 && !joint.accepts(y)) {break}
                    h.append(y)
                }
                if h.count==joint.count+1, abs(h.last!-map.ground(q))<0.48 {access=(joint,h);break}
            }
            let served=commuters && access.map { joint,_ in
                streets.through(joint.start+joint.step*Double(joint.count))
            } == true
            let key=planKey(p+tile.origin,map.seed)
            // Extend the hall in independent structural bays on either side of the entrance.
            var left=6.0,right=6.0
            func limit(_ sign:Double)->Double {
                if !served {return 12}
                // Each shoreward street contributes potential passengers to
                // the nearer wing. Returns diminish on long or busy approaches.
                var pressure=0.0
                for q in site.curbs where sign*simd_dot(q-p,site.edge.axis)>0 {
                    pressure+=max(0,1-simd_distance(q,p)/360)
                }
                let bays=2+min(10,floor(5*site.demand+sqrt(pressure*2)))
                return 6*bays
            }
            if access != nil {
                let west=limit(-1), east=limit(1)
                while left<west && section(-left-3) && section(-left-6) {left+=6}
                while right<east && section(right+3) && section(right+6) {right+=6}
            }
            let width=left+right
            var name="",length=0.0
            var slips=[(x:Double,run:Double)]()
            // The existing vessel is 37 m long with an 11.8 m beam. Survey both
            // the hull and the open channel beyond it before assigning each slip.
            if served && width>=48 {
                let count=max(1,Int(width/29))
                for k in 0..<count {
                    let x = -left+width*(Double(k)+0.5)/Double(count)
                    for end in stride(from:88.0,through:144,by:8) {
                        var ok=true
                        for z in stride(from:38.0,through:end+38,by:5) {
                            for dx in [-12.0,-6,0,6,12] {
                                if !free(x+dx,-z,z<end-43 ? 0.4:2.2) {ok=false;break}
                            }
                            if !ok {break}
                        }
                        if ok {slips.append((x,end));break}
                    }
                }
                if !slips.isEmpty {name="ferry";length=slips.map(\.run).max()!}
            }
            if name.isEmpty && freight && access != nil && min(left,right)>=12 {
                for run in stride(from:66.0,through:138,by:6) {
                    var fit=true
                    for z in stride(from:36.0,through:run,by:5) {
                        if !free(-12,-z,0.28) || !free(12,-z,0.28) || !free(0,-z,0.28) {fit=false;break}
                    }
                    if !fit {break}
                    // A workboat needs more draft than the passenger ferry.
                    let channel=stride(from:run-29,through:run+22,by:4).allSatisfy { z in
                        free(14,-z,3.8) && free(19,-z,3.8) && free(24,-z,3.8)
                    }
                    if channel {name="wharf";length=run;break}
                }
            }
            if name.isEmpty {
                // Fragments of former landing stages survive on the quieter,
                // silting edge of the developed shoreline. No new access road.
                let depth=site.water-map.ground(at(0,-90))
                guard retiring else {continue}
                for run in stride(from:36.0,through:min(146,58+depth*7),by:5) {
                    if !free(-6,-run,0.15) || !free(6,-run,0.15) || !free(0,-run,0.15) {break}
                    length=run
                }
                guard length>=51 else {continue}
                name="relic"
            }
            let frontage=name=="ferry" ? max(left,right):name=="wharf" ? 25:6
            let joins=join(coast,map,p,frontage+72,blocked:blocked)
            guard joins.contains(where:{$0.coast==p}) else {continue}
            for e in joins {
                d.trialLandings.insert(e.coast)
            }
            allocated.append(p)
            if name=="ferry" {terminals.append(p)}
            if name=="wharf" {loading.append(p)}
            if name=="relic" {derelict.append(p)}
            if name != "relic", let (joint,h)=access {
                if name=="ferry" {
                    // Widen a busy footway in bays where there is enough
                    // space for seats, planting and a covered waiting area.
                    let run=simd_length(joint.step)
                    let across=Point(joint.step.y,-joint.step.x)/run
                    let yaw=atan2(across.y,across.x)
                    for i in 1..<max(1,joint.count-2) {
                        let mid=joint.start+joint.step*(Double(i)+0.5)
                        for side in [-1.0,1] {
                            let tree=mid+across*(4.55*side)
                            guard [-0.5,0,0.5].allSatisfy({ offset in
                                let q=tree+joint.step*offset+across*(side*1.9)
                                return !blocked(q) && !map.isWet(q) && map.ground(q)<min(h[i],h[i+1])-0.06
                            }) else {continue}
                            kit.add("block",tree,h[i]-1.5,yaw,4.62,1.50,run+0.01,0xd5c7af,4,
                                    rise:h[i+1]-h[i])
                            let y=(h[i]+h[i+1])/2
                            if i.isMultiple(of:2) {
                                kit.add("bench",tree,y,yaw,2.5,1.05,1,0x885138)
                                kit.add("lamp",tree+across*(side*1.66),y,yaw,2,5,2,0x414843)
                            } else {
                                kit.add("planter",tree,y,yaw,2.6,0.72,2.6,0xb6a082)
                                kit.add("crown",tree,y+0.52,yaw,6,7.9,6,0x46713e,9)
                            }
                        }
                    }
                }
                for i in 0..<joint.count {
                    let q=joint.start+joint.step*(Double(i)+0.5)
                    kit.add("block",q,h[i]-1.8,-atan2(joint.step.x,joint.step.y),4.5,1.8,
                            simd_length(joint.step)+(i==0 ? 0:0.08),0xd5c7af,4,0,rise:h[i+1]-h[i],
                            trim:i==0 ? joint.trim:.zero,phase:i==0 ? -9:0)
                    clear.reserve(q,5)
                }
            }
            let half=name=="ferry" ? width/2:name=="wharf" ? 25.0:6.0
            let mid=name=="ferry" ? (right-left)/2:0
            for x in stride(from:mid-half,through:mid+half+8,by:12) {
                for z in stride(from:4.0,through:-length,by:-10) {clear.reserve(at(x,z),11)}
            }
            if ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] != nil {
                print("WATERFRONT",map.seed,name,"metres",length,"slips",slips.count,"through",served,"panels",joins.count,
                      "wings",name=="ferry" ? [left-6,right-6]:[])
            }
            let shape: SiteModel
            switch name {
            case "ferry": shape=terminal(site,map,left,right,slips,key)
            case "wharf": shape=wharf(site,map,length,key)
            default: shape=relic(site,map,length,key)
            }
            shape.emit(to:&kit,center:p,yaw:site.yaw,datum:deck)
            let center=at(mid,-length*0.45)
            views.append(.init(name:name,point:center+tile.origin,datum:deck,angle:site.yaw))
        }
        kit.write(to:&bytes,directory:&d)
        return views
    }
}
