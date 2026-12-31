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
