import Foundation
import simd

/// Transfer sheds are beside the loading loop, not in the station forecourt.
/// Leave a quieter margin around this industry before surveying homes. At a
/// terminal, include the additional reach of the switching lead beyond the pad.
extension RegionalRail {
    func workingEdge(_ p:Point, margin:Double=0) -> Bool {
        for (i,s) in stops.enumerated() where s.freight {
            let delta=p-s.p
            let x=simd_dot(delta,s.axis), z=simd_dot(delta,s.side)
            let end=(x<0 && i==0) || (x>=0 && i==stops.count-1)
            let overrun=end ? 108.0:0
            let dx=max(0,abs(x)-s.half-overrun)
            let dz=max(0,abs(z-86)-59)
            if hypot(dx,dz)<144+margin {return true}
            if end && abs(x)>s.half-30 {
                let side=abs(x)-s.half-78
                if hypot(side,z+24)<169+margin {return true}
            }
        }
        return false
    }
}

struct TrialRibbonParcel {
    let site:Directory.Stop
    let fabric:Fabric
    let form:RoadForm
    let p,gate:Point
    let w,d,yaw:Double
    let floors,yard:Int
    let shops:Bool
    let style:String
}

/// A road landing in the middle of a block can replace a fifth leg entering
/// a junction at an acute angle. Keep the old alternatives in reserve when
/// a new tee would hit buildings, exceed grades or sever access.
enum TrialStationLanding {
    static func options(_ edge:StreetNetworkMap.Edge, origin:Point, projection:Point) -> [Point] {
        let delta=edge.b-edge.a, length=simd_length(delta)
        guard length>=61 else {return [projection,edge.a,edge.b]}
        let u=delta/length
        let d=simd_dot(projection-edge.a,u)
        var result=[Point]()
        let inset=min(length*0.42,40)
        for along in [min(length-inset,max(inset,d)),length/2] {
            let p=edge.a+u*along
            if result.allSatisfy({simd_distance($0,p)>1}) {result.append(p)}
        }
        if result.allSatisfy({simd_distance($0,projection)>1}) {result.append(projection)}
        return result+[edge.a,edge.b]
    }
    static func cost(_ edge:StreetNetworkMap.Edge, origin:Point, endpoint:Point) -> Double {
        let near=min(simd_distance(endpoint,edge.a),simd_distance(endpoint,edge.b))
        let skew=abs(simd_dot(simd_normalize(endpoint-origin),simd_normalize(edge.b-edge.a)))
        return simd_distance(origin,endpoint)+max(0,32-near)*2.25+skew*skew*38
    }
}

/// Carry a surveyed urban avenue through a dry town approach. Avoid inserting
/// a short median and two abrupt lane changes between the collector and town.
/// Reserve wide bridge and motorway sections for their original purposes.
enum TrialTownGateway {
    static func avenue(_ route:Route, atStart:Bool, tile:CruiseColumn?) -> Bool {
        guard let tile, tile.procedural, route.length>=410 else {return false}
        let samples=route.samples
        var demand=0.0, count=0
        for i in samples.indices {
            let sample=samples[atStart ? i:samples.count-1-i]
            let remaining=atStart ? sample.distance:route.length-sample.distance
            if remaining>410 {break}
            guard !sample.water, !sample.creek, abs(sample.level-sample.ground)<1.1 else {return false}
            let density=tile.metro.sample(tile.origin+sample.point,elevation:sample.ground).density
            demand+=density;count+=1
            if remaining>340 && density<=0.26 {return false}
        }
        return count>0 && demand/Double(count)>0.26
    }
}
