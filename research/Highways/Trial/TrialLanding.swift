import Foundation
import simd

extension TrialWater {
    /// Index the actual through streets. A curb at the end of a lane is
    /// visually attractive from the water, but strands a bus on arrival.
    struct Streets {
        private var roads=[RegionIndex:[StreetNetworkMap.Edge]]()
        private var courts=[RegionIndex:[Point]]()
        static func cell(_ p:Point)->RegionIndex {RegionIndex(Int(floor(p.x/140)),Int(floor(p.y/140)))}
        init(_ streets:StreetNetworkMap?,shore:[Site]) {
            guard let streets,!shore.isEmpty else {return}
            var near=Set<RegionIndex>()
            for site in shore {
                let c=Self.cell(site.edge.coast)
                for x in -3...3 {for z in -3...3 {near.insert(c &+ RegionIndex(x,z))}}
            }
            for court in streets.turningCourts {
                courts[Self.cell(court.center),default:[]].append(court.center)
            }
            var degree=[Point:Int]()
            var active=[StreetNetworkMap.Edge]()
            for e in streets.edges where e.kind != .stationDrive {
                guard near.contains(Self.cell(e.a)) || near.contains(Self.cell(e.b)) else {continue}
                degree[e.a,default:0]+=1
                degree[e.b,default:0]+=1
                active.append(e)
            }
            for e in active where degree[e.a,default:0]>=2 && degree[e.b,default:0]>=2 {
                let steps=max(1,Int(ceil(simd_distance(e.a,e.b)/95)))
                var last:RegionIndex?
                for i in 0...steps {
                    let c=Self.cell(e.a+(e.b-e.a)*(Double(i)/Double(steps)))
                    if last != c {roads[c,default:[]].append(e);last=c}
                }
            }
        }
        func through(_ p:Point)->Bool {
            let c=Self.cell(p)
            var found=false
            for i in -1...1 {for j in -1...1 {
                let cell=c &+ RegionIndex(i,j)
                if courts[cell]?.contains(where:{simd_distance(p,$0)<52}) == true {return false}
                if found {continue}
                for e in roads[cell] ?? [] {
                    let delta=e.b-e.a
                    let t=max(0,min(1,simd_dot(p-e.a,delta)/simd_length_squared(delta)))
                    if simd_distance(p,e.a+delta*t)<10 {found=true;break}
                }
            }}
            return found
        }
    }

    // Validate the continuous public strip against pre-berth reservations.
    // Keep the service sheds, the decayed pier barrier and moving ships out
    // of this strip. Later landscaping will see the same reservation.
    static func join(_ coast:[Waterfront.Reach],_ map:Landscape,_ center:Point,_ radius:Double,
                     blocked:(Point)->Bool)->[Waterfront.Reach] {
        coast.filter { e in
            guard simd_distance(center,e.coast)<radius+e.length/2 else {return false}
            let a=max(Alignment.sea,map.waterPlane(e.a)),b=max(Alignment.sea,map.waterPlane(e.b))
            return abs(a-b)<0.05*e.length && PierHead.dry(e.a,e.b,inland:e.inland,deck:(a+b)/2+1.55,
                rise:b-a,water:map.waterLevel,ground:map.ground,blocked:blocked)
        }
    }
}
