import Foundation
import simd

/// Sidewalks inherit the street graph's actual junctions. Shortcuts use
/// separate edges, so introducing a walk through a block cannot let cars
/// cut across it. The shared integer keys also weld adjacent tile clips.
struct TrialPaths {
    private(set) var footways=[StreetNetworkMap.Edge]()
    private(set) var cycleways=[StreetNetworkMap.Edge]()

    func route(_ a:Point,_ b:Point,streets:StreetNetworkMap,cycling:Bool=false)->[Point]? {
        var paths=StreetNetworkMap(regional:[])
        for edge in streets.edges where edge.kind != .regional {
            paths.append(edge.a,edge.b,edge.kind)
        }
        // Cycling is allowed on local streets. Walking is allowed on the
        // independent paths as well. Street centrelines represent sidewalks
        // at routing scale rather than individual kerb ramp coordinates.
        if !cycling {
            for e in footways {paths.append(e.a,e.b,.connector)}
        }
        return paths.route(from:a,to:b)
    }

    /// Agree on a cross section for a run, not an isolated patch of paint.
    /// Where a protected lane fits, the road timetable gives up the outer
    /// lane. Bridges and arterial transitions retain their vehicle lanes.
    init(_ tile:CruiseColumn,_ map:Landscape,_ graph:CitySurvey.Graph,_ widths:[Double],
         streets:StreetNetworkMap, mouths:StreetMouths, skip:Set<Int>, access:(Point)->Double,
         motor:inout [Double],views:inout [TrialPlan.View]) {
        var runs=[Int:Double](), pressure=[Int:Double](), first=[Int:Point]()
        for (i,e) in graph.segments.enumerated() where !e.footpath {
            guard widths[i]>=12.5,widths[i]<15.1,!skip.contains(e.road),
                  !streets.reservedApproach(i) else {continue}
            let length=simd_distance(e.a,e.b)
            guard length>1 else {continue}
            runs[e.road,default:0]+=length
            if first[e.road]==nil || length>94 {
                let p=(e.a+e.b)/2
                first[e.road]=p
                let f=tile.metro.sample(p+tile.origin,elevation:map.ground(p))
                let requests=0.54*f.density+0.31*f.jobs+0.35*access(p)
                pressure[e.road]=max(pressure[e.road] ?? 0,requests)
            }
        }
        var bikeScore=0.0,walkScore=0.0, walk:TrialPlan.View?, bike:TrialPlan.View?
        for (i,e) in graph.segments.enumerated() {
            if !e.footpath && (widths[i]<12.5 || widths[i]>=15.1 || streets.reservedApproach(i) ||
                (runs[e.road] ?? 0)<215 || (pressure[e.road] ?? 0)<0.47) {continue}
            guard let (a,b)=StreetNetworkMap.clip(e.a,e.b) else {continue}
            let p=(a+b)/2, len=simd_distance(a,b)
            guard len>0.2 else {continue}
            let axis=(b-a)/len
            let yaw=atan2(axis.y,axis.x)
            if e.footpath {
                if mouths.repeatsSidewalk(e.a,e.b) {continue}
                let l=mouths.footwayInset(e.a,toward:e.b)
                let r=mouths.footwayInset(e.b,toward:e.a)
                guard simd_distance(e.a,e.b)>l+r+0.5 else {continue}
                footways.append(.init(a,b,.connector))
                let score=min(170,len)*(1+access(p))
                if score>walkScore {
                    walkScore=score
                    walk = .init(name:"walk",point:p+tile.origin,datum:map.ground(p),angle:yaw)
                }
            } else {
                let cut=mouths.cut(e.a,toward:e.b,width:widths[i])
                let end=mouths.cut(e.b,toward:e.a,width:widths[i],atEnd:true)
                guard max(cut.taper,end.taper)<0.25 else {continue}
                motor[i]=widths[i]-4.2
                cycleways.append(.init(a,b,.metro))
                let score=min(180,len)*(0.3+access(p))
                if score>bikeScore {
                    bikeScore=score
                    bike = .init(name:"cycle",point:p+tile.origin,datum:map.ground(p),angle:yaw)
                }
            }
        }
        views += [walk,bike].compactMap{$0}
        if ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] != nil {
            print("PATHS",map.seed,tile.key,tile.row,"walks",footways.count,"cycle",cycleways.count)
        }
    }
}
