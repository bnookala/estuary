import Foundation
import simd

/// Receivers for viaduct noise screens. Index occupied housing beside the
/// road, so a park, yard or unbuilt block alone never generates a screen.
struct TrialRoadside {
    private struct Home {
        let center:Point
        let roof,radius:Double
    }
    private var homes=[RegionIndex:[Home]]()
    private func cell(_ p:Point)->RegionIndex {
        RegionIndex(Int(floor(p.x/96)),Int(floor(p.y/96)))
    }
    mutating func record(_ p:Point,roof:Double,width:Double,depth:Double) {
        let key=cell(p)
        homes[key,default:[]].append(Home(center:p,roof:roof,radius:min(23,hypot(width,depth)/2)))
    }
    var empty:Bool { homes.isEmpty }

    /// Measure one outside edge independently of the opposite carriageway.
    /// A cluster of low homes and a single close apartment block can each
    /// justify screening. Buildings well below the deck have less weight.
    func exposure(_ curb:Point,_ normal:Point,_ level:Double)->Double {
        let key=cell(curb)
        var score=0.0
        for i in -1...1 { for j in -1...1 {
            guard let group=homes[key &+ RegionIndex(i,j)] else {continue}
            for home in group {
                let delta=home.center-curb
                guard simd_dot(delta,normal)>0, simd_length_squared(delta)<96*96 else {continue}
                let range=max(0,simd_length(delta)-home.radius)
                let floors=min(2.2,max(0,(home.roof-level+18)/16))
                score += max(0,1-range/74)*floors
            }
        }}
        return score
    }
}
