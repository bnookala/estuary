import Foundation
import simd
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

/// Transfer the truck approaches into the same map as the public street.
/// Splitting the touched edge preserves both through movements and gives
/// the gate and each occupied service road an unambiguous route out.
extension StreetNetworkMap {
    @discardableResult
    mutating func attachQuay(_ path:[RouteSample]) -> Bool {
        guard path.count>1, let tip=path.last?.point else { return false }
        var found:Int?, gap=0.035
        for (i,e) in edges.enumerated() where e.kind != .stationDrive {
            let v=e.b-e.a
            let fraction=simd_dot(tip-e.a,v)/max(0.0001,simd_length_squared(v))
            let err=simd_distance(e.a+v*max(0,min(fraction,1)),tip)
            if err<gap { gap=err;found=i }
        }
        guard let found else {return false}
        attachStation(Route(samples:path,cost:0),at:found)
        return true
    }
}

/// Prefer a second public connection at the far end of a long warehouse
/// street. Require room beyond the last shed for a truck turn, a dry
/// profile, a square tee, and enough separation from the original gate.
extension TrialPort {
    func returnDrive(_ origin:Point, _ axis:Point, _ level:Double, _ map:Landscape,
                     _ streets:StreetNetworkMap?, usable:(Point)->Bool) -> [RouteSample]? {
        guard let streets, simd_distance(origin,gate)>105 else {return nil}
        let planner=RoutePlanner(limit:CruiseColumn.width/2-28,waterLevel:map.waterLevel,ground:map.ground)
        var bids=[(cost:Double,tip:Point,toward:Point)]()
        for e in streets.edges where e.kind == .regional || e.kind == .metro {
            let v=e.b-e.a, len=simd_length(v)
            if len<0.01 {continue}
            let u=v/len, out=Point(u.y,-u.x)
            let q=origin+axis*37
            let p=e.a+u*max(0,min(len,simd_dot(q-e.a,u)))
            let toward=simd_dot(p-origin,out)>0 ? out:-out
            let distance=simd_distance(p,origin)
            if distance<40 || distance>145 || simd_dot(p-origin,axis)<18 ||
                simd_dot(p-origin,toward)<30 || simd_dot(axis,toward) < -0.51 ||
                simd_distance(p,freightPath.last!.point)<110 { continue }
            let cost=distance+abs(simd_dot(p-q,axis))*0.65
            bids.append((cost,p,toward))
        }
        for bid in bids.sorted(by:{$0.cost<$1.cost}).prefix(12) {
            let p=bid.tip, n=bid.toward
            let reach=min(46,simd_distance(p,origin)*0.43)
            let curve=bezier(origin,origin+axis*reach,p-n*reach,p,20)
            guard curve.allSatisfy({ q in
                if map.isWet(q) {return false}
                if simd_distance(q,p)<28 {return true}
                let side=Point(axis.y,-axis.x)
                return usable(q) && usable(q+side*6) && usable(q-side*6)
            }) else { continue }
            guard let route=planner.profile(curve,start:level,end:map.ground(p)+0.44),
                route.waterLength()==0,route.samples.allSatisfy({
                    $0.level>$0.ground+0.08 && $0.level<$0.ground+2
                }) else {continue}
            return route.samples
        }
        return nil
    }
}

/// A high-volume truck gate needs room for articulated turns. Intersect
/// the divided approach, public truck route and gate with a common circle.
/// All three pavement meshes and the routing graph use these exact mouths.
struct TrialPortJunction {
    let center:Point
    let radius,height:Double
    let motorway,street,quay:Point

    func emit(_ batch:inout CivicBatch, _ clear:inout Clearing, _ d:inout Directory) {
        let inner=radius-15
        func disc(_ r:Double,_ bottom:Double,_ h:Double,_ color:Int) {
            batch.add("drum",center,height+bottom,0,2*r,h,2*r,color)
        }
        disc(radius+0.65,-5,4.95,0x98978e)
        disc(radius,-0.09,0.13,0x4c5458)
        disc(inner+2.9,0.04,0.11,0xb2aea2)
        disc(inner+2.3,0.15,0.07,0x908879)
        disc(inner,0.22,0.23,0xc1baaa)
        disc(inner-0.8,0.45,0.08,0x758356)
        clear.reserve(center,radius+5)
        let mid=radius-6.1
        let count=Int(2*Double.pi*mid/5)
        let ends=[motorway,street,quay]
        let angles=ends.map{atan2($0.y-center.y,$0.x-center.x)}
        var vertices=[Point]()
        for t in (angles+(0..<count).map { Double($0)*2*Double.pi/Double(count)-Double.pi }).sorted() {
            let u=Point(cos(t),sin(t))
            let p=center+u*mid
            vertices.append(p)
            if let i=angles.firstIndex(of:t) {
                d.streetNetwork?.append(ends[i],p,.stationDrive)
            } else {
                batch.add("surface",p,height+0.09,t,0.22,1,2.35,0xeae6d6)
            }
        }
        if let start=vertices.first {
            for (a,b) in zip(vertices,vertices.dropFirst()+[start]) {
                d.streetNetwork?.append(a,b,.stationDrive)
            }
        }
        for i in 0..<3 {
            let theta=Double(i)*Double.pi*2/3
            let p=center+Point(cos(theta),sin(theta))*(inner-3.0)
            batch.add("streetLamp",p,height+0.51,theta,1.3,1.08,1,0xffe6c4,77,1)
        }
    }
}

extension TrialPort {
    /// Measure approach directions far enough behind the original gate
    /// to disregard its turn onto the straight weighbridge. Redistribute
    /// an acute pair of arms, giving the slower feeder the larger bend.
    static func spread(_ fast:Double,_ slow:Double,_ lanes:Int) -> (Double,Double) {
        let limit=Double.pi*0.53
        let gap=1.05+Double(lanes)*0.066
        let sign=slow<fast ? -1.0:1.0
        let a=sign*min(limit,max(-limit,fast))
        let b=sign*min(limit,max(-limit,slow))
        let shared=min(limit-gap,max(-limit,a-max(0,gap-(b-a))*0.37))
        return (sign*shared,sign*min(limit,max(b,shared+gap)))
    }

    /// A failed bid leaves the quay served by its original truck link.
    /// The planner can then try another corridor instead of forcing a drop.
    mutating func land(_ road:TrialLine, map:Landscape) -> TrialLine? {
        guard road.points.count>2,road.heights.count==road.points.count else {return nil}
        let reverse=simd_distance_squared(road.points[0],gate)>0.01
        if reverse && simd_distance_squared(road.points.last!,gate)>0.01 {return road}
        var path=road.points, heights=road.heights
        if reverse {path.reverse();heights.reverse()}
        let radius=20+Double(road.lanes)*3
        guard let join=path.firstIndex(where:{simd_distance($0,gate)>238}),
              join>1, join+1<path.count, simd_dot(path[join]-gate,inland) > -30,
              simd_distance_squared(path[join+1],path[join-1])>0.01,
              let far=freightPath.last, freightPath.count>1, far.distance>radius+22 else {return nil}
        let t=freightPath.firstIndex(where:{$0.distance>=150}) ?? freightPath.count-1
        guard t>0,simd_distance_squared(freightPath[t].point,freightPath[t-1].point)>0.01 else {return nil}
        func angle(_ p:Point)->Double {
            atan2(simd_dot(p-gate,axis),simd_dot(p-gate,inland))
        }
        func unit(_ theta:Double)->Point {axis*sin(theta)+inland*cos(theta)}
        let (fast,slow)=Self.spread(angle(path[join]),angle(freightPath[t].point),road.lanes)
        let u=unit(fast), v=unit(slow)
        let highway=gate+u*(radius-7)
        let apron=gate-inland*(radius-4)
        let street=gate+v*(radius-4)
        var datum=gateLevel+0.42
        for i in 0..<20 {
            let dir=unit(Double(i)*Double.pi/10)
            datum=max(datum,map.ground(gate+dir*radius)+0.23)
        }
        guard abs(datum-0.1-level)<(76-radius)*Alignment.road.grade else {return nil}
        let junction=TrialPortJunction(center:gate,radius:radius,height:datum,
                                       motorway:highway,street:street,quay:apron)
        // Regrade the final spans using distance from the circulating road.
        // In particular, the sea-clearance envelope for a *nearby* shoreline
        // may have lifted the old terminus several metres into the air.
        let root=path[join], run=simd_distance(root,highway)
        let end=simd_normalize(path[join+1]-path[join-1])
        let curve=bezier(highway,highway+u*(run*0.30),root-end*(run*0.34),root,join)
        path.replaceSubrange(0...join,with:curve)
        let grade=0.063
        var distance=0.0
        heights[0]=datum
        let width=Double(road.lanes)*3.6+4.4
        for i in 1..<path.count {
            let step=simd_distance(path[i-1],path[i])
            guard step>0.01 else {return nil}
            distance+=step
            let axis=simd_normalize(path[i]-path[i-1]), n=Point(axis.y,-axis.x)
            let p=path[i]
            let low=max(map.ground(p),map.ground(p-n*width),map.ground(p+n*width))+0.32
            let cap=heights[i-1]+grade*step
            let original=heights[i]
            let target=max(low,original)
            heights[i]=min(cap,max(heights[i-1]-grade*step,target))
            guard heights[i]>low-0.32 else {return nil}
            if heights[i]<Alignment.deck && [p,p-n*width,p+n*width].contains(where:{map.isWet($0)}) {return nil}
            if i>join && heights[i]==original {break}
        }
        // A level mouth allows both carriageways to meet the apron. Raise
        // adjoining spans back toward the upstream profile, limiting grade.
        for i in (1..<join).reversed() {
            heights[i]=max(heights[i],heights[i+1]-grade*simd_distance(path[i],path[i+1]))
        }
        if reverse {path.reverse();heights.reverse()}

        let anchor=freightPath[t].point
        let tangent=simd_normalize(anchor-freightPath[t-1].point)
        let reach=simd_distance(anchor,street)
        let neck=bezier(street,street+v*(0.41*reach),anchor-tangent*(0.36*reach),anchor,
                        max(2,Int(ceil(reach/5))))
        let points=neck+freightPath.dropFirst(t+1).map(\.point)
        var truck=[RouteSample]()
        var runTo=0.0
        for (i,p) in points.enumerated() {
            if i>0 {runTo+=simd_distance(p,points[i-1])}
            let ground=map.ground(p)
            let level=i==0 ? datum:i<neck.count-1 ? ground+0.6:freightPath[t+i-neck.count+1].level
            truck.append(RouteSample(point:p,distance:runTo,ground:ground,level:level,water:false,creek:false))
        }
        for i in 1..<truck.count {
            let delta=(truck[i].distance-truck[i-1].distance)*Alignment.road.grade
            truck[i].level=min(truck[i-1].level+delta,max(truck[i].level,truck[i-1].level-delta))
        }
        for i in (1..<truck.count-1).reversed() {
            let delta=(truck[i+1].distance-truck[i].distance)*Alignment.road.grade
            truck[i].level=max(truck[i].level,truck[i+1].level-delta)
        }
        guard abs(truck.last!.level-far.level)<0.01,
              truck.prefix(neck.count).allSatisfy({$0.level>$0.ground && !map.isWet($0.point)}) else {return nil}
        self.junction=junction
        freightPath=truck
        if ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] != nil {
            print("PORTLANDING",map.seed,"arc",Int(abs(fast-slow)*180/Double.pi),"regraded",Int(distance))
        }
        return TrialLine(points:path,heights:heights,kind:road.kind,lanes:road.lanes,seed:road.seed)
    }
}
