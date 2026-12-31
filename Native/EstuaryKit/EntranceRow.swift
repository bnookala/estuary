import simd

/// Finish private plots in grant order, once the surviving walls and
/// the actual limits of their gardens are known. Shared courts have a
/// separate pavement pass and never contribute land to this row.
struct EntranceRow {
    var entries = [(front:Point,width:Double,walk:EntryWalk)]()

    mutating func finish(axis:Point) {
        guard !entries.isEmpty else { return }
        let inward = Point(-axis.y,axis.x)
        var run = 0.0
        for i in entries.indices {
            let entry = entries[i]
            let plots = entry.walk.planting
            let panels = plots.indices.filter { !plots[$0].bed }
            if panels.count==2 { entries[i].walk.alignCourt(inward:inward) }

            // A passage must begin at a shared sidewalk and end between
            // two walls. Do not bridge an unbuilt grant or an obstacle.
            guard panels.count==1 else { run = 0; continue }
            let b = plots[panels[0]], previousRun = run
            run = b.width
            guard i>0, previousRun>0 else { continue }
            let left = entries[i-1]
            guard let j = left.walk.planting.firstIndex(where:{ !$0.bed && !$0.stone }) else { continue }
            let a = left.walk.planting[j]
            let delta = b.center-a.center
            guard abs(simd_dot(delta,axis)-(a.width+b.width)/2)<0.001,
                  abs(simd_dot(delta,inward)-(b.depth-a.depth)/2)<0.08,
                  abs(a.start+a.bank/2-b.start+b.bank/2)<0.04 else { continue }
            run += previousRun
            // Short, shallow pairs read as a shared garden. Deep setbacks
            // and long uninterrupted rows benefit from a way between lots.
            guard min(a.depth,b.depth)>=6 || run>=50 else { continue }
            let x = simd_dot(a.center-left.front,axis)+a.width/2-left.width/2
            let y = simd_dot(entry.front-b.center,axis)+b.width/2-entry.width/2
            guard x>=0.25, y>=0.25, x+y>=1.2 else { continue }
            // Match the two approaches without giving the shared passage
            // the same prominence as a front entrance. Keep grass joints
            // between small porches, and a continuous surface at wider doors.
            let open = min(a.depth,b.depth)>=6 && x+y>2.2
            let approach = (left.walk.width+entry.walk.width)/2
            let width = open ? min(1.65,max(1.2,approach-0.30)):1.8
            let stepping = open && max(left.walk.width,entry.walk.width)<=1.5
            let paving:Int? = stepping ? nil:open ? 0xb0a087:0x9d9689
            let scale = min(1,width/(x+y))
            entries[i-1].walk.cutPassage(j,axis:axis,strip:x*scale,paving:paving)
            entries[i].walk.cutPassage(panels[0],axis:axis,strip: -y*scale,paving:paving)
            run = 0
        }
    }
}

extension EntryWalk {
    /// On an oblique curb a green stair-step in the middle of a small
    /// forecourt is conspicuous. Shorten the longer panel at the curb,
    /// preserving both banks, the walking line and the planted beds.
    /// The survey emits lawn halves before any mulch beds.
    mutating func alignCourt(inward:Point) {
        guard planting.count>=2, !planting[0].bed, !planting[1].bed,
              abs(planting[0].depth-planting[1].depth)>0.35 else { return }
        let reach = min(planting[0].depth,planting[1].depth)
        for j in 0..<2 {
            let p = planting[j], cut = p.depth-reach
            let change = p.rise*cut/p.depth
            planting[j] = .init(center:p.center+inward*(cut/2),
                width:p.width,depth:reach,start:p.start+change,rise:p.rise-change,
                bank:p.bank,tint:0xaaa293,bed:false,stone:true,curb:p.curb)
        }
    }

    /// Split an already surveyed rectangle. Carry its crossfall onto
    /// both pieces so the stone has no lip where it meets the lawn.
    fileprivate mutating func cutPassage(_ index:Int, axis:Point, strip:Double, paving:Int?) {
        let p = planting[index], w = abs(strip)
        let slope = p.bank/p.width
        let offset = (strip>0 ? 1.0 : -1.0)*(p.width-w)/2
        planting[index] = .init(center:p.center-axis*(strip/2),width:p.width-w,
            depth:p.depth,start:p.start-slope*strip/2,rise:p.rise,
            bank:slope*(p.width-w),tint:p.tint,bed:false)
        planting.append(.init(center:p.center+axis*offset,width:w,depth:p.depth,
            start:p.start+slope*offset,rise:p.rise,bank:slope*w,tint:paving ?? p.tint,
            bed:false,stone:true,stepping:paving==nil))
    }
}
