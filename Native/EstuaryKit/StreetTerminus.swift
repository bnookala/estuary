import simd

/// A partly developed block can supply its last few houses from a single
/// surviving street. Use the same grant limits as the district-edge infill
/// survey, including when it selected a side across the original lot axis.
struct StreetTerminus {
    private struct Row {
        let a,b: Point
        let freight: Bool
    }
    private var rows = [Int:[Row]]()

    init(_ survey:CitySurvey,_ graph:CitySurvey.Graph) {
        for (id,face) in DistrictEdge(survey,graph).frontages {
            let block = survey.blocks[id], v = block.outline, j = face.side
            let start = v[(j+v.count-1)%v.count].p
            let axis = simd_normalize(v[j].p-start)
            let row = Row(a:start+axis*face.lo,b:start+axis*face.hi,freight:block.industry)
            rows[v[j].incoming,default:[]].append(row)
        }
    }

    /// Survey IDs span multiple blocks. Only count grants on this segment
    /// which actually reach its last third. Otherwise leave the normal
    /// shortening rules in charge of the disused end.
    func serves(_ road:Int,from a:Point,to b:Point) -> (industrial:Bool,metres:Double)? {
        guard let faces = rows[road] else { return nil }
        let length = simd_distance(a,b)
        guard length>62 else { return nil }
        let axis = (b-a)/length, normal = Point(-axis.y,axis.x)
        var occupied = 0.0, freight = false
        for row in faces {
            guard max(abs(simd_dot(row.a-a,normal)),abs(simd_dot(row.b-a,normal)))<1 else { continue }
            let x = simd_dot(row.a-a,axis), y = simd_dot(row.b-a,axis)
            let hi = min(length,max(x,y)), lo = max(0,min(x,y))
            guard hi>length*0.67, hi-lo>length*0.48 else { continue }
            occupied = max(occupied,hi-lo)
            freight = freight || row.freight
        }
        return occupied>0 ? (freight,occupied):nil
    }
}
