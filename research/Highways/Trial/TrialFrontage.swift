import Foundation
import simd

extension TrialPlan {
    /// After plots have been granted, only give a remnant a use if it has
    /// independent street access. Check the rendered footprints too, including
    /// town buildings and railway shelters which predate the block survey.
    func infill(_ tile:CruiseColumn,_ map:Landscape,_ mask:inout PlantingMask,
                to bytes:inout Data,directory d:inout Directory) {
        guard let network=d.streetNetwork else {return}
        let stations=d.regionalRail?.stops.filter{$0.passenger} ?? []
        let metro=d.metroRail?.lines.flatMap { line in line.stops.map {line.nodes[$0].p} } ?? []
        guard !stations.isEmpty || !lines.isEmpty || !metro.isEmpty else {return}
        let exposure=TrialExposure(lines)
        var catchments=Clearing(), plots=0, trees=0
        var kit=CivicBatch()
        for stop in stations {catchments.reserve(stop.p,450)}
        var transfer=Clearing()
        for stop in metro {
            catchments.reserve(stop,128)
            transfer.reserve(stop,118)
        }
        if let cut {
            for j in stride(from:-820.0,through:820,by:80) {catchments.reserve(cut.p+cut.u*j,144)}
        }
        for p in joining {catchments.reserve(p,245)}
        let parks=d.publicSpaces + d.facilities.map(\.pad)
        var recreation=Clearing()
        for park in parks where catchments.contains(park.point(0,0)) {
            recreation.reserve(park.point(0,0),0.56*hypot(park.width,park.depth))
        }
        func available(_ q:Point)->Bool {
            if mask.contains(q) || recreation.contains(q) || map.isWet(q) || map.ground(q)<1 {return false}
            if tile.airport?.reserves(q,margin:70)==true || port?.excludesHousing(q)==true {return false}
            return d.regionalRail?.near(q) != true && d.metroRail?.near(q) != true
        }
        for e in network.edges where e.kind != .regional {
            let span=simd_distance(e.a,e.b)
            if span<27 || !catchments.contains((e.a+e.b)/2) {continue}
            let along=(e.b-e.a)/span
            for sign in [-1.0,1] {
                let u=along*sign,v=Point(-u.y,u.x)
                let key=planKey(e.a+v*8,map.seed)
                var rng=CitySurvey.Random(state:key)
                // Small lots can complete an older station terrace where a
                // single large development could not clear a neighbouring roof.
                let stopSide=transfer.contains((e.a+e.b)/2) ||
                    stations.contains{simd_distance($0.p,(e.a+e.b)/2)<340}
                let bays=max(1,Int(span/((stopSide ? 24:34)+17*rng.draw())))
                let interval=span/Double(bays)
                for i in 0..<bays {
                    let curb=e.a+along*(interval*(Double(i)+0.5))
                    let atStation=transfer.contains(curb) || stations.contains{simd_distance($0.p,curb)<420}
                    let hot=approachLand.contains(curb) || rampLand.contains(curb) || (cut?.nearby(curb) ?? false)
                    if !atStation && (!hot || rng.draw()>0.7) {continue}
                    let seed=planKey(curb+v*17,map.seed)
                    let compact=stopSide && atStation && span>33
                    let w=min(interval-6,compact ? 12+9*rng.draw():20+19*rng.draw())
                    let depth=compact ? 11+6*rng.draw():17+12*rng.draw()
                    let back=(atStation ? (compact ? 24.0:29.0):24.0)+depth/2
                    let p=curb+v*back
                    if !available(p) || reserve.contains(p) {continue}
                    let y=map.ground(p)
                    let a=u*(w/2),b=v*(depth/2)
                    let extent=simd_abs(a)+simd_abs(b)+1.0
                    let vertices=[p-a-b,p+a-b,p+a+b,p-a+b]
                    guard vertices.allSatisfy({abs(map.ground($0)-y)<0.95}) else {continue}
                    // Cover the pad at half the mask cell pitch. Avoid even a
                    // partial intrusion into an existing rail or road strip.
                    let nx=Int(ceil(w/4)),nz=Int(ceil(depth/4))
                    var free=true
                    test: for ix in 0...nx {
                        let x=w*(Double(ix)/Double(nx)-0.5)
                        for iz in 0...nz {
                            let q=p+u*x+v*(depth*(Double(iz)/Double(nz)-0.5))
                            if !available(q) || reserve.contains(q) {free=false;break test}
                        }
                    }
                    if !free || !available(curb+v*23) || reserve.contains(curb+v*15) {continue}
                    if abs(map.ground(curb)-y)>back*0.05 {continue}
                    let pressure=tile.metro.sample(tile.origin+p,elevation:y)
                    let employment=pressure.jobs+0.45*pressure.density
                    let parking=exposure.unsuitable(p,a,b) || (!compact && atStation && rng.draw()<max(0.18,0.54-0.4*employment))
                    let angle=atan2(u.y,u.x)
                    let height=Double(3+Int(2*rng.draw()+employment*4))*3.38
                    if let field=tile.airport, UrbanFabric.approachLimit(field,center:p,dx:a,dz:b)<y+height+3 {continue}
                    let gradeX=(map.ground(p+a)-map.ground(p-a))/w
                    let gradeZ=(map.ground(p+b)-map.ground(p-b))/depth
                    if parking {
                        if compact {continue}
                        let lot=SiteModel.streetParking(width:w,depth:depth,seed:seed)
                        lot.emit(to:&kit,center:p,yaw:angle,datum:y+0.17,gradeX:gradeX,gradeZ:gradeZ)
                    } else {
                        let finish=[0xc9b08e,0xb36d50,0xd6c5ac,0xb3b9b8,0x8c675b][Int(seed%5)]
                        var site=SiteModel(width:w,depth:depth,seed:seed)
                        site.plate(0,0,w,depth,0xada89e,52,0.11)
                        let ww=w-3,dd=depth-5
                        site.box(0,0.7,-1.1,ww,5.4,dd,0x465967,2)
                        site.box(0,0.7,4.3,ww-1.4,height-4.3,dd-2,finish,19)
                        site.box(0,0.7,height,ww-1,0.41,dd-1.5,0x716e66)
                        site.box(0,0.7,height+0.4,ww-2.3,0.25,dd-3,0xa5a298)
                        site.box(ww*0.23,dd*0.23,height+0.62,4,1.9,5,0xd5d0bf)
                        site.box(0,-dd/2-0.2,3.36,ww*0.7,0.48,3.3,0xe0d9cd)
                        for side in [-1.0,1] {
                            site.box(side*(ww/2-0.7),-dd/2+0.68,-0.3,1.5,4.8,1.1,finish)
                            site.part("crown",side*ww*0.39,-depth/2+1.75,0.22,4.9,6.8,4.9,0x557042,9)
                        }
                        site.emit(to:&kit,center:p,yaw:angle,datum:y,gradeX:gradeX,gradeZ:gradeZ)
                    }
                    let front=p-b,entry=curb+v*5.2
                    let rise=map.ground(front)-map.ground(entry)
                    kit.add("surface",(entry+front)/2,map.ground(entry)+0.18,angle,
                            parking ? 6.6:3.1,1,simd_distance(entry,front)+0.5,
                            parking ? 0x646562:0xb7afa5,6,rise:rise)
                    mask.reserve(p-extent,p+extent)
                    mask.reserve(simd_min(entry,front)-2,simd_max(entry,front)+2)
                    plots+=1
                }
            }
        }

        // Continue the passenger bay along the surveyed platform. Its
        // existing two ends are better access points than a distant side
        // street behind the tracks. Raised stations need a different access.
        for stop in stations where stop.half>115 && abs(stop.level-map.ground(stop.p))<6 {
            let u=stop.axis, v = -stop.side, yaw=atan2(u.y,u.x)
            for sign in [-1.0,1] {
                let drive=network.edges.filter { edge in
                    guard edge.kind == .stationDrive else {return false}
                    let d=(edge.a+edge.b)/2-stop.p
                    return abs(simd_dot(d,v)-27)<1 && abs(simd_dot(d,u))<stop.half &&
                        abs(simd_dot(edge.a-edge.b,v))<1
                }.flatMap{[$0.a,$0.b]}
                guard let nose=drive.max(by:{ simd_dot($0-stop.p,u)*sign<simd_dot($1-stop.p,u)*sign }) else {continue}
                let reach=simd_dot(nose-stop.p,u)*sign
                let width=stop.half-reach-19
                if reach<18 || width<28 {continue}
                let demand=tile.metro.sample(tile.origin+nose,elevation:stop.level)
                var rng=CitySurvey.Random(state:planKey(nose,map.seed))
                // Divide what remains after the access bay. Test smaller
                // grants where a large one is obstructed, keeping the lane
                // continuous to every accepted entrance.
                var station=reach, built=reach
                while station<stop.half-34 {
                    let w=min(stop.half-station-12,34+25*rng.draw())
                    if w<25 {break}
                    let run=sign*(station+6+w/2)
                    let gate=stop.at(run,-27)
                    let depth=23+18*rng.draw()
                    let key=planKey(gate,map.seed)
                    station+=w+5
                    let a=u*(w/2), b=v*(depth/2)
                    let extent=simd_abs(a)+simd_abs(b)+1
                    for setback in stride(from:26.0,through:70.0,by:8) {
                        let center=gate+v*(setback+depth/2)
                        let edge=gate+v*setback
                        if !available(center) || reserve.contains(center) {continue}
                        let y=map.ground(center)
                        let ramp=map.ground(edge)+0.17-stop.level
                        if abs(ramp)>setback*0.068 {continue}
                        if let field=tile.airport, UrbanFabric.approachLimit(field,center:center,dx:a,dz:b)<y+43 {continue}
                        var ok=true
                        for i in 0...14 {
                            for j in 0...11 {
                                let q=center+a*(Double(i)/7-1)+b*(Double(j)/5.5-1)
                                if !available(q) || reserve.contains(q) || abs(map.ground(q)-y)>1.6 {ok=false;break}
                            }
                            if !ok {break}
                        }
                        if !ok {continue}
                        for t in stride(from:6.0,to:setback,by:3) {
                            let q=gate+v*t
                            if map.isWet(q) || reserve.contains(q) || (t>21 && mask.contains(q)) ||
                               (t>7 && abs(stop.level+t*ramp/setback-map.ground(q))>1.9) {ok=false;break}
                        }
                        if !ok {continue}
                        let gx=(map.ground(center+a)-map.ground(center-a))/w
                        let gz=(map.ground(center+b)-map.ground(center-b))/depth
                        let rooms=w>36 && depth>=30 && rng.draw()<0.46+0.4*demand.jobs
                        let model=rooms ?
                            SiteModel.streetHotel(width:w,depth:depth,seed:key,floors:4+Int(4*rng.draw())) :
                            SiteModel.streetParking(width:w,depth:depth,seed:key)
                        model.emit(to:&kit,center:center,yaw:yaw,datum:y+0.17,gradeX:gx,gradeZ:gz)
                        // Keep the approach visibly supported where the
                        // station deck is above the unmodified ground.
                        kit.add("block",(gate+edge)/2,stop.level-1.93,yaw,
                                8,1.96,setback+0.18,0x727474,6,rise:ramp)
                        kit.add("surface",(gate+edge)/2,stop.level+0.06,yaw,
                                6.65,1,setback+0.22,0x51575b,6,rise:ramp)
                        mask.reserve(center-extent,center+extent)
                        mask.reserve(simd_min(gate,edge)-3,simd_max(gate,edge)+3)
                        built=abs(run)+6
                        plots+=1
                        break
                    }
                }
                if built>reach {
                    let lane=stop.at(sign*(reach+built)/2,-27)
                    kit.add("surface",lane,stop.level+0.02,yaw,built-reach+0.25,1,
                            8.5,0x54595c,6)
                    for t in stride(from:reach+6,to:built-3,by:12) {
                        let tree=stop.at(sign*t,-18)
                        kit.add("crown",tree,stop.level+0.03,yaw,6.2,8+rng.draw()*3,6.2,0x55703f,9)
                    }
                }
            }
        }

        // Plant only after all real street and building envelopes are known.
        // Wider groups take up residual land outside the walls, single trees
        // fit in short, otherwise unbuildable gaps.
        for line in lines where line.kind=="main" || line.kind=="ramp" {
            var rng=CitySurvey.Random(state:line.seed)
            let radius=line.kind=="main" ? 4.4+3.6*Double(line.lanes):3.7
            for i in line.points.indices {
                let p=line.points[i], u=line.direction(i),v=Point(-u.y,u.x)
                let atCut=cut?.nearby(p) ?? false
                if !atCut && line.kind=="main" && !approachLand.contains(p) && rng.draw()>0.32 {continue}
                for sign in [-1.0,1.0] {
                    let samples=atCut ? 3:1
                    for j in 0..<samples {
                        let gap=radius+6+Double(j)*11+rng.draw()*5
                        let q=p+v*(sign*gap)+u*(rng.draw()*6-3)
                        if !available(q) || (atCut && walls.contains(q)) {continue}
                        let h=6+rng.draw()*7
                        kit.add("crown",q,map.ground(q)-0.33,rng.draw()*6.28,h*0.72,h,h*0.72,
                                [0x455f36,0x698643,0x516b37,0x587b42][Int(rng.draw()*4)],9)
                        mask.reserve(q-2,q+2)
                        trees+=1
                    }
                }
            }
        }
        kit.write(to:&bytes,directory:&d)
        if ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] != nil {
            print("FRONTAGE",map.seed,tile.key,tile.row,"plots",plots,"trees",trees)
        }
    }
}

private extension TrialCut {
    func nearby(_ q:Point) -> Bool {
        abs(simd_dot(q-p,u))<run+325 && abs(simd_dot(q-p,Point(-u.y,u.x)))<145
    }
}
