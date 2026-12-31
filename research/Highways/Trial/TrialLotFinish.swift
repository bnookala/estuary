import Foundation
import simd

extension TrialPlaces {
    /// Woodland sampling runs after urban planting, with a different
    /// spacing. Rasterize the lot independently of the model's roof size.
    static func excludeTimber(_ outline:[Point],from occupied:inout Clearing) {
        guard let a=outline.first,outline.count>=3 else {return}
        let low=outline.reduce(a){simd_min($0,$1)},high=outline.reduce(a){simd_max($0,$1)}
        let edges=zip(outline,Array(outline.dropFirst())+[a]).compactMap { p,q -> (Point,Point)? in
            let v=q-p
            if simd_length_squared(v)<0.0001 {return nil}
            return (p,simd_normalize(Point(-v.y,v.x)))
        }
        // Clearing stores 14 m cells. Test cell centres against the
        // inward normals, allowing a crown to overhang by five metres.
        let l=((low-5)/14).rounded(.down),r=((high+5)/14).rounded(.down)
        for x in Int(l.x)...Int(r.x) {for z in Int(l.y)...Int(r.y) {
            let p=Point(Double(x),Double(z))*14+7
            if edges.allSatisfy({simd_dot(p-$0.0,$0.1) >= -15}) {
                occupied.reserve(p,0)
            }
        }}
    }

    /// A building grant and its legal block are different shapes. Clip to
    /// the actual surviving sidewalk, then carry the surface over the slope.
    /// Furniture needs additional room on every side, including acute tips.
    func finish(_ block:CitySurvey.Block,_ frontage:HomeFrontage,_ ground:(Point)->Double,
                _ blocked:(Point)->Bool,occupied:inout Clearing,to batch:inout CivicBatch) {
        let lot=ParkVerge.boundary(block,frontage:frontage)
        guard lot.count>=3 else {return}
        Self.excludeTimber(lot.map { $0.p },from:&occupied)
        let cafe=use == .drum && h<22
        let yard=use == .post || use == .transfer
        let civic=use == .deck || use == .hall
        let tint=yard ? 0x727471:cafe ? 0x626768:use == .deck ? 0xb2ae9d:
                 use == .hall ? 0xc6bda6:use == .drum ? 0xbcb5a4:0x779353
        let v=Point(-u.y,u.x)
        let site=PublicSpace(center:center,axis:u,width:w,depth:d,datum:level,gradeX:gx,gradeZ:gz,
            use:.square,seed:seed,town:nil,snowy:false,arid:false,exits:[])
        let parts=use == .drum ? [lot]:ParkVerge.strips(site,lot:lot,reach:nil)
        for band in parts {
            ParkVerge.drape(band,ground:ground,blocked:blocked) { a,b,c,d,y,slope in
                batch.add("surface",a,y,slope.x,b.x,slope.y,b.y,tint,39,
                          rise:c.y,bank:d.y,trim:SIMD2(Float(d.x),Float(c.x)))
            }
        }
        guard civic || cafe || use == .drum || yard else {return}
        var sides=[(Point,Point,Point,Double)]()
        for i in lot.indices {
            let a=lot[i].p, delta=lot[(i+1)%lot.count].p-a
            let span=simd_length(delta)
            if span<0.01 {continue}
            let along=delta/span
            sides.append((a,along,Point(-along.y,along.x),span))
        }
        func free(_ p:Point,_ r:Double)->Bool {
            guard sides.allSatisfy({simd_dot(p-$0.0,$0.2)>r}), !blocked(p) else {return false}
            let dx=abs(simd_dot(p-center,u)),z=simd_dot(p-center,v)
            if dx<r+4 && z < -d/2+1 {return false}
            if use == .drum {return simd_distance(p,center)>w/2+r+0.7}
            return dx>w/2+r || abs(z)>d/2+r
        }
        var used=[Point](), parking=false
        for (a,t,n,length) in sides.sorted(by:{$0.3>$1.3}) where length>9 {
            let angle=atan2(t.y,t.x)
            if cafe && !parking {
                // Leave a clear aisle between the striped bays and the door.
                let slots=Int(length/2.85)
                var best=[Point](), run=[Point]()
                for i in 0..<slots {
                    let base=a+t*((length-Double(slots)*2.85)/2+2.85*(Double(i)+0.5))
                    if [2.3,5.3,8.3].allSatisfy({free(base+n*$0,1.85)}) {
                        run.append(base+n*3.4)
                        if run.count>best.count {best=run}
                    } else {run.removeAll(keepingCapacity:true)}
                }
                if best.count>=2 {
                    parking=true
                    for (index,p) in best.enumerated() {
                        let slope=ground(p+n*2.55)-ground(p-n*2.55)
                        let y=ground(p-n*2.55)+0.138
                        batch.add("surface",p-t*1.42,y,angle,0.10,1,5.1,0xffedd4,6,rise:slope)
                        if index==best.count-1 { batch.add("surface",p+t*1.42,y,angle,0.1,1,5.1,0xffedd4,6,rise:slope) }
                        let key=planKey(p,seed)
                        if key%4 != 0 {
                            let color=[0x94483b,0x38597a,0xe0d7b5,0xb0c1c3][Int((key>>4)%4)]
                            batch.add("saloon",p,y,angle,1.91,1.53,4.61,color,rise:slope)
                        }
                        used.append(p)
                    }
                }
            }
        }
        for (a,t,n,length) in sides where length>=11 {
            let count=max(1,Int(length/(yard ? 19:12)))
            let angle=atan2(t.y,t.x)
            for j in 0..<count {
                let p=a+t*((Double(j)+0.5)*length/Double(count))+n*2.4
                if !free(p,1.94) || used.contains(where:{simd_distance(p,$0)<(parking ? 8:6)}) {continue}
                let y=ground(p)+0.11
                let tree=j%2==0 || yard
                if tree {
                    batch.add("planter",p,y,angle,2.8,0.73,2.8,0xa99d86)
                    batch.add("crown",p,y+0.51,angle,4.7,5.8,4.7,0x567842,9)
                } else {
                    batch.add("bench",p,y,angle,2.55,1.1,0.94,0x935837)
                    batch.add("lamp",p+t*1.75,y,angle,1.7,5.6,1.6,0x494940,0,1)
                }
                used.append(p)
            }
        }
    }
}
