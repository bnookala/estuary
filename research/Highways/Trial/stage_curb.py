"""Match the current carriageway and reserve the drives of accepted buildings."""


def stage_curb(patch):
    patch("PublicSpace","struct CivicBatch {","""struct CivicBatch {
    var trialCurb = TrialCurb()""")
    patch("UrbanFabric", "                        strip.light(index:k,marked:marked,cuts:&cuts,in:&civic)",
          """                        if tile.procedural, width >= 11, width < 12.5,
                           !bridgeWidths.keys.contains(i), !widened.contains(edge.road),
                           !gradeChanges.contains(c), !track(c), !regional.facilities.contains(c),
                           !courtGround.contains(c), !decks.contains(c) {
                            civic.trialCurb.offer(strip,width:width,profile:profile,offset:length*(Double(k)-0.5),
                                                  tile:tile,seed:map.seed)
                        }
                        strip.light(index:k,marked:marked,cuts:&cuts,in:&civic)""")
    patch("UrbanFabric","        rail.emit(streets,tile:tile,paving:paving,ground:height,kit:&civic",
          """        let standing=civic.trialCurb
        standing.finish(origin:origin,to:&civic,views:&trial.proposals)
        rail.emit(streets,tile:tile,paving:paving,ground:height,kit:&civic""")
    patch("UrbanFabric","                                add(.surface,mid,height(curb)+0.16,angle,apron,1,gap+0.24,6,",
          """                                civic.trialCurb.drive(curb,axis,apron)
                                add(.surface,mid,height(curb)+0.16,angle,apron,1,gap+0.24,6,""")
    patch("HomeApproach","            driveway = true",
          """            driveway = true
            batch.trialCurb.drive(drive.start,axis,3.3)""")
    patch("TrialPlaces","        let model=architecture()",
          """        if drive {batch.trialCurb.drive(center-v*(d/2+gap),u,6.6)}
        let model=architecture()""")
    # Both the porch and vehicle entries have already been subtracted.
    patch("HomeGarden", """        batch.add("block",p,base+bank*x/width+rise*1.7/depth-0.06,yaw,
                  length,0.91,0.62,0x48693c,0,1,bank:bank*length/width)""",
          """        TrialCurb.garden(p,axis:axis,length:length,level:base+bank*x/width+rise*1.7/depth,
                         cross:bank/width,grade:rise/depth,key:home.seed,to:&batch)""")
