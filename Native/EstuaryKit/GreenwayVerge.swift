import simd

/// Reclaim only the traffic side of a converted street. The other side
/// belongs to doors, private walks and gardens. Both edges are final,
/// trimmed segments and the collector margin includes its sidewalk.
enum GreenwayVerge {
    static func strip(path:PublicSpace.Edge, collector:PublicSpace.Edge,
                      localWidth:Double) -> CitySurvey.Polygon {
        let length = simd_distance(path.a,path.b), run = simd_distance(collector.a,collector.b)
        guard length>0.5, run>0.5 else { return [] }
        let u = (path.b-path.a)/length, v = (collector.b-collector.a)/run
        guard abs(simd_dot(u,v))>0.98 else { return [] }

        // Orient the path with the collector on its left, so the quad
        // keeps its winding even when either segment was surveyed in reverse.
        let left = Point(-u.y,u.x)
        let first = simd_dot(collector.a-path.a,left)
        let last = simd_dot(collector.b-path.a,left)
        guard first*last>0 else { return [] }
        let n = first>0 ? left : -left
        let a = first>0 ? path.a:path.b, b = first>0 ? path.b:path.a
        let near = n*path.margin
        // The survey reserves the half street plus its two-metre margin.
        // Stop there even where enough land remains for a wider lawn.
        let limit = localWidth/2+2
        guard limit>path.margin else { return [] }
        let far = n*limit
        var poly = [a+near,b+near,b+far,a+far].map { CitySurvey.Vertex(p:$0,incoming:-1) }
        let side = Point(-v.y,v.x)
        let normal = simd_dot(side,n)>0 ? side : -side
        poly = CitySurvey.cut(poly,normal:normal,offset:simd_dot(normal,collector.a)-collector.margin,street:-1)
        poly = CitySurvey.cut(poly,normal:-v,offset:simd_dot(-v,collector.a),street:-1)
        return CitySurvey.cut(poly,normal:v,offset:simd_dot(v,collector.b),street:-1)
    }

    static func emit(path:PublicSpace.Edge, collector:PublicSpace.Edge, localWidth:Double,
                     ground:(Point)->Double, blocked:(Point)->Bool, to batch:inout CivicBatch) {
        let poly = strip(path:path,collector:collector,localWidth:localWidth)
        ParkVerge.drape(poly,ground:ground,blocked:blocked) { a,b,c,d,h,slope in
            // Drape can merge coplanar pieces. Check the interior again
            // in case a narrow crossing falls between its grade samples.
            let nx = max(1,Int(ceil(max(simd_length(b),simd_distance(c,d))/2)))
            let nz = max(1,Int(ceil(max(simd_length(d),simd_distance(b,c))/2)))
            for x in 0...nx {
                let t = Double(x)/Double(nx)
                let start = b*t, end = d+(c-d)*t
                for z in 0...nz {
                    let p = a+start+(end-start)*(Double(z)/Double(nz))
                    if blocked(p) { return }
                }
            }
            batch.add("surface",a,h,slope.x,b.x,slope.y,b.y,0x758e50,39,1,
                      rise:c.y,bank:d.y,trim:SIMD2(Float(d.x),Float(c.x)))
        }
    }
}
