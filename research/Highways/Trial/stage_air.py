"""Expose the selected trial survey to grade, clearance and access consumers."""


def stage_air(patch):
    patch("Cruise", "    let airport: AirportPlan?", "    var airport: AirportPlan?")
    patch("Airports", "    let halfSize: Point",
          "    var halfSize: Point\n    let trialSurvey: TrialAir.Survey?")
    patch("Airports", "magneticVariation: Double = 0) {",
          "magneticVariation: Double = 0, trialSurvey: TrialAir.Survey? = nil) {")
    patch("Airports", "        halfSize = self.family.largeSite ? Point(2700,2100) : Point(2350,self.family == .satellites ? 1276:1190)",
          """        self.trialSurvey = trialSurvey
        halfSize = trialSurvey?.half ?? (self.family.largeSite ? Point(2700,2100) : Point(2350,self.family == .satellites ? 1276:1190))""")
    patch("AirportLayout", "    var runways: [Runway] {",
          """    var runways: [Runway] {
        if let trialSurvey { return trialSurvey.strips }""")
    patch("UrbanFabric", "        if airport.family.largeSite {",
          "        if airport.trialSurvey != nil || airport.family.largeSite {")
    patch("Cruise", "        var terrain = Landscape(directory:d,cruise:region)",
          """        func forecast(_ tile: inout CruiseColumn) {
            guard procedural && !hostAirportTraffic, var field = tile.airport, field.reclamation == nil else {return}
            field.halfSize = TrialAir.searchBounds(field,tile)
            tile.airport = field
        }
        forecast(&region)
        var terrain = Landscape(directory:d,cruise:region)""")
    patch("Cruise", "                terrain = Landscape(directory:d,cruise:region)",
          "                forecast(&region)\n                terrain = Landscape(directory:d,cruise:region)")
    patch("Cruise", "        let profiles = Dictionary(uniqueKeysWithValues:terrain.activeSites.map { site in",
          """        if procedural && !hostAirportTraffic, let field = region.airport, field.reclamation == nil {
            let initial = TrialAir.initial(field,terrain)
            let survey = TrialAir.fit(field,terrain,initial)
            region.airport = AirportPlan(center:survey.center,elevation:field.elevation,yaw:survey.yaw,
                                         seed:field.seed,family:field.family,
                                         magneticVariation:field.magneticVariation,trialSurvey:survey)
            // Recompute the drainage, terrain and public fork before roads or
            // lots consume the new reservation.
            terrain = Landscape(directory:d,cruise:region)
            print("AIRFIELD",key,row,"bearing",survey.yaw*180/Double.pi,
                  "forecast hectares",field.halfSize.x*field.halfSize.y/2500,"fitted",survey.half.x*survey.half.y/2500)
        }
        let profiles = Dictionary(uniqueKeysWithValues:terrain.activeSites.map { site in""")
    patch("Cruise", "TrialAir.emit(field,terrain:terrain,to:&bytes,directory:&d)",
          "TrialAir.emit(field,terrain:terrain,to:&bytes,directory:&d,survey:field.trialSurvey)")
    # The regional distributor and the terminal approach meet at the same
    # node as the highway. The island replaces the former four-sided fork.
    patch("Settlements", "        for x in [-42.0,42.0] {", """        if let layout=field.trialSurvey {
            let p=field.mainland
            let h=field.elevation
            let width=14.0+min(6,5*layout.demand)
            roads.append(.init(a:entry,b:p,form:.distributor))
            let touch=field.world(Point(0,shore+23))
            line(entry,touch,width+3,h+0.18,h+0.18,light,6)
            line(entry,touch,width,h+0.27,h+0.27,asphalt,30)
            part("drum",p,h+0.16,69,0.13,69,light)
            part("drum",p,h+0.29,67.5,0.15,67.5,asphalt)
            part("drum",p,h+0.44,31,0.24,31,light)
            part("drum",p,h+0.68,28,0.19,28,0x627e41)
            for i in 0..<32 {
                let theta=Double(i)*Double.pi/16
                let a=Point(cos(theta),sin(theta))
                let v=Point(-a.y,a.x)
                let q=p+a*24.5
                line(q-v*1.32,q+v*1.32,0.35,h+0.47,h+0.47,linen,6)
                if i%4==0 {
                    part("crown",p+a*9,h+0.8,5,6,5,0x467441,9)
                }
            }
            part("spire",p,h+0.84,4.3,17.0,4.3,linen)
            return
        }
        for x in [-42.0,42.0] {""")
