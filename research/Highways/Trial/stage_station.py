"""Fit the trial's passenger buildings to the surveyed railways."""


def stage_station(patch):
    patch("UrbanFabric", "rail.emit(streets,ground:height,kit:&civic",
          "rail.emit(streets,tile:tile,paving:paving,ground:height,kit:&civic")
    patch("MetroRail", "func emit(_ roads:Clearing, ground:",
          "func emit(_ roads:Clearing, tile:CruiseColumn, paving:PavementSetbacks, ground:")
    # A parapet belongs on open viaducts. At stations it would stand
    # between the train doors and the waiting passengers.
    patch("MetroRail", "            for i in -3..<(end+3) {",
          """            let platforms = line.stops.map {
                TrialStation.metroPlan(lines,index:index,stop:$0,tile:tile,ground:ground)
            }
            for i in -3..<(end+3) {""")
    patch("MetroRail", """                for sign in [-1.0,1.0] {
                    let track = p+normal*(sign*2.38)""",
          """                let k = Int((Double(i)/Double(line.spacing)).rounded())
                let start = Double(i-k*line.spacing)*Self.step
                let railing = platforms[k].parapet(start:start,step:Self.step)
                for sign in [-1.0,1.0] {
                    let track = p+normal*(sign*2.38)""")
    patch("MetroRail", """                    kit.add("block",p+normal*(sign*5.18),a.y-0.09,yaw,0.27,0.89,Self.step+0.36,edge,rise:rise)""",
          """                    if let exposed = railing {
                        let length = exposed.upperBound-exposed.lowerBound
                        let shift = exposed.lowerBound-start+(length-Self.step)/2
                        let q = p+u*shift+normal*(sign*5.18)
                        kit.add("block",q,a.y-0.09,yaw,0.27,0.89,length+0.02,edge,rise:rise)
                    }""")
    # Keep the lift frontage clear of trees and furniture. The old planter
    # spacing was independent of the entrance, including on the crossing.
    patch("MetroRail", """                    let stop = abs(i-Int((Double(i)/Double(line.spacing)).rounded())*line.spacing)<=2""",
          """                    let stop = abs(start+Self.step/2+z)<platforms[k].length/2+5""")
    patch("MetroRail", """                    for side in [-1.0,1.0] {
                        let q = c+normal*side*(stop ? 14.8:7.2)
                        if roads.contains(q) || (stop && abs(i)%2==0) { continue }
                        if abs(i-line.interchange)<=2 && lines.count>1 { continue }
                        if z==0 {
                            kit.add("crown",q,ground(q)-0.32,yaw,6.4,8.4,6.4,side<0 ? 0x48703d:0x648544,9)
                        } else if stop {
                            kit.add("bench",q,ground(q)+0.16,yaw+1.57,2.6,1.3,0.9,0x555453,0,1)
                        }
                    }""",
          """                    if stop || z != 0 { continue }
                    for side in [-1.0,1.0] {
                        let q = c+normal*side*7.2
                        if roads.contains(q) || abs(i-line.interchange)<=2 && lines.count>1 { continue }
                        kit.add("crown",q,ground(q)-0.32,yaw,6.4,8.4,6.4,side<0 ? 0x48703d:0x648544,9)
                    }""")
    patch("MetroRail", """                let yaw = atan2(u.y,u.x)
                let hub = i==line.interchange
                let len = hub ? 146.0:122.0
                let terminus = i==0 || i==end
                // At a terminus the two roofs meet over the reversing
                // trains. At a transfer keep the mezzanine clear above.
                let cover = terminus ? 11.35:7.1
                let roof = SiteModel.platformRoof(length:len-18,depth:cover,
                                                  color:line.color,terminus:terminus)
                for sign in [-1.0,1.0] {
                    let q = node.p+v*(sign*7.95)
                    kit.add("block",q,node.y-1.43,yaw,len,2.49,6.95,edge)
                    kit.add("surface",q-v*(sign*2.96),node.y+1.08,yaw,len,1,0.55,0xf4c450)
                    roof.emit(to:&kit,center:node.p+v*(sign*(11.35-cover/2)),
                              yaw:sign<0 ? yaw:yaw + .pi,datum:node.y+1.06)
                    // Ticket and lift towers. Put entrances on a clear side
                    // of the track where a pedestrian can approach from below.
                    for x in [sign*38,-sign*38,sign*51,-sign*51,sign*25] {
                        let access = q+u*x+v*sign*5.8
                        if roads.contains(access) || (index>0 && abs(x)<27) { continue }
                        let groundY = ground(access)
                        kit.add("surface",access,groundY+0.17,yaw,15.8,1,13.4,0xc4bbaa,45)
                        kit.add("block",access,groundY-0.38,yaw,9,node.y-groundY+5.9,6.2,0x8bafb0,40)
                        kit.add("block",access,node.y+5.48,yaw,10,0.82,7.6,line.color)
                        kit.add("block",access+v*sign*3.8,groundY+3.2,yaw,9,0.38,3.7,edge)
                        break
                    }""",
          """                let yaw = atan2(u.y,u.x)
                TrialStation.metro(lines,index:index,stop:i,tile:tile,plan:platforms[i/line.spacing],
                                   roads:roads,paving:paving,ground:ground,kit:&kit)
                let terminus = i==0 || i==end
                for sign in [-1.0,1.0] {""")
    patch("RailWorks", """            let width = (terminus ? 64.0:freight ? 52:38)+Double(key%4)*3""",
          """            let plan = TrialStation.regional(self,map:map,end:end)
            let width = plan.hallWidth""")
    patch("RailWorks", """            let cover = terminus ? 12.8:8.35
            let roof = SiteModel.platformRoof(length:terminus ? 168:139,depth:cover,
                                              color:0x386c70,terminus:terminus)
            roof.emit(to:&kit,center:at(0,-13.15+cover/2),yaw:yaw,datum:level+0.98)""",
          """            TrialStation.shelter(plan,plan.roof,outer:at(0,-13.15),along:axis,inward:side,
                                 height:level+0.98,wide:true,color:0x386c70,kit:&kit)
            if ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] != nil {
                print("PLATFORM",p,"regional",name,"load",plan.demand,"hall",width,
                      "cover",plan.depth,"elevated",elevated,"end",end)
            }""")
    patch("RailWorks", """        for shop in shops {
            guard let stop = stops.min(by:{ simd_distance_squared($0.p,shop)<simd_distance_squared($1.p,shop) }) else { continue }
            let yaw = atan2(stop.axis.y,stop.axis.x)
            let key = planKey(shop,map.seed)
            let shade = [0xbfae95,0xd8c9a7,0x997569,0xb6b0a1,0xa4867a][Int(key%5)]
            let datum = map.ground(shop), count = Double(3+key%5)
            let h = 3.2*count
            let base = stop.level-map.ground(stop.p)>7 ? datum+0.25:stop.level-0.04
            kit.add("block",shop+stop.side*6,datum-2,yaw,23,max(1,base-datum+2),39,0xb2ad9f,6)
            kit.add("block",shop,base,yaw,21,4,19,0x50676c,40)
            kit.add("block",shop,base+4,yaw,21.8,h,19.8,shade,19)
            kit.add("block",shop,base+4+h,yaw,22.4,0.66,20.4,0xd1c9bb)
            kit.add("chiller",shop,base+4.66+h,yaw,6,1.6,3.9,0xa0a5a1)
            kit.add("block",shop+stop.side*10.4,base+3.4,yaw,18,0.29,3.7,0x8f5439)
            kit.add("crown",shop+stop.side*19,base,yaw,7.4,10,7.6,0x57713e,9)
        }
""",
          """        TrialStationSquare.emit(stops,shops,map:map,kit:&kit)
""")
    # Add a short electric feeder only after the heavy rail alignments
    # have been accepted, then expose it to the same street and lot vetoes.
    patch("UrbanFabric", """        let rail = MetroRail(tile,map,blocked:{ trial.blocked($0) || reserved($0) || regional.near($0) })
        var access = regional.access""",
          """        var rail = MetroRail(tile,map,blocked:{ trial.blocked($0) || reserved($0) || regional.near($0) })
        var access = regional.access
        if tile.procedural {
            rail.fitFeeder(tile,map,blocked:{ trial.blocked($0) || reserved($0) || regional.near($0) })
            if let tram = rail.feeder {
                for i in tram.line.stops { access.add(tram.line.nodes[i].p) }
            }
        }""")
    patch("MetroRail", "    private var corridor = Clearing()", """    private(set) var feeder:TrialRailLight?
    mutating func fitFeeder(_ tile:CruiseColumn,_ map:Landscape,blocked:(Point)->Bool) {
        guard let tram = TrialRailLight.choose(tile,map,metro:self,blocked:blocked) else {return}
        feeder=tram
        tram.reserve(&corridor,&platforms)
    }
    private var corridor = Clearing()""")
    patch("MetroRail", "            trains(line,bytes:&bytes,directory:&d)\n        }",
          """            trains(line,bytes:&bytes,directory:&d)
        }
        if let feeder {
            feeder.emit(roads,paving,ground,&kit)
            trains(feeder.line,light:true,bytes:&bytes,directory:&d)
        }""")
    patch("MetroRail", "    private func trains(_ line:Line, bytes:",
          "    private func trains(_ line:Line, light:Bool = false, bytes:")
    patch("MetroRail", "Self.step/16+12", "Self.step/(light ? 11:16)+12")
    patch("MetroRail", "            for car in -2...2 {",
          "            let half = light ? 1:2\n            for car in -half...half {")
    patch("MetroRail", "Double(car)*20.25/Self.step", "Double(car)*(light ? 13.1:20.25)/Self.step")
    patch("MetroRail", "w:3.08,h:3.67,d:19.6,period:", "w:light ? 2.65:3.08,h:light ? 3.24:3.67,d:light ? 12.85:19.6,period:")
    # Use the express track and dwell points already published by RailWorks.
    patch("RailWorks", "            let width = plan.hallWidth",
          """            let fast = TrialRailExpress.qualifies(self,map:map,plan:plan)
            let width = plan.hallWidth""")
    patch("RailWorks", "            hall.emit(to:&kit,center:at(0,-17.9),yaw:yaw,datum:level+0.98)",
          """            if fast { TrialRailExpress.emit(self,plan:plan,kit:&kit) }
            else { hall.emit(to:&kit,center:at(0,-17.9),yaw:yaw,datum:level+0.98) }""")
    patch("RailWorks", """            TrialStation.shelter(plan,plan.roof,outer:at(0,-13.15),along:axis,inward:side,
                                 height:level+0.98,wide:true,color:0x386c70,kit:&kit)""",
          """            if !fast {
                TrialStation.shelter(plan,plan.roof,outer:at(0,-13.15),along:axis,inward:side,
                                     height:level+0.98,wide:true,color:0x386c70,kit:&kit)
            }""")
    # Reserve the taxi court instead of painting a centre stripe up to
    # the platform. Keep the same routable connection to the public street.
    patch("RegionalRail", "                let gate = quay ? stop.at(-206,72):passenger ? stop.at(0,high ? -26:-31):stop.at(18,94)",
          "                let gate = quay ? stop.at(-206,72):passenger ? stop.at(0,high ? -33:-31):stop.at(18,94)")
    patch("RegionalRail", "                    if !high { stop.emitAccess(drive,network:&network,kit:&kit) }",
          """                    if high && passenger { TrialRailCourt.landing(drive,stop,map:map,kit:&kit) }
                    if !high { stop.emitAccess(drive,network:&network,kit:&kit) }""")
    patch("RailWorks", "                if i%2==0 {\n                    let q = at(z,-36)",
          "                if i%2==0 && i != 0 {\n                    let q = at(z,-36)")
    patch("RailWorks", """                let run = end*(half-3)
                add("block",run,-RegionalRail.gaugeOffset,0,3.2,1.1,1.6,0x4d5354)
                add("block",run,-RegionalRail.gaugeOffset,1.1,3.4,0.45,1.7,0xc54b33)""",
          """                TrialRailCourt.buffers(self,end,elevated:elevated,kit:&kit)""")
    patch("UrbanFabric", "        var buildings = 0\n        // Fit a complete",
          """        let shopSetbacks = rail.shopSetbacks()
        var stationShops = 0
        var buildings = 0
        // Fit a complete""")
    patch("UrbanFabric", "                                if min(wide,deep)>13 {\n                                    let q = foot-dz*0.68",
          """                                if tile.procedural && TrialRailCourt.kiosk(
                                    .init(center:foot,width:wide,depth:deep),axis,grant.id,
                                    pressure:walk,envelope:shopSetbacks,map:map,kit:&civic) {
                                    stationShops+=1
                                } else if min(wide,deep)>13 {
                                    let q = foot-dz*0.68""")
    patch("UrbanFabric", "        rail.emit(streets,tile:tile,paving:paving,",
          """        if ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] != nil && !rail.lines.isEmpty {
            print("RAILMARKET",stationShops)
        }
        rail.emit(streets,tile:tile,paving:paving,""")
    patch("UrbanFabric", "            let n = max(1,Int(ceil(length/24)))\n            var h = height(a)",
          """            if rail.feeder?.cutsShop(a,b,width)==true {return false}
            let n = max(1,Int(ceil(length/24)))
            var h = height(a)""")
    # The extent of a joint passenger / freight station can be much
    # greater than its platform length. Keep grants within the existing
    # apron, checking building, track, landing and road reservations.
    patch("RegionalRail", """                for k in 0..<3 {
                    let p = s.at(sign*(31+Double(k)*23),-57)""",
          """                let pressure = TrialStation.regional(s,map:map,end:0).demand
                let frontage = min(s.half-18,77+pressure*165)
                let count = map.cruise?.procedural == true ? Int((frontage-31)/23)+1:3
                for k in 0..<count {
                    let p = s.at(sign*(31+Double(k)*23),-57)""")
    patch("TrialStationSquare", "                    while end+1<side.count && simd_distance(side[end],side[end+1])<23.1 {",
          """                    while end+1<side.count && end-start<2 && simd_distance(side[end],side[end+1])<23.1 {""")
    patch("TrialStationSquare", "                    if marketSide && depth>37 && hotel>36 && heightLimit>32 {",
          """                    if marketSide && start==0 && depth>37 && hotel>36 && heightLimit>32 {""")
    # The transfer leg can now be longer than an outer leg. Measure the
    # wheel centres in metres on the fitted chords so trainsets retain
    # their coupling distance as the front car reaches the second stop.
    patch("MetroRail", """                    let x = position*Double(line.spacing)+Double(car)*(light ? 13.1:20.25)/Self.step""",
          """                    let reference = position*Double(line.spacing)
                    let x = light ? TrialRailLight.car(line,at:reference,offset:Double(car)*13.1)
                                  : reference+Double(car)*20.25/Self.step""")
