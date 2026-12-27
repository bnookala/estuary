import Foundation
import simd

// Test two older subdivisions meeting at offset T junctions. The higher
// tier street stays in place and one local approach is realigned.
func staggered(_ input:[RoadEdge],_ fraction:Double,_ center:Point,_ seed:UInt32)->[RoadEdge] {
    if fraction<=0 {return input}
    var adj=[Point:[Int]](), order=[Point]()
    for (i,e) in input.enumerated() {
        for p in [e.a,e.b] {
            if adj[p]==nil {order.append(p)}
            adj[p,default:[]].append(i)
        }
    }
    var out=input, locked=Set<Int>()
    func other(_ e:RoadEdge,_ p:Point)->Point {e.a==p ? e.b:e.a}
    for (id,p) in order.enumerated() {
        let incident=adj[p]!
        if incident.count != 4 {continue}
        let q=p-center
        // A deterministic district preference. The junction identity
        // breaks ties without consuming the mesh generator's RNG.
        let jitter=Double((UInt32(id) &* 2654435761) ^ seed)/4294967296
        let rank=0.54*jitter+0.23+0.115*(sin(q.x/166)+cos(q.y/218))
        if rank>=fraction {continue}
        let aims=incident.map{other(input[$0],p)-p}
        var choice:(Int,Int,Double)?
        for i in 0..<4 where input[incident[i]].form.tier == .local && !locked.contains(incident[i]) {
            let leg=aims[i]
            if simd_length(leg)<40 {continue}
            for j in 0..<4 where i != j && !locked.contains(incident[j]) {
                let spine=aims[j],dir=simd_normalize(spine)
                if simd_length(spine)<63 || input[incident[j]].form.tier.rawValue>1 {continue}
                if !aims.contains(where:{simd_dot(simd_normalize($0),dir) < -0.88}) {continue}
                let angle=simd_dot(simd_normalize(leg),dir)
                if abs(angle)>0.38 {continue}
                let score=Double(input[incident[j]].form.tier.rawValue)+angle+0.15*dir.x+0.09*dir.y
                if choice==nil || score>choice!.2 {choice=(i,j,score)}
            }
        }
        guard let (i,j,_)=choice else{continue}
        let a=incident[i],b=incident[j]
        let x=other(input[a],p),y=other(input[b],p)
        let u=p+simd_normalize(y-p)*min(36,0.4*simd_distance(y,p),0.46*simd_distance(x,p))
        if simd_distance(u,p)<21 {continue}
        out[a]=RoadEdge(a:x,b:u,form:input[a].form)
        out[b]=RoadEdge(a:p,b:u,form:input[b].form)
        out.append(RoadEdge(a:u,b:y,form:input[b].form))
        locked.insert(a);locked.insert(b)
    }
    return out
}

// Check unsplit crossings on generated candidates, using a sweep on x.
func validGeometry(_ edges:[RoadEdge],site: Directory.Stop)->Bool{
    let sorted=edges.sorted{min($0.a.x,$0.b.x)<min($1.a.x,$1.b.x)}
    func side(_ e: RoadEdge,_ p:Point)->Double{
        let u=e.b-e.a,v=p-e.a
        return u.x*v.y-u.y*v.x
    }
    for (i,e) in sorted.enumerated(){
        let d=simd_distance(e.a,e.b)
        if d<0.1 || abs(site.elevation(e.a)-site.elevation(e.b))>0.07*d+1e-6{return false}
        for f in sorted[(i+1)...] {
            if min(f.a.x,f.b.x)>max(e.a.x,e.b.x){break}
            if side(e,f.a)*side(e,f.b) < -1e-6 && side(f,e.a)*side(f,e.b) < -1e-6{return false}
        }
    }
    return true
}
