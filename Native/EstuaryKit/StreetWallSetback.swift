import simd

/// A nearby low building sets the cornice for a taller neighbour. Preserve
/// the approved ground floor and roof height and pull the upper floors back
/// from the sidewalk and, where present, the lower building's lot line.
struct StreetWallSetback {
    struct Neighbour {
        let center:Point
        let width,height:Double
    }

    let wall, width, depth, side, rear:Double

    static func fit(center:Point,axis:Point,width:Double,depth:Double,height:Double,
                    streetFloors:Double,previous:Neighbour?) -> Self? {
        guard width>=13, depth>=14, height>=16, height<=44 else { return nil }
        var datum = max(3,streetFloors+1)
        var offset = 0.0
        if let previous {
            let along = simd_dot(center-previous.center,axis)
            let gap = abs(along)-(width+previous.width)/2
            if gap >= -0.01 && gap<9 && previous.height<=height-6.5 {
                datum = max(3,round(previous.height/3.25))
                let cut = min(3.6,width*0.19)
                offset = (along>0 ? cut : -cut)/2
            }
        }
        let wall = 0.5+3.25*datum
        // Reserve at least two complete upper floors and avoid
        // stepping every roof along an already continuous cornice.
        guard height-wall >= (offset==0 ? 9.75:6.5) else { return nil }
        let setback = min(4.2,depth*0.19,(height-wall)*0.32)
        return Self(wall:wall,width:width-2*abs(offset),depth:depth-setback,
                    side:offset,rear:setback/2)
    }
}
