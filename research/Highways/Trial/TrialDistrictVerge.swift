import Foundation
import simd

extension TrialPlan {
    /// The retaining cap ends 1.5 m outside the cut. Use the narrow
    /// strip before the foundation setback for clipped hedge runs.
    /// Break each run where a bridge, pavement or approach passes through.
    func plantCut(_ map:Landscape, _ kit:inout CivicBatch, _ mask:inout PlantingMask,
                  _ occupied:inout TrialLotMask) -> Int {
        guard let cut else {return 0}
        let u=cut.u,v=Point(-u.y,u.x),yaw=atan2(u.y,u.x)
        var length=0
        for side in [-1.0,1] {
            let outward=v*side
            let start=cut.p+outward*(cut.width+2.25)
            var rng=CitySurvey.Random(state:planKey(start,map.seed))
            let shade=rng.draw()<0.5 ? 0x4c6e36:0x5c763a
            let height=1.62+0.48*rng.draw()
            var group=0
            for j in stride(from:-cut.run+3,through:cut.run-3,by:3) {
                let p=start+u*j
                let blocked=[p-1.55*u,p,p+1.55*u].contains { q in
                    walls.contains(q) || walls.contains(q+outward*0.7) ||
                    walls.contains(q-outward*0.7) || map.isWet(q)
                }
                if blocked {group=0;continue}
                let h=map.ground(p)
                let slope=map.ground(p+1.5*u)-map.ground(p-1.5*u)
                let top=height+rng.draw()*0.14
                kit.add("block",p,h-0.26,yaw,3.01,top,1.28,shade,0,bank:slope)
                let extent=simd_abs(u)*1.52+simd_abs(v)*0.7
                mask.reserve(p-extent,p+extent)
                length+=3
                group+=1
                // On a wider strip, repeat a second row of small trees
                // back from the wall, set away from the bridge corners.
                if group<4 || (group-4)%4 != 0 {continue}
                let q=p+outward*5.4
                if occupied.contains(q) || walls.contains(q) || map.isWet(q) {continue}
                let tree=5.9+2*rng.draw()
                kit.add("crown",q,map.ground(q)-0.32,yaw,4.7,tree,4.7,0x557538,9)
                mask.reserve(q-2.6,q+2.6)
                occupied.reserve(q-2.6,q+2.6)
            }
        }
        return length
    }
}
