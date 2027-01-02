import Foundation
import simd

/// The land between a slip road and a fast carriageway is useful for a
/// planted screen or servicing, even when the city could fit apartments on it.
struct TrialExposure {
    private var fast = PavementSetbacks(), slip = PavementSetbacks(), edge = PavementSetbacks()
    init(_ lines:[TrialLine]) {
        for line in lines where line.kind=="main" || line.kind=="ramp" {
            let main = line.kind=="main"
            let r = main ? 4.4+3.6*Double(line.lanes):3.65
            for (a,b) in zip(line.points,line.points.dropFirst()) {
                edge.street(a,b,halfWidth:r+(main ? 8:12))
                if main { fast.street(a,b,halfWidth:r+46) }
                else { slip.street(a,b,halfWidth:r+39) }
            }
        }
    }
    func exposed(_ p:Point) -> Bool { edge.contains(p) || (slip.contains(p) && fast.contains(p)) }
    /// Exclude residences across the noise envelope. A street-facing
    /// business can use a clipped grant, except in a narrow gore with
    /// no space left for either a door or servicing away from the deck.
    func pinched(_ p:Point,_ a:Point,_ b:Point) -> Bool {
        if edge.contains(p) {return true}
        let door=p-b
        return edge.contains(door) && (edge.contains(door-a) || edge.contains(door+a))
    }
    func unsuitable(_ p:Point,_ a:Point,_ b:Point) -> Bool {
        exposed(p) || exposed(p-a-b) || exposed(p+a-b) || exposed(p+a+b) || exposed(p-a+b)
    }
}

extension TrialPlan {
    /// Try remaining privately accessible frontages AFTER the primary grants,
    /// freight works and public facilities are known. An incomplete block can
    /// have a perfectly serviceable street on its other side.
    func reclaim(_ tile:CruiseColumn,_ map:Landscape,_ mask:inout PlantingMask,
                 clear:inout Clearing,to bytes:inout Data,directory d:inout Directory) {
        guard let network=d.streetNetwork, tile.metro.urbanWeight>0,
              !lines.isEmpty || d.metroRail?.lines.isEmpty==false || tile.airport != nil ||
                d.regionalRail?.links.isEmpty==false else { return }
        var kit=CivicBatch(), transit=d.regionalRail?.access ?? StationAccess()
        let exposure=TrialExposure(lines)
        var zone=Clearing(), freight=Clearing(), playing=Clearing(), corridor=Clearing()
        for line in lines {
            for i in stride(from:0,to:line.points.count,by:6) {
                zone.reserve(line.points[i],290)
                corridor.reserve(line.points[i],190)
            }
        }
        if let rail=d.regionalRail {
            for link in rail.links {
                for node in link.route.samples {
                    zone.reserve(node.point,158)
                    freight.reserve(node.point,121)
                }
            }
            for stop in rail.stops where stop.passenger || stop.freight {zone.reserve(stop.p,440)}
        }
        for line in d.metroRail?.lines ?? [] {
            for i in line.stops {
                transit.add(line.nodes[i].p)
                zone.reserve(line.nodes[i].p,880)
            }
        }
        if let field=tile.airport {
            let size=field.halfSize
            for sign in [-1.0,1] {
                for i in stride(from:-size.x,through:size.x,by:185) {
                    zone.reserve(field.world(Point(i,sign*size.y)),380)
                }
                for i in stride(from:-size.y,through:size.y,by:185) {
                    zone.reserve(field.world(Point(sign*size.x,i)),380)
                }
            }
        }
        var occupancy=TrialLotMask()
        occupancy.protect(d.draws,bytes)
        for park in d.publicSpaces+d.facilities.map(\.pad) {
            let r=simd_abs(park.axis)*(park.width*0.5)+simd_abs(park.normal)*(park.depth*0.5)
            occupancy.reserve(park.center-r,park.center+r)
            if [.football,.athletics,.tennis,.basketball].contains(park.use) {
                playing.reserve(park.center,160)
            }
        }

        var courts=0, fields=0, services=0, offices=0, workshops=0, trees=0
        var sites=[(Point,Point,Double,Double,UInt32,Bool)]()
        let wetLimit=CruiseColumn.width/2-4
        func dry(_ p:Point)->Bool {
            max(abs(p.x),abs(p.y))<wetLimit && map.ground(p)>1 && !map.isWet(p) &&
                tile.airport?.reserves(p,margin:35) != true && port?.excludesHousing(p) != true
        }
        func open(_ p:Point)->Bool {
            !occupancy.contains(p) && !reserve.contains(p) && dry(p) &&
                d.regionalRail?.near(p) != true && d.metroRail?.station(p) != true
        }
        // The coarse metro corridor includes the spaces behind the tracks.
        // Use the actual deck, station platforms and depot outline there.
        var track=PavementSetbacks()
        for line in d.metroRail?.lines ?? [] {
            for (a,b) in zip(line.nodes,line.nodes.dropFirst()) {track.street(a.p,b.p,halfWidth:11.5)}
        }
        // Long unobstructed edges get first refusal on a full pitch. A
        // shorter court, or a row of separate grants, may still fit later.
        for pass in 0..<3 {
            let sport=pass==0
            for e in network.edges where e.kind == .metro || e.kind == .connector {
                let span=simd_distance(e.a,e.b)
                if span < (sport ? 64:34) || !zone.contains((e.a+e.b)/2) {continue}
                let line=(e.b-e.a)/span
                let middle=(e.a+e.b)/2
                // Streets within a block or two of a fast road share a
                // building line. Use local market pressure to switch from
                // freestanding lots to a contiguous commercial frontage.
                let frontage:Bool
                if corridor.contains(middle) {
                    let value=tile.metro.sample(tile.origin+middle,elevation:map.ground(middle))
                    frontage=value.density+0.48*value.jobs+0.35*transit.strength(middle)>0.53
                } else {frontage=false}
                for sign in [-1.0,1] {
                    let u=line*sign,v=Point(-u.y,u.x), angle=atan2(u.y,u.x)
                    let key=planKey(e.a+v*31,map.seed)
                    var rng=CitySurvey.Random(state:key)
                    let row=frontage && !sport
                    let margin=row ? min(12,span*0.21):5
                    let pitch=sport ? span:pass==2 ? 20.0:(row ? 23:28)+11*rng.draw()
                    let bays=sport ? 1:max(1,Int((span-(row ? 2*margin:8))/pitch))
                    let interval=(span-2*margin)/Double(bays)
                    // Neighbours along this one side have disjoint titles.
                    // Publish them together so rasterized diagonal corners
                    // cannot consume the next title of the same row.
                    var grants=[(Point,Point)]()
                    for bay in 0..<bays {
                        let curb=e.a+line*(margin+interval*(Double(bay)+0.5))
                        if occupancy.contains(curb+v*24) || !open(curb+v*(row ? 21:27)) {continue}
                        // Determine what the sidewalk actually occupied. A wide
                        // avenue or oblique corner can require a deeper gate.
                        var setback=11.0
                        while setback<24 && occupancy.contains(curb+v*setback) {setback+=2}
                        if setback>23 {continue}
                        if row {
                            // Test the whole face of the shop against the
                            // sidewalk. A single clear point at the door
                            // need not imply space under either corner.
                            let reach=min(21,interval/2-1.0)
                            var face=setback
                            while face<setback+6 {
                                if !(-3...3).contains(where:{ j in
                                    occupancy.contains(curb+v*face+u*(Double(j)*reach/3))
                                }) {break}
                                face+=1.5
                            }
                            if face<setback+6 {setback=face}
                        }
                        setback+=1.6
                        let field=tile.metro.sample(tile.origin+curb,elevation:map.ground(curb))
                        let walk=transit.strength(curb)
                        let industry=freight.contains(curb) && walk<0.55 || d.regionalRail?.goods(curb)==true
                        guard field.density+0.28*walk>0.32 || industry && field.density>0.22 else {continue}
                        let seed=planKey(curb+v*9,map.seed)
                        let jobs=field.jobs+walk*0.55
                        if sport {
                            if industry || walk>0.68 || playing.contains(curb+v*40) {continue}
                            if frontage && rng.draw()<min(0.86,0.34+0.36*jobs+0.17*field.density) {continue}
                        }
                        let wide=min(sport ? 115:44,interval-(row ? 1.2:5))
                        let trials:[(Double,Double)]
                        if sport {
                            if rng.draw()>0.74 && wide<74 {continue}
                            trials=[(wide,72),(min(96,wide),54),(min(76,wide),40),(min(74,wide),22),(min(40,wide),21)]
                        } else {
                            let demand=min(1,field.density*0.8+jobs)
                            let width=row ? wide:min(wide,23+17*rng.draw())
                            if row {
                                trials=[(width,26+10*demand),(width,24),(width,17),
                                        (width*0.81,23),(width*0.81,15),(min(width,16),12)]
                            } else {
                                trials=[(width,26+10*demand),(width,20),(min(width,19),16),(14,12)]
                            }
                        }
                        for (w,depth) in trials {
                            if w<14 || (sport && (w<39 || (depth>42 && w<depth*1.33))) {continue}

                            let p=curb+v*(setback+depth/2)
                            if !open(p) {continue}
                            let a=u*(w/2), b=v*(depth/2), y=map.ground(p)
                            let noisy=exposure.unsuitable(p,a,b)
                            if sport && noisy {continue}
                            let gx=(map.ground(p+a)-map.ground(p-a))/w
                            let gz=(map.ground(p+b)-map.ground(p-b))/depth
                            guard hypot(gx,gz)<(sport ? 0.024:0.048),
                                  abs(y-gz*depth/2-map.ground(curb))<0.89 else {continue}
                            let nx=Int(ceil(w/3)), nz=Int(ceil(depth/3))
                            var ok=true, shift=0.0
                            test: for i in 0...nx {
                                let x=w*(Double(i)/Double(nx)-0.5)
                                for j in 0...nz {
                                    let z=depth*(Double(j)/Double(nz)-0.5)
                                    let q=p+u*x+v*z
                                    if !open(q) || track.contains(q) {ok=false;break test}
                                    let delta=map.ground(q)-(y+gx*x+gz*z)
                                    if abs(delta)>0.32 {ok=false;break test}
                                    shift=max(shift,delta)
                                }
                            }
                            if !ok {continue}
                            let door=p-b
                            for j in stride(from:9.0,through:setback,by:1.5) {
                                let q=curb+v*j
                                if !dry(q) || reserve.contains(q) || track.contains(q) || (j>setback-1.5 && occupancy.contains(q)) {ok=false;break}
                            }
                            if !ok {continue}
                            let service=(noisy && exposure.pinched(p,a,b)) ||
                                (!row && !sport && walk<0.45 && rng.draw()<0.13 && w>23 && depth>18)
                            let limit=Int(min(w,depth)*(0.29+0.35*walk))+1
                            let floors=min(limit,2+Int(1.5*rng.draw()+1.8*field.density+3*jobs+walk*3))
                            let h=service ? 6.0:sport ? 15.0:industry ? 10.0:Double(floors)*3.35
                            if let airport=tile.airport, UrbanFabric.approachLimit(airport,center:p,dx:a,dz:b)<y+h+3 {continue}
                            let datum=y+shift+0.14
                            if sport {
                                let football=w>=71 && depth>=39
                                let use:PublicSpace.Use=football ? .football:rng.draw()>0.48 ? .tennis:.basketball
                                let park=PublicSpace(center:p,axis:u,width:w,depth:depth,datum:datum,
                                    gradeX:gx,gradeZ:gz,use:use,seed:seed,town:nil,snowy:false,arid:false,
                                    exits:[w/2,w/2,depth/2,depth/2])
                                let model=football ? SiteModel.football(width:w-2,depth:depth-2,seed:seed) :
                                    use == .tennis ? SiteModel.tennis(width:w-2,depth:depth-2,seed:seed) :
                                    SiteModel.basketball(width:w-2,depth:depth-2,seed:seed)
                                var lawn=SiteModel(width:w,depth:depth,seed:seed)
                                lawn.plate(0,0,w,depth,0x759753,4,0)
                                lawn.append(model,at:0,0)
                                lawn.emit(to:&kit,center:p,yaw:angle,datum:datum,gradeX:gx,gradeZ:gz)
                                d.publicSpaces.append(park)
                                playing.reserve(p,frontage ? 340:244)
                                fields+=1
                            } else if service {
                                guard depth>=16 && w>=16 else {continue}
                                SiteModel.streetParking(width:w,depth:depth,seed:seed)
                                    .emit(to:&kit,center:p,yaw:angle,datum:datum,gradeX:gx,gradeZ:gz)
                                services+=1
                            } else {
                                let finish=FacadeStyle.make(use:industry ? .workshop:.office,
                                    neighborhood:industry ? .industrial:jobs>0.5 ? .downtown:.oldTown,
                                    seed:seed,streetSeed:key)
                                let step=TrialStationFront(width:w,depth:depth,height:h,walk:walk,jobs:jobs,seed:seed)
                                if !industry && !noisy, let step {
                                    step.emit(center:p,axis:u,width:w,depth:depth,height:h,datum:datum,
                                              gx:gx,gz:gz,finish:finish,seed:seed,kit:&kit)
                                    courts+=1
                                    // Keep the next parcel's stochastic choices independent of the massing.
                                    _=rng.draw()
                                } else {
                                    let top=datum+abs(gx*w/2)+abs(gz*depth/2)
                                    let base=y-1.9, sw=w-(row ? 0.64:2.3), sd=depth-3.4
                                    kit.add("surface",p,datum-depth*gz/2,angle,w,1,depth,0xb9b6ac,52,
                                            rise:gz*depth,bank:gx*w)
                                    kit.add("block",p+v*0.55,base,angle,sw,top-base+3.8,sd,
                                            industry ? 0x796e5e:0x485d67,industry ? 13:2)
                                    let setback=rng.draw()*min(3.6,sd*0.19)
                                    let q=p+v*(0.55+setback*0.32)
                                    kit.add("block",q,top+3.65,angle,sw-0.3,h-3.65,sd-setback,
                                            finish.color.rgb,19,trim:finish.encoded())
                                    let roof=q+u*0.15
                                    kit.add(industry ? "sawtooth":"block",roof,top+h-0.08,angle,
                                            sw-0.2,industry ? 2.4:0.62,sd-setback,
                                            industry ? 0x8d9898:0x928b82,0)
                                    if !industry {
                                        let plant=roof+u*(sw*0.19)
                                        kit.add("block",plant,top+h+0.5,angle,sw*0.31,1.6,sd*0.34,0xb8b2a6)
                                        if seed & 1 == 1 {
                                            kit.add("block",roof-u*(sw*0.22),top+h+0.5,angle,
                                                    sw*0.30,0.5,sd*0.54,0x405969)
                                        }
                                        let span=min(10,sw*0.74)
                                        kit.add("block",door+v*1.8,top+3.05,angle,span,0.4,3.4,finish.color.rgb)
                                        for k in [-1.0,1] {
                                            kit.add("block",door+v*0.67+u*(span*k*0.43),datum-1.5,
                                                    angle,0.47,top-datum+4.7,0.58,0x8a8a84)
                                        }
                                    }
                                }
                                if industry {workshops+=1} else {offices+=1}
                            }
                            let gate=curb+v*5, width=service || industry ? 6.1:3.25
                            let start=map.ground(gate)+0.21
                            kit.add("surface",(door+gate)/2,start,angle,width,1,simd_distance(gate,door)+0.35,
                                    service || industry ? 0x686764:0xbcb5aa,6,rise:datum-gz*depth/2-start)
                            let extent=simd_abs(a)+simd_abs(b)+0.65
                            grants.append((p-extent,p+extent))
                            mask.reserve(p-extent,p+extent)
                            let lo=simd_min(gate,door)-width/2,hi=simd_max(gate,door)+width/2
                            grants.append((lo,hi))
                            mask.reserve(lo,hi)
                            clear.reserve(p,max(w,depth)*0.52)
                            sites.append((p,u,w,depth,seed,sport))
                            break
                        }
                    }
                    for (lo,hi) in grants {occupancy.reserve(lo,hi)}
                }
            }
        }
        let hedges=plantCut(map,&kit,&mask,&occupancy)
        // Let adjoining lots share the remaining planted edge. Wait until
        // every frontage has been let so landscaping never prevents a use.
        for (p,u,w,depth,key,sports) in sites {
            let v=Point(-u.y,u.x)
            var rng=CitySurvey.Random(state:key ^ 0xfa173)
            let intervals=max(2,Int(ceil((w+15)/10)))
            for i in 0...intervals {
                let t=Double(i)/Double(intervals)-0.5
                for side in [-1.0,1] {
                    let q=p+u*((w+15)*t)+v*((depth/2+7+6*rng.draw())*side)
                    if !open(q) || track.contains(q) || walls.contains(q) {continue}
                    if side<0 && abs(t*(w+15))<6 {continue}
                    let h=5.0+5*rng.draw()
                    let crown=h*(sports ? 0.8:0.68)
                    let paint=[0x466237,0x7b9144,0x586f3e,0x627c3d][Int(rng.draw()*4)]
                    kit.add("crown",q,map.ground(q)-0.27,rng.draw()*6.28,crown,h,crown,paint,9)
                    occupancy.reserve(q-2.8,q+2.8)
                    mask.reserve(q-2.8,q+2.8)
                    trees+=1
                }
            }
            for side in [-1.0,1] {
                let x=side*(w/2+8)
                for z in stride(from:-depth/2,to:depth/2,by:10.0) {
                    let q=p+u*x+v*z
                    if !open(q) || track.contains(q) || walls.contains(q) {continue}
                    let h=5.0+4*rng.draw()
                    kit.add("crown",q,map.ground(q)-0.28,rng.draw()*6.28,h*0.76,h,h*0.76,0x658346,9)
                    occupancy.reserve(q-2.6,q+2.6)
                    mask.reserve(q-2.6,q+2.6)
                    trees+=1
                }
            }
        }
        // Reclaim the verge beside rail lines. Use actual street and
        // platform footprints for individual roots, including station forecourts.
        func green(_ p:Point,_ tangent:Point,_ offset:Double,_ seed:UInt32) {
            var rng=CitySurvey.Random(state:planKey(p,seed))
            let v=Point(-tangent.y,tangent.x)
            for sign in [-1.0,1] {
                for j in 0..<3 {
                    let q=p+v*(sign*(offset+11*Double(j)+rng.draw()*6))
                    if occupancy.contains(q) || !dry(q) || reserve.contains(q) || walls.contains(q) ||
                       d.metroRail?.station(q)==true || d.regionalRail?.facilities.contains(q)==true {continue}
                    let h=5+7*rng.draw()
                    kit.add("crown",q,map.ground(q)-0.26,rng.draw()*6.28,h*0.68,h,h*0.68,
                            rng.draw()<0.45 ? 0x577739:0x436538,9)
                    mask.reserve(q-2,q+2)
                    occupancy.reserve(q-3,q+3)
                    trees+=1
                }
            }
        }
        for line in d.metroRail?.lines ?? [] {
            for i in line.nodes.indices {
                let p=line.nodes[i].p
                if zone.contains(p) {
                    green(p,line.axis(i),15,map.seed)
                    green(p+line.axis(i)*15,line.axis(i),15,map.seed)
                }
            }
        }
        for link in d.regionalRail?.links ?? [] {
            for (a,b) in zip(link.route.samples,link.route.samples.dropFirst()) {
                let dir=b.point-a.point
                let n=max(1,Int(ceil(simd_length(dir)/15)))
                if simd_length(dir)<1 {continue}
                for k in 0..<n {
                    let p=a.point+dir*(Double(k)/Double(n))
                    if tile.metro.sample(p+tile.origin,elevation:a.level).density<0.21 {continue}
                    green(p,simd_normalize(dir),16,map.seed)
                }
            }
        }
        // Retain a planted screen rather than reintroducing housing on a
        // sliver caught between the main deck and a climbing ramp.
        for line in lines where line.kind=="ramp" || line.kind=="main" {
            var rng=CitySurvey.Random(state:line.seed ^ 0xf1346)
            let r=line.kind=="main" ? 4.4+Double(line.lanes)*3.6:3.65
            for i in line.points.indices {
                let p=line.points[i],u=line.direction(i),v=Point(-u.y,u.x)
                for sign in [-1.0,1] {
                    let q=p+v*(sign*(r+8+17*rng.draw()))
                    if !exposure.exposed(q) || occupancy.contains(q) || !dry(q) || walls.contains(q) {continue}
                    let h=5.1+4*rng.draw()
                    kit.add("crown",q,map.ground(q)-0.2,rng.draw()*6.28,h*0.67,h,h*0.67,0x546f39,9)
                    occupancy.reserve(q-2.3,q+2.3)
                    mask.reserve(q-2.3,q+2.3)
                    trees+=1
                }
            }
        }
        kit.write(to:&bytes,directory:&d)
        if ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] != nil {
            print("REUSE",map.seed,tile.key,tile.row,"sports",fields,"work",offices,"industry",workshops,
                  "parking",services,"screen",trees,"hedgeMetres",hedges,"courts",courts)
        }
    }
}
