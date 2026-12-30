import simd

/// A short planting bed can fit by a porch even when a lawn cannot
/// span the plot. Confine it to the building's own frontage and apron.
struct HomeBorder: Equatable {
    let center:Point
    let width, depth, start, rise, bank:Double
    let key:UInt32

    private func rootOffset(_ axis:Point) -> Point {
        let direction = width>depth ? axis:Point(-axis.y,axis.x)
        return direction*((max(width,depth)-1.51)/2)
    }

    static func fit(home:SiteModel, front:Point, axis:Point, gap:Double,
                    grant:StreetCourt.Interval, parcel:[BlockFrontage.Wall],
                    paving:PavementSetbacks, ground:(Point)->Double,
                    blocked:(Point)->Bool) -> Self? {
        // Keep some frontages open. Derive variation from the house alone
        // so a neighbouring vacancy cannot move the plants or alter a roof.
        let key = planKey(.zero,home.seed ^ 0x69b142e7)
        guard key & 7 < 3, gap>=5.2, home.width>=8,
              home.entryX-0.825>=grant.lo, home.entryX+0.825<=grant.hi else { return nil }
        let inward = Point(-axis.y,axis.x)
        let side = key & 8 == 0 ? -1.0:1.0
        func bed(_ sign:Double) -> Self? {
            // Work outwards from the edge of the walk. Both garage sizes
            // shift the living wing's centre by half the width of the bay.
            let inner = sign*home.entryX+1.35
            var outer = min(home.width/2,sign<0 ? -grant.lo:grant.hi)-0.42
            if let garage = home.garageX, sign*(garage-home.entryX)>0 {
                outer = min(outer,sign*garage-max(2.2,abs(home.entryX)+0.30))
            }
            let span = outer-inner
            // The walk overlaps the sidewalk by 35 cm. Leave another
            // 2.65 m for the curbside hedge and a gap behind it.
            let reach = gap-3
            let alongWalk = (span<2.65 || key & 16 != 0) && reach>=3.15
            let length = min(alongWalk ? reach-0.5:span,2.75+0.25*Double((key>>5)&3))
            let w = alongWalk ? 1.68:length, d = alongWalk ? length:1.68
            guard length>=2.65, span>=w else { return nil }
            let x = sign*(inner+w/2+(alongWalk ? 0:min(1.2,(span-w)/2)))
            let center = front+axis*x-inward*(0.5+d/2)
            let dx = axis*(w/2), dz = inward*(d/2)
            for edge in parcel {
                let corner = abs(simd_dot(dx,edge.inward))+abs(simd_dot(dz,edge.inward))
                if simd_dot(center-edge.a,edge.inward)-corner<edge.margin { return nil }
            }
            let pad = PavementSetbacks.Pad(center:center,width:w,depth:d)
            guard let fit = paving.fit(pad,along:axis), fit.width==w, fit.depth==d else { return nil }
            let y = ground(center)
            let rise = ground(center+dz)-ground(center-dz)
            let bank = ground(center+dx)-ground(center-dx)
            guard hypot(bank/w,rise/d)<=0.055 else { return nil }
            // Keep the whole mulch panel clear, including between roots.
            let nx = alongWalk ? 2:4, nz = alongWalk ? 4:2
            for i in 0...nx {
                let u = Double(i)/Double(nx)-0.5
                for j in 0...nz {
                    let v = Double(j)/Double(nz)-0.5
                    let p = center+axis*(u*w)+inward*(v*d), h = ground(p)
                    guard h>0.65, abs(h-y-bank*u-rise*v)<0.025, !blocked(p) else { return nil }
                }
            }
            let panel = Self(center:center,width:w,depth:d,start:y+0.145-rise/2,
                             rise:rise,bank:bank,key:key)
            let offset = panel.rootOffset(axis)
            for sign in [-1.0,1.0] {
                let q = center+offset*sign, h = ground(q)
                let grade = bank*simd_dot(offset,axis)/w+rise*simd_dot(offset,inward)/d
                guard h>0.65, abs(h-y-grade*sign)<0.025, !blocked(q) else { return nil }
            }
            return panel
        }
        return bed(side) ?? bed(-side)
    }

    static func emit(home:SiteModel, front:Point, axis:Point, gap:Double,
                     grant:StreetCourt.Interval, parcel:[BlockFrontage.Wall],
                     paving:PavementSetbacks, ground:(Point)->Double,
                     blocked:(Point)->Bool, to batch:inout CivicBatch) {
        guard let bed = fit(home:home,front:front,axis:axis,gap:gap,grant:grant,parcel:parcel,
                            paving:paving,ground:ground,blocked:blocked) else { return }
        let yaw = atan2(axis.y,axis.x)
        let mulch = bed.key & 128 == 0 ? 0x785943:0x634d3b
        batch.add("surface",bed.center,bed.start,yaw,bed.width,1,bed.depth,mulch,78,2,
                  rise:bed.rise,bank:bed.bank)
        let offset = bed.rootOffset(axis)
        let leaf = bed.key & 256 == 0 ? 0x527540:0x6a8847
        for sign in [-1.0,1.0] {
            let p = bed.center+offset*sign
            let tall = (sign<0) == (bed.key & 512 == 0)
            let width = tall ? 1.23:1.07
            let height = (tall ? 1.02:0.71)+0.04*Double((bed.key>>10)&7)
            batch.add("crown",p,ground(p)-height*0.21,yaw+sign,width,height,width,
                      tall ? leaf:0x80964e,9,2)
        }
    }
}
