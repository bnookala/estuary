import simd

/// A private garden is surveyed in the same frame as the door. Its turf
/// stops under the walk, with a separate mulched bed for each planted side.
struct EntrancePlot:Equatable {
    let center:Point
    let width, depth, start, rise, bank:Double
    let tint:Int
    let bed:Bool
    var stone = false
    var curb = Point.zero
    var stepping = false

    func emit(yaw:Double,level:Int,to batch:inout CivicBatch) {
        // Only a front lawn has a sidewalk at -Z and a foundation at +Z.
        // Keep shared turf meshes and mulch unmarked in World.metal.
        batch.add("surface",center,start,yaw,width,1,depth,tint,bed ? 78:stone ? 52:4,level,
                  rise:rise,bank:bank,trim:stone ? SIMD2<Float>(curb):.zero,
                  phase:bed ? 0:stepping ? -3:stone ? -2:-1)
    }

    static func fit(shrubs:[EntranceGarden.Shrub], front:Point, axis:Point, halfWidth:Double,
                    gap:Double, landing:Double, seed:UInt32, ground:(Point)->Double,
                    blocked:(Point)->Bool, paved:(Point)->Bool, title:StreetCourt.Interval? = nil,
                    row:UInt32? = nil, bedsOnly:Bool = false) -> [Self] {
        guard !shrubs.isEmpty || row != nil, gap>=3, halfWidth>landing/2 else { return [] }
        if let title, title.lo > -halfWidth || title.hi < halfWidth { return [] }
        let inward = Point(-axis.y,axis.x)
        // A gap includes 35 cm of overlap under the footway. The beds
        // themselves must remain back from both the lot line and the curb.
        let reach = gap-0.35
        var plots = [Self]()
        // A narrower panel changes the sample spacing. Never step over a
        // crossing already found on an earlier pass over the same depth.
        var excluded = [(x:Double,depth:Double)]()
        var touchesCurb = false
        func plot(_ left:Double,_ right:Double,_ near:Double,_ far:Double,_ tint:Int,bed:Bool) {
            let w = right-left, d = far-near
            guard w>0.55, d>0.55 else { return }
            if !bed && excluded.contains(where:{
                $0.depth<=far+0.001 && left-0.001 <= $0.x && $0.x <= right+0.001
            }) { return }
            let center = front+axis*((left+right)/2)-inward*((near+far)/2)
            let dx = axis*(w/2), dz = inward*(d/2)
            let base = ground(center)
            let bank = ground(center+dx)-ground(center-dx)
            let rise = ground(center+dz)-ground(center-dz)
            guard hypot(bank/w,rise/d)<=0.055 else { return }
            // Keep the whole panel on one terrain plane. Test the space
            // between shrubs and the bare margins, not only the roots.
            let nx = Int(ceil(w/(bed ? 0.6:1.6))), nz = Int(ceil(d/(bed ? 0.6:1.2)))
            // Both halves meet under the walk. Check its centre line
            // explicitly when an off-centre title would skip that column.
            let middle = left<0 && right>0 && (left != -right || nx%2 != 0)
            for i in (middle ? -1:0)...nx {
                let x = i<0 ? -(left+right)/(2*w) : Double(i)/Double(nx)-0.5
                let row = center+axis*(x*w)
                for j in 0...nz {
                    let z = Double(j)/Double(nz)-0.5
                    let q = row+inward*(z*d), y = ground(q)
                    let occupied = y<=0.65 || blocked(q)
                    if occupied || paved(q) {
                        if !bed {
                            excluded.append(((left+right)/2+x*w,far-d*Double(j)/Double(nz)))
                            if j==0 && !occupied { touchesCurb = true }
                        }
                        return
                    }
                    guard abs(y-(base+bank*x+rise*z))<0.028 else { return }
                }
            }
            let lift = bed ? 0.128:0.065
            plots.append(.init(center:center,width:w,depth:d,start:base+lift-rise/2,
                               rise:rise,bank:bank,tint:tint,bed:bed))
        }
        var singleSide = false
        if !bedsOnly {
            // The two titles can meet even when the buildings are different
            // widths. Clip the wings independently at the original lot lines.
            // A crossing in one wing need not cost the other its garden.
            // Prefer the wider extension where only one fits the terrain.
            let grass = [0x788e52,0x738c53,0x7c9155,0x70894c][Int(((row ?? seed)>>3)&3)]
            if let title, title.width>2*halfWidth+0.05 {
                let left = title.lo >= -halfWidth-6 ? title.lo : -halfWidth
                let right = title.hi<=halfWidth+6 ? title.hi : halfWidth
                if right-left>2*halfWidth+0.05 { plot(left,right,0,reach,grass,bed:false) }
                if plots.isEmpty && left < -halfWidth && right>halfWidth {
                    let first = -left>=right
                    plot(first ? left : -halfWidth,first ? halfWidth : right,0,reach,grass,bed:false)
                    if plots.isEmpty {
                        plot(first ? -halfWidth : left,first ? right : halfWidth,0,reach,grass,bed:false)
                    }
                }
            }
            if plots.isEmpty { plot(-halfWidth,halfWidth,0,reach,grass,bed:false) }
            // Split on the walking line to hide a change of bank. On a
            // skew street the walk laps the farther curb. Try a small
            // setback independently on each side, resurveying the entire
            // rectangle each time. Leave at least 85% of the lawn depth.
            if plots.isEmpty && halfWidth>=3 {
                func half(_ lo:Double,_ hi:Double) {
                    let before = plots.count
                    plot(lo,hi,0,reach,grass,bed:false)
                    if plots.count==before && touchesCurb {
                        plot(lo,hi,0,reach-0.2,grass,bed:false)
                        if plots.count==before {
                            plot(lo,hi,0,reach-min(0.7,reach*0.15),grass,bed:false)
                        }
                    }
                }
                half(-halfWidth,0)
                half(0,halfWidth)
                singleSide = plots.count==1
                CourtEdge.survey(&plots,front:front,axis:axis,half:halfWidth,
                                 ground:ground,blocked:blocked,paved:paved)
            }
        }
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
        // A lone grass rectangle repeated on the outside of every bend
        // looks like an alternating strip of pavement. Keep it only if
        // it actually supports an accepted planting bed on this side.
        if singleSide, let lawn = plots.first, !plots.contains(where:{ bed in
            let delta = bed.center-lawn.center
            return bed.bed && abs(simd_dot(delta,axis))+bed.width/2<=lawn.width/2+0.001 &&
                abs(simd_dot(delta,inward))+bed.depth/2<=lawn.depth/2+0.001
        }) { plots.removeFirst() }
        return plots
    }
}
