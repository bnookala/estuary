import simd

/// Nearby low buildings set the cornice for a taller neighbour. Preserve
/// the approved ground floor and roof height and pull the upper floors back
/// from the sidewalk and, where present, the lower building's lot line.
struct StreetWallSetback {
    struct Neighbour {
        let center:Point
        let width,height:Double
    }

    let wall, width, depth, side, rear:Double

    static func fit(center:Point,axis:Point,width:Double,depth:Double,height:Double,
                    streetFloors:Double,previous:Neighbour?,next:Neighbour? = nil) -> Self? {
        guard width>=13, depth>=14, height>=16, height<=44 else { return nil }
        // Measure actual gaps on the street axis, independent of survey order.
        // Adjacent low neighbours can both claim daylight. Keep no less than
        // ten metres of usable upper floor even on a narrow lot.
        func cornice(_ other:Neighbour?) -> (left:Bool,floors:Double)? {
            guard let other, other.height<=height-6.5 else { return nil }
            let along = simd_dot(center-other.center,axis)
            let gap = abs(along)-(width+other.width)/2
            guard gap >= -0.01, gap<9 else { return nil }
            // A flight limit can clip a neighbour part way through a
            // storey. Rounding up must not consume our last two floors.
            let limit = floor((height-7)/3.25)
            return (along>0,max(3,min(limit,round(other.height/3.25))))
        }
        var a = cornice(previous), b = cornice(next)
        // A common ledge works between neighbours within a storey of
        // one another. Across a larger height change, align to the lower
        // roof and keep the party wall against the taller building flush.
        // This also leaves more of the upper floor for the original bays.
        if let first = a, let second = b, abs(first.floors-second.floors)>=2 {
            if first.floors>second.floors { a = nil } else { b = nil }
        }
        let left = a?.left==true || b?.left==true
        let right = a?.left==false || b?.left==false
        let count = (left ? 1:0)+(right ? 1:0)
        let datum = count==0 ? max(3,streetFloors+1):max(a?.floors ?? 0,b?.floors ?? 0)
        // Two full side cuts can leave only 62% of a mid-sized lot.
        // Keep at least seventy percent for a usable floor plate.
        let cut = min(3.6,width*(count==2 ? 0.15:0.19),(width-10)/Double(max(1,count)))
        let offset = ((left ? cut:0)-(right ? cut:0))/2
        let wall = 0.5+3.25*datum
        // Reserve at least two complete upper floors and avoid
        // stepping every roof along an already continuous cornice.
        guard height-wall >= (count==0 ? 9.75:6.5) else { return nil }
        let setback = min(4.2,depth*0.19,(height-wall)*0.32)
        return Self(wall:wall,width:width-Double(count)*cut,depth:depth-setback,
                    side:offset,rear:setback/2)
    }
}
