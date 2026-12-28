import simd

extension StreetNetworkMap {
    /// Two lines that miss each other can still occupy the same pavement.
    /// At a shared node the footprints *should* meet, unless the new arm
    /// doubles back along an existing street and leaves a narrow gore.
    static func conflicts(_ a:Point, _ b:Point, with e:Edge, clearance:Double) -> Bool {
        let c = e.a, d = e.b, u = b-a, v = d-c
        let length = simd_length(u), run = simd_length(v)
        guard length>0.01 && run>0.01 else { return false }
        let axis = u/length, street = v/run
        let cosine = simd_dot(axis,street)
        // Survey ends have been quantised to the nearest centimetre.
        if simd_distance_squared(a,c)<0.0004 || simd_distance_squared(b,d)<0.0004 {
            return cosine>0.85
        }
        if simd_distance_squared(a,d)<0.0004 || simd_distance_squared(b,c)<0.0004 {
            return cosine < -0.85
        }
        if let (t,_) = intersection(a,b,c,d), min(t,1-t)*length>0.02 { return true }
        // Test the projected overlap as well as the crossing angle. A
        // stop just past a perpendicular tee is not a parallel street.
        let x = simd_dot(c-a,axis), y = simd_dot(d-a,axis)
        let lo = max(0,min(x,y)), hi = min(length,max(x,y))
        if lo>hi { return false }
        let normal = Point(-axis.y,axis.x)
        let h = simd_dot(c-a,normal), k = simd_dot(d-a,normal)
        if (x>clearance && x<length-clearance && abs(h)<clearance) ||
           (y>clearance && y<length-clearance && abs(k)<clearance) { return true }
        guard abs(cosine)>0.87,hi-lo>min(5,run*0.5) else { return false }
        let slope = (k-h)/(y-x)
        return min(abs(h+(lo-x)*slope),abs(h+(hi-x)*slope))<clearance
    }

    struct Gap {
        struct End {
            let p:Point
            let district:Int
        }
        let a,b: End
        let length:Double
    }

    static func localGaps(_ graph:CitySurvey.Graph, components:[Int], unserved:Set<Int>,limit:Double) -> [Gap] {
        typealias Cell = SIMD2<Int>
        func cell(_ p:Point) -> Cell { Cell(Int(floor(p.x/limit)),Int(floor(p.y/limit))) }
        var window = Set<Cell>()
        for (i,s) in graph.segments.enumerated() where !s.footpath && unserved.contains(components[i]) {
            for p in [s.a,s.b] {
                let key = cell(p)
                for x in -1...1 { for y in -1...1 { window.insert(key &+ Cell(x,y)) } }
            }
        }
        var nodes = [Gap.End](), bins = [Cell:[Int]](), exits = [Point:[Point]]()
        for (i,s) in graph.segments.enumerated() where !s.footpath {
            for (p,q) in [(s.a,s.b),(s.b,s.a)] {
                let k = cell(p)
                if !window.contains(k) || max(abs(p.x),abs(p.y))>=CruiseColumn.width/2-85 { continue }
                if exits[p]==nil {
                    bins[k,default:[]].append(nodes.count)
                    nodes.append(Gap.End(p:p,district:components[i]))
                }
                exits[p,default:[]].append(q)
            }
        }
        func fit(_ node:Point,_ axis:Point) -> Double {
            guard let ends = exits[node],ends.count<4 else { return -1 }
            var best = -1.0
            for other in ends {
                let c = simd_dot(simd_normalize(other-node),axis)
                guard c<0.77 else { return -1 }
                best = max(best,-c)
            }
            return best
        }
        var gaps = [(Gap,Double)]()
        for (i,a) in nodes.enumerated() where unserved.contains(a.district) {
            let k = cell(a.p)
            for x in -1...1 { for y in -1...1 {
                for j in bins[k &+ Cell(x,y)] ?? [] {
                    let b = nodes[j]
                    if b.district==a.district || (i>j && unserved.contains(b.district)) { continue }
                    let length = simd_distance(b.p,a.p)
                    if length<18 || length>limit { continue }
                    let axis = (b.p-a.p)/length
                    let u = fit(a.p,axis),v = fit(b.p,-axis)
                    guard min(u,v) > -0.4,max(u,v)>(limit>100 ? 0.50:0.72) else { continue }
                    gaps.append((Gap(a:a,b:b,length:length),length+28*(2-u-v)))
                }
            }}
        }
        return gaps.sorted { $0.1<$1.1 }.map { $0.0 }
    }
}
