"""Give the trial access to the final street widths and the live block grants."""

def stage_places(patch):
    # Mesh vertices come from the shared scene buffer. Only instances are
    # tile-local. Install alongside the standard residence mesh in both modes.
    patch('UrbanFabric', '        d.meshes["residence"] =',
          '        TrialPlaces.install(&bytes,&d)\n        d.meshes["bedPlant"] = d.meshes["crown"]\n        d.meshes["residence"] =')
    patch('UrbanFabric', '        for blockIndex in graph.occupied + outskirts {', '''
        let places = TrialPlaces.plan(tile, map, survey, graph, frontage:frontage,
            protected:selected.union(civicPlan.blocks.keys), setback:setbackWidth,
            demand:access.strength, goods:regional.goods,
            blocked:{ reservedGround($0) || paving.contains($0) })
        for blockIndex in graph.occupied + outskirts {
            if let place = places[blockIndex] {
                place.finish(survey.blocks[blockIndex],frontage,height,lawnBlocked,occupied:&trial.pavedPlots,to:&civic)
                place.emit(&civic,origin:origin,views:&trial.proposals)
                buildings += 1
                continue
            }''')
    patch('UrbanFabric','            if let park = BlockGreen.fit(block,paving:paving,setback:setbackWidth,',
          '''            if let plot = TrialPlaces.corner(block, tile, map, frontage:frontage,
                setback:setbackWidth, demand:access.strength(block.center),
                blocked:{ reservedGround($0) || paving.contains($0) }) {
                plot.finish(block,frontage,height,lawnBlocked,occupied:&trial.pavedPlots,to:&civic)
                plot.emit(&civic,origin:origin,views:&trial.proposals)
                buildings += 1
                continue
            }
            if let park = BlockGreen.fit(block,paving:paving,setback:setbackWidth,''')
    patch("Scene", "    var traffic: RoadTraffic? = nil",
          "    var paths: TrialPaths? = nil\n    var traffic: RoadTraffic? = nil")
    patch("UrbanFabric", "        var traffic = RoadTraffic(graph:graph,widths:widths,",
          """        var motor=widths
        if tile.procedural, let network=d.streetNetwork {
            d.paths=TrialPaths(tile,map,graph,widths,streets:network,mouths:mouths,
                skip:widened.union(boulevardWidths.keys),access:access.strength,
                motor:&motor,views:&trial.proposals)
        }
        var traffic = RoadTraffic(graph:graph,widths:motor,""")
    patch("UrbanFabric","trim:SIMD2<Float> = .zero) {","trim:SIMD2<Float> = .zero,cycle:Bool = false) {")
    patch("UrbanFabric","Float(color & 255),0)/255","Float(color & 255),cycle ? 255:0)/255")
    patch("UrbanFabric","rise,bank,trim:cuts)","rise,bank,trim:cuts,cycle:motor[i]<width)")
    # The distant atlas reserves tint.w=8. Carry the cycle-lane flag
    # across its bake instead of silently restoring a second vehicle lane.
    patch("FarCity","part[11] = 8","part[11] = part[7]==43 && part[11]==1 ? 9:8")
    patch("UrbanFabric","                        add(.surface,c,h+lift,angle,width,1,length+overlap,6,0xab997c,rise,bank)",
          """                        add(.surface,c,h+lift,angle,width,1,length+overlap,52,0xcbbaa0,rise,bank)
                        for sign in [-1.0,1] {
                            let x=sign*(width/2-0.12)
                            let edge=c+lateral*(2*x/width)
                            civic.add("surface",edge,h+lift+bank*x/width+0.038,angle,0.22,1,
                                      length+overlap,0x876b54,6,1,rise:rise,bank:bank*0.22/width)
                        }""")
    patch("Scene","    var paths: TrialPaths? = nil",
          "    var trialLandings=Set<Point>()\n    var paths: TrialPaths? = nil")
    # Scan inland banks too. Require development before allocating river
    # walks. Keep the marine boulders and beach furniture on tidal shores.
    patch("Waterfront","ocean:map.oceanShore,stage:map.waterPlane)",
          "ocean:map.isWet,stage:map.waterPlane)")
    patch("Waterfront","            if !city.developed(p) {","""            let landing=d.trialLandings.contains(p)
            let tidal=map.oceanShore(p-n*11)
            if !landing && !city.developed(p) {
                if !tidal {continue}""")
    patch("Waterfront","            if abs(grade)>0.05 || blocked(p)", """            if landing {
                // The berth survey reserved this whole panel before
                // erecting the access structures. Carry the timber walk
                // behind the jetty, with no bench or coping across its head.
                kit.add("block",p,sea-1.8,angle,e.length+0.3,3.35,10.6,0xb99f78,4,
                        bank:grade*(e.length+0.3),phase:-7)
                kit.add("block",p+n*2.5,deck,angle,e.length,0.058,2.55,0xb3624c,4,bank:bank,phase:-8)
                kit.add("drum",e.a,a-1.8,angle,10.65,3.32,10.65,0xb49774,4,1)
                report.urbanMetres+=e.length
                reservations.append((p,12))
                continue
            }
            if abs(grade)>0.05 || blocked(p)""")
    patch("Waterfront","if beach>0.42 && climate.snow","if tidal && beach>0.42 && climate.snow")
    # A shorter access path can support shaded seating even where a
    # formal garden or basketball court would not fit.
    patch("Waterfront","        for (p,r) in reservations { clear.reserve(p,r) }", """
        for path in avenues where path.levels.count>5 {
            let run=simd_length(path.step),axis=path.step/run
            let n=Point(axis.y,-axis.x)
            for i in stride(from:2,to:path.levels.count-3,by:3) {
                let base=path.start+path.step*Double(i)
                for side in [-1.0,1] {
                    let center=base+n*(side*8.25)
                    if sites.contains(center) {continue}
                    let a=path.levels[i], b=map.ground(base+n*(side*14.25))+0.27
                    if abs(a-b)>0.62 {continue}
                    var clearSite=true
                    for x in [-5.0,0,5] {for z in [0.0,0.5,1] {
                        let q=base+axis*x+n*(side*(2.25+12*z))
                        if blocked(q) || map.isWet(q) || map.ground(q)>blend(a,b,z)-0.06 {clearSite=false}
                    }}
                    if !clearSite {continue}
                    let yaw=atan2(n.y*side,n.x*side)
                    kit.add("block",center,a-1.3,-atan2(n.x*side,n.y*side),10,1.3,12.2,0xc0b197,4,rise:b-a)
                    for direction in [-1.0,1] {
                        let q=center+axis*(direction*3)
                        kit.add("planter",q,(a+b)/2,yaw,2.5,0.74,2.5,0xbcac99)
                        kit.add("crown",q,(a+b)/2+0.63,yaw,5.7,7,5.7,0x46753f,9)
                        kit.add("bench",q-axis*(direction*1.94),(a+b)/2,yaw,2.6,1.1,1,0x965637)
                    }
                    sites.reserve(center,8)
                    reservations.append((center,9))
                }
            }
        }
        for (p,r) in reservations { clear.reserve(p,r) }""")
    # Apply the tree veto after every random draw for the candidate.
    # Rejected crowns must not reshuffle other woodland cells.
    patch("Cruise","Woodlands.plant(map:terrain,clear:clear,to:",
          "Woodlands.plant(map:terrain,clear:clear,pavedPlots:trial.pavedPlots,to:")
    patch("Woodlands","static func plant(map: Landscape, clear: Clearing, to bytes:",
          "static func plant(map: Landscape, clear: Clearing, pavedPlots: Clearing? = nil, to bytes:")
    patch("Woodlands","if rotation<feather { instances.append(contentsOf:data) }",
          "if rotation<feather && pavedPlots?.contains(p) != true { instances.append(contentsOf:data) }")
