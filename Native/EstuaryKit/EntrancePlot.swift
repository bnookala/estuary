import simd

/// A private garden is surveyed in the same frame as the door. Its turf
/// stops under the walk, with a separate mulched bed for each planted side.
struct EntrancePlot:Equatable {
    let center:Point
    let width, depth, start, rise, bank:Double
    let tint:Int
    let bed:Bool

    func emit(yaw:Double,level:Int,to batch:inout CivicBatch) {
        batch.add("surface",center,start,yaw,width,1,depth,tint,bed ? 78:4,level,rise:rise,bank:bank)
    }

    static func fit(shrubs:[EntranceGarden.Shrub], front:Point, axis:Point, halfWidth:Double,
                    gap:Double, landing:Double, seed:UInt32, ground:(Point)->Double,
                    blocked:(Point)->Bool, paved:(Point)->Bool, title:StreetCourt.Interval? = nil,
                    row:UInt32? = nil) -> [Self] {
        guard !shrubs.isEmpty || row != nil, gap>=3, halfWidth>landing/2 else { return [] }
        let inward = Point(-axis.y,axis.x)
        // A gap includes 35 cm of overlap under the footway. The beds
        // themselves must remain back from both the lot line and the curb.
        let reach = gap-0.35
        var plots = [Self]()
        func plot(_ left:Double,_ right:Double,_ near:Double,_ far:Double,_ tint:Int,bed:Bool) {
            let w = right-left, d = far-near
            guard w>0.55, d>0.55 else { return }
            let center = front+axis*((left+right)/2)-inward*((near+far)/2)
            let dx = axis*(w/2), dz = inward*(d/2)
            let base = ground(center)
            let bank = ground(center+dx)-ground(center-dx)
            let rise = ground(center+dz)-ground(center-dz)
            guard hypot(bank/w,rise/d)<=0.055 else { return }
            // Keep the whole panel on one terrain plane. Test the space
            // between shrubs and the bare margins, not only the roots.
            let nx = Int(ceil(w/(bed ? 0.6:1.6))), nz = Int(ceil(d/(bed ? 0.6:1.2)))
            for i in 0...nx {
                let x = Double(i)/Double(nx)-0.5
                let row = center+axis*(x*w)
                for j in 0...nz {
                    let z = Double(j)/Double(nz)-0.5
                    let q = row+inward*(z*d), y = ground(q)
                    guard y>0.65, abs(y-(base+bank*x+rise*z))<0.028,
                          !blocked(q), !paved(q) else { return }
                }
            }
            let lift = bed ? 0.128:0.065
            plots.append(.init(center:center,width:w,depth:d,start:base+lift-rise/2,
                               rise:rise,bank:bank,tint:tint,bed:bed))
        }
        // The two titles can meet even when the buildings are different
        // widths. Clip the wings independently at the original lot lines.
        // Leave lengthy side alleys alone and retry just the wall width
        // when a corner or a crossing prevents a full-width garden.
        let grass = [0x788e52,0x738c53,0x7c9155,0x70894c][Int(((row ?? seed)>>3)&3)]
        if let title, title.lo <= -halfWidth, title.hi>=halfWidth,
           title.width>2*halfWidth+0.05 {
            let left = title.lo >= -halfWidth-6 ? title.lo : -halfWidth
            let right = title.hi<=halfWidth+6 ? title.hi : halfWidth
            if right-left>2*halfWidth+0.05 { plot(left,right,0,reach,grass,bed:false) }
        }
        if plots.isEmpty { plot(-halfWidth,halfWidth,0,reach,grass,bed:false) }
        for side in [-1.0,1.0] {
            var lo = halfWidth, hi = 0.0, near = reach, far = 0.0, count = 0
            for shrub in shrubs {
                let offset = shrub.point-front, x = simd_dot(offset,axis)*side
                guard x>0 else { continue }
                let d = -simd_dot(offset,inward), r = shrub.spread*0.51+0.34
                lo = min(lo,x-r)
                hi = max(hi,x+r)
                near = min(near,d-r)
                far = max(far,d+r)
                count += 1
            }
            guard count>=2 else { continue }
            lo = max(lo,landing/2+0.2)
            hi = min(hi,halfWidth-0.12)
            let mulch = seed & 64 == 0 ? 0x725841:0x634d3b
            plot(side<0 ? -hi:lo,side<0 ? -lo:hi,max(0.1,near),min(far,reach-0.25),mulch,bed:true)
        }
        return plots
    }
}
