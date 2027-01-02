import Foundation
import simd

/// Freight grows from the working end of a regional stop, outside the
/// passenger forecourt. The underlying regional service still uses its
/// existing through sidings. New classification roads hold standing stock.
extension TrialPlan {
    func freightDistrict(_ tile:CruiseColumn,_ map:Landscape,_ mask:inout PlantingMask, homes:[Address],
                         clear:inout Clearing,to bytes:inout Data,directory d:inout Directory) {
        guard let rail=d.regionalRail, !rail.links.isEmpty, let streets=d.streetNetwork else {return}
        for (index,stop) in rail.stops.enumerated() where stop.freight {
            guard abs(stop.level-map.ground(stop.p))<7 else {continue}
            let field=tile.metro.sample(tile.origin+stop.p,elevation:stop.level)
            let volume=min(1,0.33+field.jobs*0.54+field.density*0.32+(stop.wharf==nil ? 0:0.25))
            var kit=CivicBatch()
            var occupied=GoodsMask(stop.p,d.draws,bytes)
            let end=index==0 ? -1.0:index==rail.stops.count-1 ? 1.0:0.0
            let survey=GoodsSurvey(tile:tile,map:map,rail:rail,stop:stop,volume:volume)
            // The registration mask includes the station itself. Consult
            // the actual edge rather than rejecting the attachment to it.
            let tracks=end==0 ? 0:survey.classify(end,mask:&occupied,clear:&clear,kit:&kit)
            // Extend the quiet margin to the actual shed footprint. A bend
            // can put the opposite side of the road outside the working edge.
            for home in homes where home.use == .detached || home.use == .row || home.use == .apartment {
                if simd_distance_squared(home.point,stop.p)<710*710 {
                    occupied.reserve(home.point-40,home.point+40)
                }
            }
            let lots=survey.develop(streets,mask:&occupied,clear:&clear,kit:&kit)
            let begin=d.draws.count
            kit.write(to:&bytes,directory:&d)
            mask.protect(Array(d.draws.dropFirst(begin)),bytes)
            if ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] != nil {
                print("FREIGHT",map.seed,tile.key,tile.row,stop.name,"terminal",end != 0,
                      "switch tracks",tracks,"work sites",lots)
            }
        }
    }
}

/// A long diagonal avenue's bounding rectangle can cover the whole
/// space for a yard. Rasterize the actual footprints near this terminal.
/// The final tree pass already clips roots under newly accepted sites.
private struct GoodsMask {
    private static let n=640
    private let corner:Point
    private var bits=[UInt8](repeating:0,count:n*n)
    private func cell(_ p:Point)->SIMD2<Int> {
        let q=(p-corner)/2
        return .init(Int(floor(q.x)),Int(floor(q.y)))
    }
    func contains(_ p:Point)->Bool {
        let q=cell(p)
        if min(q.x,q.y)<0 || max(q.x,q.y)>=Self.n {return true}
        return bits[q.x+q.y*Self.n] != 0
    }
    mutating func reserve(_ lo:Point,_ hi:Point) {
        let a=cell(lo), b=cell(hi), n=Self.n
        let x=max(0,a.x), z=max(0,a.y), right=min(n-1,b.x), bottom=min(n-1,b.y)
        if right<x || bottom<z {return}
        for j in z...bottom {for i in x...right {bits[i+n*j]=1}}
    }
    init(_ center:Point,_ draws:[Directory.Batch],_ bytes:Data) {
        let n=Self.n
        corner=center-Double(n)
        let trees:Set<String>=["crown","spruce","fanpalm","conifer"]
        bytes.withUnsafeBytes { raw in
            for batch in draws where !batch.global && !trees.contains(batch.mesh) {
                let radius=Double(n)+720+Double(batch.overhang ?? 0)
                if abs(Double(batch.x)-center.x)>radius || abs(Double(batch.z)-center.y)>radius {continue}
                let base=raw.baseAddress!.advanced(by:batch.offset).assumingMemoryBound(to:Float.self)
                for i in 0..<batch.count {
                    let f=base.advanced(by:16*i)
                    let p=Point(Double(f[0]),Double(f[2]))
                    let w=Double(f[4]), d=Double(f[6])
                    if f[7]==39 {
                        let b=Point(w,d),c=Point(Double(f[13]),Double(f[14])),e=Point(Double(f[12]),Double(f[15]))
                        reserve(p+simd_min(simd_min(.zero,b),simd_min(c,e))-2,
                                p+simd_max(simd_max(.zero,b),simd_max(c,e))+2)
                        continue
                    }
                    let u=Point(cos(Double(f[3])),sin(Double(f[3]))), v=Point(-u.y,u.x)
                    let a=w/2+2.9,b=d/2+2.9
                    let r=simd_abs(u)*a+simd_abs(v)*b
                    let lo=cell(p-r), hi=cell(p+r)
                    let x=max(0,lo.x), z=max(0,lo.y), right=min(n-1,hi.x), bottom=min(n-1,hi.y)
                    if right<x || bottom<z {continue}
                    for j in z...bottom {for k in x...right {
                        let q=corner+Point(Double(k*2+1),Double(j*2+1))-p
                        if abs(simd_dot(q,u))<a && abs(simd_dot(q,v))<b {bits[k+n*j]=1}
                    }}
                }
            }
        }
    }
}

private struct GoodsSurvey {
    let tile:CruiseColumn
    let map:Landscape
    let rail:RegionalRail
    let stop:RegionalRail.Stop
    let volume:Double

    /// Extend the freight rail beyond a physical end. The passenger rail
    /// already has its own buffer. Survey each pull-out independently to
    /// avoid growing through roads or across land above the rail level.
    func classify(_ end:Double,mask:inout GoodsMask,clear:inout Clearing,kit:inout CivicBatch) -> Int {
        let origin=stop.at(stop.half*end,RegionalRail.gaugeOffset)
        let u=stop.axis*end, v=stop.side
        let angle = -atan2(u.x,u.y)
        let gauge=5.7, y=stop.level
        func at(_ x:Double,_ z:Double)->Point { origin+u*x+v*z }
        let limit=124+volume*142
        let reach=Int((limit/3).rounded(.down))
        func usable(_ z:Double)->Double {
            for i in 1...reach {
                let x=Double(i)*3
                for delta in [-3.1,0,3.1] {
                    let p=at(x,z+delta)
                    if (x>6 && mask.contains(p)) || map.isWet(p) || tile.airport?.reserves(p,margin:70)==true {
                        return x-3
                    }
                    let rise=y-map.ground(p)
                    if rise<0.17 || rise>6.9 {return x-3}
                }
            }
            return Double(reach)*3
        }
        let lead=usable(0)
        guard lead>=80 else {return 0}
        var arms=[(offset:Double,start:Double,fan:Double,run:Double)]()
        // Delay the inner turnout until the diverging arm has cleared
        // its swept width. The last turnout still needs two wagon lengths.
        let demand=1+Int(2.8*volume)
        for side in [1.0,-1] {
            var room=lead
            for i in 1...demand {
                let offset=side*Double(i)*gauge
                room=min(room,usable(offset))
                let fan=42*sqrt(Double(i))
                if room<fan+39 {break}
                // Moving the inner turnouts towards their buffers costs
                // one length of turnout spacing on each previous track.
                if arms.contains(where: { $0.offset*side>0 && $0.start+24+$0.fan+39>$0.run }) {break}
                for k in arms.indices where arms[k].offset*side>0 {arms[k].start+=24}
                arms.append((offset,0,fan,room))
            }
        }
        guard !arms.isEmpty else {return 0}
        let clearUntil=arms.map{$0.start+$0.fan}.max() ?? 0
        arms.append((0,0,clearUntil,lead))
        var rng=CitySurvey.Random(state:planKey(origin,map.seed))
        let tones=[0x994c36,0x386577,0xb4823d,0x447973,0xb9b6a4,0x6b493d]
        for arm in arms {
            let offset=arm.offset, run=arm.run
            // Split foundations by track. Their ends can follow the
            // property's angled edge instead of requiring a single pad.
            let mid=at(run/2,offset)
            kit.add("block",mid,y-7.2,angle,gauge,7.05,run,0x847d73,6)
            let size=(simd_abs(u)*run+simd_abs(v)*gauge)/2
            mask.reserve(mid-size-2,mid+size+2)
            for x in stride(from:0.0,to:run,by:11) {clear.reserve(at(x,offset),10)}
            let tangent=arm.start+arm.fan
            if offset != 0 {
                let steps=Int(ceil(arm.fan/4))
                var p=at(arm.start,0)
                for j in 1...steps {
                    let t=Double(j)/Double(steps)
                    let q=at(arm.start+t*arm.fan,offset*t*t*(3-2*t))
                    let h=q-p
                    kit.add("surface",(q+p)/2,y+0.012*abs(offset),-atan2(h.x,h.y),
                            4.64,1,simd_length(h)+0.16,0x726a61,7)
                    p=q
                }
            }
            let start=offset==0 ? 0:tangent
            kit.add("surface",at((run+start)/2,offset),y,angle,4.64,1,run-start+0.18,0x726a61,7)
            kit.add("block",at(run-2,offset),y,angle,3.28,1.1,1.56,0x464e50)
            kit.add("block",at(run-2,offset),y+1.1,angle,3.4,0.45,1.64,0xb94832)
            let capacity=Int((run-tangent-5)/16)
            let n=offset==0 ? min(1,capacity):max(1,Int(Double(capacity)*(0.46+0.54*rng.draw())))
            for j in 0..<n {
                let q=at(run-13-Double(j)*16,offset)
                let tint=tones[Int(rng.draw()*Double(tones.count))]
                kit.add(offset==0 ? "diesel":"flatcar",q,y+0.1,angle,1,1,1,offset==0 ? 0xc99b3e:tint)
            }
        }
        return arms.count
    }

    struct Face {
        let curb,axis:Point
        let width,level:Double
        // On a raised station the lane has to cross the slab at grade
        // before it starts descending to the independent factory floor.
        let apron:Double?
        var inward:Point { Point(-axis.y,axis.x) }
    }
    /// Bid for parcels along surveyed streets, closest to the transfer
    /// gate first. Include the two outside faces of the truck circuit when
    /// the station has a connection to the city. Preserve the station plaza.
    func frontage(_ network:StreetNetworkMap)->[Face] {
        var stops=[Face](), roads=[Face]()
        let center=stop.at(0,85), limit=stop.half+142+volume*116
        let loops=stop.loadingCircuit()
        let junction=loops.first?.last ?? stop.p
        var truckAccess=false
        for e in network.edges {
            if e.kind == .stationDrive {
                if min(simd_distance(e.a,junction),simd_distance(e.b,junction))<0.05 {truckAccess=true}
                continue
            }
            let dir=e.b-e.a
            let length=simd_length(dir)
            if length<18 {continue}
            let u=dir/length
            let closest=min(length,max(0,simd_dot(center-e.a,u)))
            if simd_distance_squared(center,e.a+u*closest)>limit*limit {continue}
            let bays=max(1,Int(ceil(length/24)))
            let step=length/Double(bays)
            for i in 0..<bays {
                let curb=e.a+u*(step*(Double(i)+0.5))
                let distance=simd_distance(curb,center)
                if distance>limit {continue}
                for side in [-1.0,1] {
                    let axis=u*side, delta=curb+Point(-axis.y,axis.x)*55-stop.p
                    let x=abs(simd_dot(delta,stop.axis)), z=simd_dot(delta,stop.side)
                    if z < 15 && x<stop.half-50 {continue}
                    if !rail.workingEdge(stop.p+delta) {continue}
                    roads.append(Face(curb:curb,axis:axis,width:min(112,length+10),
                                      level:map.ground(curb)+0.19,apron:nil))
                }
            }
        }
        if truckAccess {
            // Survey the actual two loops, including any wharf split.
            // A cul-de-sac on the passenger side cannot qualify.
            for path in loops.dropFirst() {
                guard let q=path.max(by:{ abs(simd_dot($0-stop.p,stop.axis))<abs(simd_dot($1-stop.p,stop.axis)) }),
                      let gate=path.last else {continue}
                let reach=simd_dot(q-stop.p,stop.axis)
                let side=reach>0 ? 1.0 : -1.0
                let end=path.filter { abs(simd_dot($0-q,stop.axis))<0.1 }
                let nose=end.reduce(Point.zero,+)/Double(end.count)
                let rim=stop.half-abs(reach)
                if rim>3 && rim<40 {
                    stops.append(Face(curb:nose,axis:side*stop.side,width:80,
                                      level:stop.level+0.065,apron:rim))
                }
                let extent=abs(simd_dot(q-gate,stop.axis))
                let gap=46+10*(1-volume)
                let pitch=35+9*(1-volume)
                for x in stride(from:gap,to:extent-14,by:pitch) {
                    let face=gate+stop.axis*(x*side)
                    stops.append(Face(curb:face,axis:-stop.axis,width:min(98,x*2-16),
                                      level:stop.level+0.065,apron:4))
                }
            }
        }
        return stops+roads.sorted {simd_distance_squared($0.curb,center)<simd_distance_squared($1.curb,center)}
    }

    struct Parcel {
        let width,depth,setback,level:Double
        let center:Point
    }
    func parcel(_ face:Face,_ mask:GoodsMask)->Parcel? {
        let u=face.axis,v=face.inward
        func occupied(_ q:Point)->Bool {
            mask.contains(q) || rail.near(q) || tile.airport?.reserves(q,margin:70)==true || map.isWet(q)
        }
        // Fit a short approach before granting a building lot. The
        // carrier street and terminal slab own the first few metres.
        let lip=face.apron ?? 6
        var gap=lip+(face.apron==nil ? 7:15)
        while gap<lip+54 && occupied(face.curb+v*gap) {gap+=4}
        guard gap<lip+54 else {return nil}
        var rng=CitySurvey.Random(state:planKey(face.curb+v*2,map.seed))
        let frontage=min(face.width,66+46*rng.draw())
        let requested=45+volume*25+rng.draw()*24
        for scale in [1.0,0.8,0.64,0.46] {
            let w=max(22,frontage*scale), depth=max(26,requested*scale)
            for setback in stride(from:gap,to:lip+77,by:10) {
                let front=face.curb+v*setback
                if occupied(front) {break}
                let center=front+v*(depth/2)
                if occupied(center) {continue}
                let a=u*(w/2), b=v*(depth/2)
                let ring=[center+a+b,center+a-b,center-a+b,center-a-b]
                if ring.contains(where:occupied) {continue}
                if let field=tile.airport, UrbanFabric.approachLimit(field,center:center,dx:a,dz:b)<map.ground(center)+30 {continue}
                var low=Double.infinity, high = -Double.infinity
                var clear=true
                let nx=Int(ceil(w/4)),nz=Int(ceil(depth/4))
                pad: for i in 0...nx {
                    let x=w*(Double(i)/Double(nx)-0.5)
                    for j in 0...nz {
                        let q=front+u*x+v*(depth*Double(j)/Double(nz))
                        if occupied(q) {clear=false;break pad}
                        let y=map.ground(q)
                        low=min(low,y); high=max(high,y)
                        if high-low>2.4 {clear=false;break pad}
                    }
                }
                let floor=high+0.16
                if !clear || abs(floor-face.level)>(setback-lip)*0.073 {continue}
                let n=Int(ceil((setback-lip)/3))
                drive: for i in 0...n {
                    let t=Double(i)/Double(n), span=blend(lip,setback,t)
                    for x in [-3.8,0,3.8] {
                        let q=face.curb+v*span+u*x
                        let own=face.apron != nil ? span<lip+17:span<19
                        if (!own && occupied(q)) || map.isWet(q) ||
                            blend(face.level,floor,t)<map.ground(q)-0.1 {clear=false;break drive}
                    }
                }
                if clear {return Parcel(width:w,depth:depth,setback:setback,level:floor,center:center)}
            }
        }
        return nil
    }

    func develop(_ network:StreetNetworkMap,mask:inout GoodsMask,
                 clear:inout Clearing,kit:inout CivicBatch)->Int {
        var count=0
        for face in frontage(network) {
            guard let site=parcel(face,mask) else {continue}
            let p=site.center,u=face.axis,v=face.inward
            let seed=planKey(p,map.seed), yaw=atan2(u.y,u.x)
            let w=site.width,d=site.depth
            let floor=site.level
            let model=industry(w,d,seed:seed)
            model.emit(to:&kit,center:p,yaw:yaw,datum:floor)
            let start=face.apron.map { max(3.4,$0-0.6) } ?? 3.2
            if start>10 {
                kit.add("surface",face.curb+v*(start/2),face.level,yaw,7.6,1,start+0.3,0x575c5d,6)
            }
            let front=face.curb+v*site.setback, curb=face.curb+v*start
            let lane=(front+curb)/2
            kit.add("block",lane,face.level-2.97,yaw,8.5,3,site.setback-start+0.3,
                    0x827f78,6,rise:floor-face.level)
            kit.add("surface",lane,face.level+0.058,yaw,7.6,1,site.setback-start+0.5,
                    0x575c5d,6,rise:floor-face.level)
            for x in stride(from:-w/2,through:w/2+3,by:4) {
                for z in stride(from:-d/2,through:d/2+3,by:4) {
                    let q=p+u*x+v*z
                    mask.reserve(q-3,q+3)
                    clear.reserve(q,6)
                }
            }
            for z in stride(from:start,to:site.setback,by:4) {
                let q=face.curb+v*z
                mask.reserve(q-5,q+5)
                clear.reserve(q,7)
            }
            count+=1
            if count>=Int(12+volume*35) {break}
        }
        return count
    }

    /// Divide each working pad between the truck court, unloading bays,
    /// production sheds and storage. Narrow sites receive small workshops.
    func industry(_ w:Double,_ depth:Double,seed:UInt32)->SiteModel {
        var lot=SiteModel(width:w,depth:depth,seed:seed)
        var rng=CitySurvey.Random(state:seed)
        let tone=[0x9a6750,0x978678,0x889592,0xb0a899,0x978c73][Int(rng.draw()*5)]
        let roof=[0xc3bfb2,0x859c9f,0xadadab,0x8f9d9d][Int(rng.draw()*4)]
        let tank=w>43 && depth>39 && rng.draw()<0.33
        let hold=tank ? 17.0:0.0
        let apron=min(25,depth*(0.39+0.10*rng.draw()))
        let h=7+floor(0.075*w+5*rng.draw())
        let span=w-6-hold, long=depth-apron-2.8
        let face=apron-depth/2, x = -hold/2, z=face+long/2
        lot.box(0,0,-3,w,3,depth,0x93918a,6)
        lot.box(x,z,0,span,h,long,tone,19)
        lot.box(x,z,h,span+0.8,0.48,long+0.8,roof)
        let bays=max(2,Int(span/10.7)), step=span/Double(bays)
        let northLight=long>18 && rng.draw()<0.51
        if northLight {
            lot.part("sawtooth",x,z,h+0.48,span-0.8,2.2,long-1,0x8b9998,13)
        }
        for i in 0..<bays {
            let bay=x-span/2+(Double(i)+0.5)*step
            lot.box(bay,face,0,5,4.9,0.8,0x424c4e)
            lot.box(bay,face-0.9,5.1,6.5,0.46,2.3,0x496d77)
            if !northLight {
                lot.box(bay,z,h+0.49,2.65,0.27,long-6,0x718b91)
                if i%2==0 {lot.part("chiller",bay,z+long/2-2,h+0.49,3.8,1.4,2.2,0xb6bebc)}
            }
            if abs(bay)<4.8 {continue}
            let paint=[0xb14d35,0x3c717c,0xa49168,0xddd5c3][Int(rng.draw()*4)]
            if apron>18 && rng.draw()<0.5 {
                lot.box(bay,face-7.6,0,2.59,1.15,12.35,0x454744)
                lot.part("container",bay,face-7.6,1.16,12.18,2.59,2.44,paint,0,0,.pi/2)
                lot.part("van",bay,face-15.5,0,2.56,3.06,3.27,0xe4e2d6)
            } else if rng.draw()<0.65 {
                lot.part("van",bay,face-4.3,0,2.5,2.86,6.4,paint)
            }
        }
        if tank {
            let n=Int((depth-8)/12), aisle=w/2-10
            let height=12+rng.draw()*9
            for j in 0..<n {
                let row=depth/2-8-Double(j)*12
                lot.part("drum",aisle,row,0,10.3,height,10.3,0xc1bfb6,6)
                lot.part("drum",aisle,row,height-1.1,10.58,0.7,10.58,0x9c5f42)
            }
            let run=Double(n-1)*12
            lot.box(aisle,depth/2-8-run/2,height,1.4,1.2,run+3,0x666a6a)
        }
        return lot
    }
}
