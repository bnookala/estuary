import Foundation
import simd
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

/// Only a straight, dry length with room for BOTH changes of level can be
/// recessed. The preview clips the terrain in the draw pass. It leaves the
/// hydrology, ground queries and pre-existing street elevations alone.
struct TrialCut: Codable {
    let p, u:Point
    let width:Double
    let run:Double
    func transition(_ q:Point) -> Bool {
        let x=abs(simd_dot(q-p,u))
        return x>run-210 && x<run+152 && abs(simd_dot(q-p,Point(-u.y,u.x))) < width+3
    }
}

extension TrialPlan {
    mutating func excavate(_ tile:CruiseColumn,_ map:Landscape) {
        var best=0.0, choice:(Int,Int)?
        // Leave clear sight distance between level changes and ramp noses.
        let junctions=proposals.filter{["stack","diamond","tight"].contains($0.name)}
        for (id,line) in lines.enumerated() where line.kind=="main" {
            guard line.points.count>270 else {continue}
            for i in stride(from:130,to:line.points.count-130,by:9) {
                let p=line.points[i], u=line.direction(i), v=Point(-u.y,u.x)
                if junctions.contains(where:{ simd_distance(p,$0.point-tile.origin) < ($0.name=="stack" ? 2110 : 1300) }) {continue}
                let m=tile.metro.sample(p+tile.origin,elevation:map.ground(p))
                let grade=abs(map.ground(p+u*640)-map.ground(p-u*640))/1280
                let score=m.density + m.jobs*0.23 - grade*14
                if score<0.29 || score<=best {continue}
                var ok=true
                for j in stride(from:i-87,through:i+87,by:3) {
                    let q=line.points[j]
                    if abs(simd_dot(q-p,v))>0.17 || map.ground(q)<17 ||
                        abs(map.ground(q+u*30)-map.ground(q))>0.65 ||
                        abs(map.ground(q+v*20)-map.ground(q-v*20))>1.3 { ok=false;break }
                    for r in [q,q+v*75,q-v*75] where map.isWet(r) || hasRail(r) || hasRoad(r) {ok=false}
                    if !ok {break}
                }
                if ok {best=score;choice=(id,i)}
            }
        }
        guard let (id,i)=choice else {return}
        let line=lines[id], p=line.points[i], u=line.direction(i)
        let width=Double(line.lanes)*3.6+4.4
        var heights=line.heights
        for j in line.points.indices {
            let q=line.points[j], d=simd_distance(q,p)
            if d>835 {continue}
            let grade=map.ground(q)-8.45
            heights[j]=blend(grade,heights[j],fade(190,835,d))
        }
        lines[id]=TrialLine(points:line.points,heights:heights,kind:line.kind,lanes:line.lanes,seed:line.seed)
        cut=TrialCut(p:p,u:u,width:width,run:505)
        proposals.append(View(name:"cut",point:tile.origin+p,datum:map.ground(p),angle:atan2(u.y,u.x)))
    }
    private func hasRail(_ q:Point)->Bool {railDeck[Self.cell(q)] != nil}
    private func hasRoad(_ q:Point)->Bool {streetDeck[Self.cell(q)] != nil}

    #if !TRIAL_MODULE
    func retain(_ cut:TrialCut,_ map:Landscape,_ bytes:inout Data,_ d:inout Directory) {
        // Sidewalls extend below the running surface. No earth cap is
        // added over the local streets, which retain their original decks.
        let u=cut.u, v=Point(-u.y,u.x), yaw=atan2(u.y,u.x)
        var kit=CivicBatch()
        for s in [-1.0,1] {
            // Sample each parapet independently at the crossing skew. Carry
            // the wall below the street deck and break the cap at the curb.
            let foot=cut.p+v*(s*(cut.width+0.67))
            let steps=Int(ceil(cut.run/2))
            for j in -steps...steps {
                let t=Double(j*2),p=foot+u*t
                let street=walls.contains(p) || walls.contains(p+u*1.5) || walls.contains(p-u*1.5)
                let ground=map.ground(p),rise=map.ground(p+u)-map.ground(p-u)
                let base=ground-12, top=ground+(street ? -0.38:0.12)
                kit.add("block",p,base,yaw,2.03,top-base,1.49,0x898881,6,bank:rise)
                if !street {
                    kit.add("block",p,top,yaw,2.03,0.36,1.66,0xc6c4b8,6,bank:rise)
                }
            }
        }
        kit.write(to:&bytes,directory:&d)
    }
    #endif
}
