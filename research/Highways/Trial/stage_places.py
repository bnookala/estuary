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
                place.emit(&civic,origin:origin,views:&trial.proposals)
                buildings += 1
                continue
            }''')
    patch('UrbanFabric','            if let park = BlockGreen.fit(block,paving:paving,setback:setbackWidth,',
          '''            if let plot = TrialPlaces.corner(block, tile, map, frontage:frontage,
                setback:setbackWidth, demand:access.strength(block.center),
                blocked:{ reservedGround($0) || paving.contains($0) }) {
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
