import simd

extension FacilitySite {
    /// Continue the planted entrance of a recessed building out to the
    /// sidewalk. Check each verge separately while the block, actual roads
    /// and reserved rights of way are still available to the survey.
    mutating func surveyApproach(streets:[PublicSpace.Edge],perimeter:[PublicSpace.Edge],
                                 ground:(Point)->Double,blocked:(Point)->Bool) {
        avenueTrees.removeAll()
        switch use {
        case .elementary,.middle,.high,.hospital,.hotel,.university: break
        default: return
        }
        let front = pad.point(0,facing*pad.depth/2)
        let run = simd_distance(front,entrance)
        guard perimeter.count>=3 else { return }

        // Reserve a three-metre radius for each crown. On a corner block
        // the opposite end of the drive can sit well outside the original
        // lot, so test the polygon and the current pavement independently.
        func clear(_ p:Point) -> Bool {
            for e in perimeter {
                let v = e.b-e.a, length = simd_length(v)
                guard length>0.01, simd_dot(p-e.a,Point(-v.y,v.x)) >= length*(e.margin+3.4)
                    else { return false }
            }
            for e in streets {
                let v = e.b-e.a, square = simd_length_squared(v)
                guard square>0.01 else { return false }
                let t = min(1,max(0,simd_dot(p-e.a,v)/square))
                if simd_distance(p,e.a+v*t)<e.margin+4.3 { return false }
            }
            let y = ground(p)
            guard y>0.6, !blocked(p) else { return false }
            for x in -1...1 {
                for z in -1...1 where x != 0 || z != 0 {
                    let q = p+pad.axis*(Double(x)*3)+pad.normal*(Double(z)*3)
                    if blocked(q) || abs(ground(q)-y)>0.45 { return false }
                }
            }
            return true
        }
        // Retain small groups of existing trees on the unused tips of
        // irregular blocks. Stay beside the pad, away from all drives.
        if perimeter.count==3 || perimeter.count==5 {
            for side in [-1.0,1] {
                for row in 0..<min(5,Int(pad.depth/9)) {
                    let z = (Double(row)+0.5)*9-pad.depth/2
                    for inset in [8.0,17,26] {
                        let p = pad.point(side*(pad.width/2+inset),z)
                        guard planKey(p,pad.seed)%5 != 0, clear(p) else { continue }
                        avenueTrees.append(p)
                    }
                }
            }
        }
        guard run>=17 else { return }
        let count = 1+Int((run-14)/10)
        for sign in [-1.0,1] {
            // At a school the drop-off and the walk can be on different
            // alignments. Keep the row outside both, even on a skew curb.
            var offset = use.driveWidth(pad)/2+3.9
            if let extra = sideAccess, sign*extra.offset>0 {
                offset = abs(extra.offset)+(use == .hospital ? 1:3.05)+3.9
            }
            guard offset+3<pad.width/2 else { continue }
            if let parkingEntrance,
               abs(simd_dot(parkingEntrance-front,pad.axis)-sign*offset)<6.9 { continue }
            for i in 0..<count {
                let t = count==1 ? 0.5:Double(i)/Double(count-1)
                let p = front+pad.axis*(sign*offset)+pad.normal*(facing*(6+(run-14)*t))
                if clear(p) { avenueTrees.append(p) }
            }
        }
    }

    func landscape(to kit:inout CivicBatch,ground:(Point)->Double) {
        for p in avenueTrees {
            let key = planKey(p,pad.seed)
            let size = 4.9+Double(key%9)*0.1
            let color = pad.snowy ? 0x476352:pad.arid ? 0x787d42:key & 16 == 0 ? 0x547d40:0x698948
            kit.add(pad.snowy ? "spruce":"crown",p,ground(p)-0.16,Double(key%62)*0.1,
                    size,size*(pad.snowy ? 1.85:1.44),size,color,9)
        }
    }
}
