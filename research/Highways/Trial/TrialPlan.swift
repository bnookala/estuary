import Foundation
import simd
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

struct TrialLine {
    let points: [Point]
    let heights: [Double]
    let kind: String
    let lanes: Int
    let seed: UInt32
    var length: Double { zip(points,points.dropFirst()).reduce(0){ $0+simd_distance($1.0,$1.1) } }
    func direction(_ i:Int) -> Point {
        simd_normalize(points[min(points.count-1,i+1)]-points[max(0,i-1)])
    }
    func advance(_ i:Int,_ run:Double) -> Int {
        var n=i, left=abs(run)
        let step=run>0 ? 1 : -1
        while left>0 && points.indices.contains(n+step) {
            left -= simd_distance(points[n],points[n+step])
            n+=step
        }
        return n
    }
}

private func normal(_ u:Point) -> Point { Point(-u.y,u.x) }
private func unit(_ a:Point) -> Point { a/max(0.001,simd_length(a)) }
func bezier(_ a:Point,_ b:Point,_ c:Point,_ d:Point,_ n:Int) -> [Point] {
    (0...n).map { i -> Point in
        let t=Double(i)/Double(n), s=1-t
        let start=a*(s*s*s)+b*(3*s*s*t)
        let end=c*(3*t*t*s)+d*(t*t*t)
        return start+end
    }
}

/// A visual trial inside one Cruise bake. All coordinates are in metres relative
/// to the tile. The camera list is output only and is never a planning input.
struct TrialPlan {
    var pavedPlots=Clearing()
    struct Market {
        let p:Point
        let value:Double
        let role:String
    }
    struct View: Codable {
        let name:String
        let point:Point
        let datum:Double
        let angle:Double
    }
    var proposals=[View]()
    var lines=[TrialLine]()
    var reserve=Clearing()
    var cut:TrialCut?
    var port:TrialPort?
    // Bids hold demand locations until the city publishes its final streets.
    var requests = [(line:Int, point:Point, density:Double)]()
    var districtEnds = [Point]()
    var promoted = Set<Int>()
    var boulevardWidths = [Int:Double]()
    var approachLand = Clearing()
    var rampLand = Clearing()
    var walls = PavementSetbacks()
    var roadside = TrialRoadside()
    var lowApproaches = Clearing()
    var released = PavementSetbacks()
    var joining = [Point]()
    var terminalCount = 0
    static let approachTaper = 390.0
    var railDeck=[RegionIndex:Double]()
    var streetDeck=[RegionIndex:Double]()
    static func cell(_ p:Point) -> RegionIndex { RegionIndex(Int(floor(p.x/28)),Int(floor(p.y/28))) }
    func blocked(_ p:Point) -> Bool { reserve.contains(p) || port?.reserves(p)==true }

    /// The public entrance is a circulating roadway with a planted island.
    /// Keep the selected gate as the routing target, then clip the physical
    /// deck to the circulating lanes. Reversing the local samples gives both
    /// directions the same approach, with no change to distant ramp sites.
    private mutating func meetAirport(_ airport:AirportPlan) {
        let gate=airport.mainland
        for index in lines.indices where lines[index].kind=="main" {
            let road=lines[index]
            let first=simd_distance_squared(road.points[0],gate)<0.01
            guard first || simd_distance_squared(road.points.last!,gate)<0.01 else {continue}
            var path=road.points, levels=road.heights
            if !first {path.reverse();levels.reverse()}
            // Keep the cut edge of the pavement on the ring even on a
            // diagonal approach. One extra metre avoids a sliver of asphalt.
            let radius=26.0
            guard let next=path.firstIndex(where:{simd_distance($0,gate)>radius+1}) else {continue}
            let landing=gate+unit(path[next]-gate)*radius
            path.replaceSubrange(0..<next,with:[landing])
            levels.replaceSubrange(0..<next,with:[airport.elevation+0.36])
            // Spread the final descent over the adjoining spans so a
            // short remnant of a sample cannot create a steep lip.
            for i in 1..<levels.count {
                let limit=levels[i-1]+0.054*simd_distance(path[i],path[i-1])
                if levels[i]<=limit {break}
                levels[i]=limit
            }
            if !first {path.reverse();levels.reverse()}
            lines[index]=TrialLine(points:path,heights:levels,kind:road.kind,lanes:road.lanes,seed:road.seed)
        }
    }

    mutating func make(_ tile:CruiseColumn,_ map:Landscape,roads:[RoadEdge],directory d:Directory) {
        guard tile.procedural, tile.metro.urbanWeight>0.15 else { return }
        let metro=tile.metro, core=metro.center-tile.origin
        let origin=tile.origin
        func view(_ name:String,_ p:Point,_ u:Point) -> View {
            View(name:name,point:p+origin,datum:map.ground(p),angle:atan2(u.y,u.x))
        }
        port=TrialPort(tile,map,roads:roads,directory:d)
        var markets=[Market]()
        func add(_ p:Point,_ value:Double,_ role:String) {
            guard max(abs(p.x),abs(p.y))<15400, !map.isWet(p),
                !markets.contains(where:{ simd_distance($0.p,p)<2400 }) else {return}
            markets.append(Market(p:p,value:value,role:role))
        }
        if let port {
            let u=Point(cos(port.yaw),sin(port.yaw))
            proposals.append(View(name:"quay",point:origin+port.center,datum:port.level,angle:atan2(u.y,u.x)))
            add(port.gate,2.6,"harbour")
        }
        if let a=tile.airport, a.reclamation==nil {
            proposals.append(view("airport",a.center,Point(cos(a.yaw),sin(a.yaw))))
            add(a.mainland,2.8,"terminal")
        }
        // A dry stretch of a regional road can take an avenue cross
        // section as it enters town. Keep its regional role for route
        // selection. Ordinary urban avenues remain local distributors.
        func regional(_ edge:RoadEdge) -> Bool {
            edge.form.tier.rawValue>=RoadTier.arterial.rawValue ||
                (edge.form == .avenue && edge.levels != nil && !edge.boulevard)
        }
        // New grade-separated approaches terminate on the existing distributor,
        // outside the runway fan and town's developed lots.
        for p in tile.townCenters {
            let candidates=roads.filter{ regional($0) &&
                simd_distance($0.a,p)<3000 && simd_distance($0.a,p)>1150 }
            if let q=candidates.min(by:{simd_distance($0.a,core)<simd_distance($1.a,core)}) {
                add(q.a,1.65,"town")
            }
        }
        for s in d.regionalRail?.stops ?? [] where s.freight {
            let p=s.at(0,160)
            if let e=roads.min(by:{simd_distance($0.a,p)<simd_distance($1.a,p)}),simd_distance(p,e.a)<1600 {
                add(e.a,s.wharf==nil ? 1.35:2.4,"goods")
            }
        }
        let localHubs=metro.hubs.filter{simd_distance($0.location,origin)<21500}
        for h in localHubs {
            let p=h.location-origin
            let toward=unit((markets.first?.p ?? .zero)-p)
            var winner:Point?, cost=Double.infinity
            for k in 0..<32 {
                let a=Double(k)*Double.pi/16, u=Point(cos(a),sin(a))
                let q=p+u*(h.generation==0 ? 1900.0:1050)
                if max(abs(q.x),abs(q.y))>15100 || map.isWet(q) || map.airport?.reserves(q,margin:120)==true {continue}
                let z=map.ground(q), delta=abs(z-map.ground(q+u*130))
                let s=metro.sample(q+origin,elevation:z)
                let price=delta+2.5*s.jobs-2*s.density-simd_dot(toward,u)*2
                if price<cost {cost=price;winner=q}
            }
            if let q=winner {add(q,h.generation==0 ? 3.3:1.2+min(h.jobs,1),"district")}
        }
        for pass in [tile.roadWest,tile.roadEast,tile.northPass,tile.southPass].compactMap({$0}) {
            if let e=roads.filter({simd_distance($0.a,pass)>1600 && regional($0)})
                .min(by:{simd_distance($0.a,pass)<simd_distance($1.a,pass)}) {add(e.a,1.12,"regional")}
        }
        guard markets.count>=2 else {return}
        let stations=d.regionalRail?.stops ?? []
        for link in d.regionalRail?.links ?? [] {
            for a in link.route.samples {
                let key=Self.cell(a.point)
                for i in -1...1 {for j in -1...1 {railDeck[key &+ RegionIndex(i,j)]=a.level}}
            }
        }
        for road in roads {
            guard let level=road.levels else {continue}
            let n=max(1,Int(simd_distance(road.a,road.b)/10))
            for i in 0...n {
                let f=Double(i)/Double(n)
                streetDeck[Self.cell(road.a+(road.b-road.a)*f)]=blend(level.x,level.y,f)
            }
        }
        // Cost at the proposal scale. Landfills, station throats and
        // protected approaches cannot be bought by a high traffic score.
        func price(_ p:Point) -> Double {
            if max(abs(p.x),abs(p.y))>15750 || map.airport?.reserves(p,margin:65)==true ||
                port?.reserves(p)==true {return .infinity}
            for s in map.activeSites {
                let q=simd_abs(p-s.center)
                if q.x<s.w+45 && q.y<s.d+45 {return .infinity}
            }
            if stations.contains(where:{$0.role != .boundary && simd_distance(p,$0.p)<($0.freight ? 300:145)}) {return .infinity}
            let h=map.ground(p)
            let m=metro.sample(p+origin,elevation:h)
            return 1+max(0,m.jobs-0.53)*1.35+(map.isWet(p) ? 4:0)+(railDeck[Self.cell(p)] != nil ? 0.8:0)
        }
        // Layered least-cost search over a chord. Each label retains the
        // incoming vector so reversals and abrupt bends cost extra.
        func route(_ a:Point,_ b:Point) -> [Point] {
            let span=simd_distance(a,b)
            if span<900 {return []}
            let n=max(4,Int(ceil(span/420))), u=unit(b-a), v=normal(u)
            let budget=min(16,n/2)
            struct Label {let p:Point; let u:Point; let cost:Double; let prev:Int}
            var layers=[[0:Label(p:a,u:u,cost:0,prev:0)]]
            for step in 1...n {
                var layer=[Int:Label]()
                let r=min(budget,step*2,(n-step)*2)
                for j in -r...r {
                    let p=a+(b-a)*(Double(step)/Double(n))+v*Double(j*230)
                    let land=step==n ? 1:price(p)
                    guard land.isFinite else {continue}
                    let y=map.ground(p)
                    for k in (j-2)...(j+2) {
                        guard let from=layers[step-1][k] else {continue}
                        let dir=unit(p-from.p)
                        let run=simd_distance(p,from.p)
                        let grade=abs(y-map.ground(from.p))/run
                        let bend=1-simd_dot(from.u,dir)
                        let mid=price((p+from.p)*0.5)
                        let cost=from.cost+run*((land+mid)*0.5+260*grade*grade)+bend*2400
                        if cost < (layer[j]?.cost ?? .infinity) {layer[j]=Label(p:p,u:dir,cost:cost,prev:k)}
                    }
                }
                if layer.isEmpty {return []}
                layers.append(layer)
            }
            var j=0, trail=[Point]()
            for layer in layers.reversed() {
                guard let label=layer[j] else {return []}
                trail.append(label.p)
                j=label.prev
            }
            trail.reverse()
            for _ in 0..<4 {
                let prior=trail
                for k in 1..<trail.count-1 {
                    let m=prior[k]*0.5+(prior[k-1]+prior[k+1])*0.25
                    if price(m).isFinite {trail[k]=m}
                }
            }
            var path=[a]
            for k in 0..<n {
                let start=trail[k], end=trail[k+1]
                let f=unit(end-trail[max(0,k-1)]), g=unit(trail[min(k+2,n)]-start)
                let l=simd_distance(start,end)
                path += bezier(start,start+f*(l/3),end-g*(l/3),end,Int(ceil(l/10))).dropFirst()
            }
            var water=0
            for k in stride(from:0,to:path.count,by:5) {
                if min(k,path.count-1-k)>20 && !price(path[k]).isFinite {return []}
                if map.isWet(path[k]) {water+=1}
            }
            if water*5>path.count/4 {return []}
            return path
        }
        func deck(_ path:[Point],_ lanes:Int,_ raised:Point?=nil) -> TrialLine {
            var levels=[Double]()
            var runs=[0.0]
            for i in 1..<path.count {runs.append(runs.last!+simd_distance(path[i],path[i-1]))}
            let total=runs.last!
            for (i,p) in path.enumerated() {
                let tip=min(runs[i],total-runs[i])
                let datum=map.ground(p)
                let v=normal(unit(path[min(i+1,path.count-1)]-path[max(i-1,0)]))
                let high=max(datum,map.ground(p+v*15),map.ground(p-v*15))
                let lift=raised.map { 10.2*fade(565,140,simd_distance(p,$0)) } ?? 0
                let h=max(high,map.waterLevel(p) ?? high,railDeck[Self.cell(p)] ?? high,streetDeck[Self.cell(p)] ?? high)
                var level = blend(datum+0.36,h+9.7+lift,fade(0,Self.approachTaper,tip))
                // Protect the deck, girders and both shoulders over water.
                // The two sweeps below propagate the climb inland.
                if stride(from:-54.0,through:54,by:18).contains(where:{
                    let q=p+v*$0
                    return map.ground(q)<Alignment.sea+1 || map.isWet(q)
                }) {
                    level=max(level,Alignment.deck+4.5+lift)
                }
                levels.append(level)
            }
            for i in 1..<levels.count {levels[i]=max(levels[i],levels[i-1]-0.047*(runs[i]-runs[i-1]))}
            for i in (0..<levels.count-1).reversed() {levels[i]=max(levels[i],levels[i+1]-0.047*(runs[i+1]-runs[i]))}
            return TrialLine(points:path,heights:levels,kind:"main",lanes:lanes,seed:planKey(path[0],map.seed))
        }
        var pairs=[(Int,Int,Double)]()
        for i in markets.indices {for j in markets.indices where j>i {
            let a=markets[i], b=markets[j], dist=simd_distance(a.p,b.p)
            if dist<5200 {continue}
            let score=(a.value+b.value)*min(1,dist/12500)/(1+dist/35000)
            pairs.append((i,j,score))
        }}
        var used=Set<Int>()
        for (i,j,_) in pairs.sorted(by:{$0.2>$1.2}) {
            let path=route(markets[i].p,markets[j].p)
            if path.isEmpty {continue}
            var trunk=deck(path,markets[i].value+markets[j].value>4.4 ? 3:2)
            if var harbour=port {
                guard let approach=harbour.land(trunk,map:map) else {continue}
                trunk=approach
                port=harbour
            }
            used=[i,j]
            lines.append(trunk)
            for k in [i,j] where markets[k].role == "district" { districtEnds.append(markets[k].p) }
            proposals.append(view(markets[i].role,path[0],lines[0].direction(0)))
            proposals.append(view(markets[j].role,path.last!,lines[0].direction(path.count-1)))
            break
        }
        guard let trunk=lines.first else {return}
        // Two unserved catchments on opposite sides can earn a second
        // through road. No prescribed crossing angle or ring position.
        var bids=[(Int,Int,Int,Double)]()
        for (i,j,_) in pairs where !used.contains(i) && !used.contains(j) {
            let a=markets[i],b=markets[j], u=unit(b.p-a.p)
            for k in stride(from:145,to:trunk.points.count-145,by:22) {
                let p=trunk.points[k], r=simd_distance(a.p,p), s=simd_distance(b.p,p)
                let skew=abs(simd_dot(trunk.direction(k),u))
                if min(r,s)<2500 || skew>0.56 || map.isWet(p) || (r+s)>1.18*simd_distance(a.p,b.p) {continue}
                let score=(a.value+b.value)/(1+(r+s)/20000+skew+simd_distance(core,p)/13000)
                bids.append((i,j,k,score))
            }
        }
        var sites=[Point]()
        for (i,j,k,_) in bids.sorted(by:{$0.3>$1.3}).prefix(48) {
            let p=trunk.points[k], a=markets[i].p,b=markets[j].p
            let n=normal(trunk.direction(k)), axis=simd_dot(b-a,n)>0 ? n : -n
            let u=unit(axis*0.62+unit(b-a)*0.38)
            let x=p-u*710, y=p+u*710
            let left=route(a,x),right=route(y,b)
            if left.isEmpty || right.isEmpty {continue}
            let central=bezier(x,x+u*470,y-u*470,y,142)
            if central.contains(where:{!price($0).isFinite}) {continue}
            var path=left+central.dropFirst()+right.dropFirst()
            for _ in 0..<5 {
                let prev=path
                for m in 18..<path.count-18 {path[m]=prev[m]*0.5+(prev[m-18]+prev[m+18])*0.25}
            }
            let crossing=left.count-1+71
            let upper=deck(path,2,p)
            if upper.heights[crossing]-trunk.heights[k]>25 {continue}
            var h=upper.heights
            // Maintain clearance even when one crossing approach has been
            // lifted by a nearby river or raised regional railway.
            for n in (crossing-9)...(crossing+9) {
                h[n]=max(h[n],trunk.heights[k]+10.2)
            }
            for n in 1..<h.count { h[n]=max(h[n],h[n-1]-0.047*simd_distance(path[n-1],path[n])) }
            for n in (0..<h.count-1).reversed() { h[n]=max(h[n],h[n+1]-0.047*simd_distance(path[n+1],path[n])) }
            var second=TrialLine(points:path,heights:h,kind:"main",lanes:2,seed:upper.seed)
            var candidate=port
            if var harbour=port {
                guard let approach=harbour.land(second,map:map) else {continue}
                second=approach
                candidate=harbour
            }
            lines.append(second)
            stack(trunk,k,second,crossing,map)
            guard lines.count == 10 else {
                lines.removeSubrange(1...)
                continue
            }
            port=candidate
            for id in [i,j] where markets[id].role == "district" { districtEnds.append(markets[id].p) }
            sites.append(p)
            proposals.append(view("stack",p,trunk.direction(k)))
            break
        }
        for id in lines.indices where lines[id].kind=="main" {
            let main=lines[id]
            var options=[(Int,Double)]()
            for k in stride(from:110,to:main.points.count-110,by:13) {
                let p=main.points[k]
                if map.isWet(p) || !price(p).isFinite || (main.heights[k]-map.ground(p))>14 {continue}
                let m=metro.sample(p+origin,elevation:map.ground(p))
                let demand=markets.map{$0.value/(1+simd_distance($0.p,p)/2200)}.reduce(0,+)
                let utility=m.density+m.jobs*0.6+demand
                if utility>0.84 {options.append((k,utility))}
            }
            for (k,_) in options.sorted(by:{$0.1>$1.1}) {
                let p=main.points[k]
                if sites.contains(where:{simd_distance($0,p)<2610}) {continue}
                let u=main.direction(k)
                let room=metro.sample(p+origin).density
                let width=room>0.65 ? 60.0:104
                // Confirm dry frontage potential. The street graph will choose
                // the actual terminals, or reject the transfer altogether.
                let v=normal(u)
                guard [-1.0,1].allSatisfy({ sign in
                    let q=p+v*sign*width
                    return !map.isWet(q) && price(q).isFinite
                }) else {continue}
                requests.append((id,p,room))
                sites.append(p)
                proposals.append(view(room>0.65 ? "tight":"diamond",p,u))
            }
            let i=main.points.count/2
            proposals.append(view("trunk",main.points[i],main.direction(i)))
        }
        excavate(tile,map)
        if let airport=tile.airport, airport.reclamation==nil {meetAirport(airport)}
        for line in lines {
            let r=line.kind=="main" ? 10.0+Double(line.lanes)*3.6:8
            for p in line.points {reserve.reserve(p,r)}
        }
    }
}
