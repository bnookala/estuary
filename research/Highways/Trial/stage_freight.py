"""Fit the work district after selecting a rail site and before letting rural lots."""
def stage_freight(patch):
    # Ribbon developments normally emit cottages immediately. Hold their lot
    # reservations for the rail survey, then release the freight frontage for
    # fitting whole sheds. Neither station choice nor the street graph changes.
    patch('Settlements','    private var pendingPavement =',
          '    private var ribbonParcels = [TrialRibbonParcel]()\n    private var pendingPavement =')
    patch('Settlements','''                    groundPlate(p,w+2.5,d+3,yaw,yard,38,0.12)
                    house(p,yaw,w,d,floors,style)''',
          '''                    ribbonParcels.append(TrialRibbonParcel(site:s,fabric:fabric,form:edge.form,
                        p:p,gate:gate,w:w,d:d,yaw:yaw,floors:floors,yard:yard,shops:shops,style:style))
                    addresses.append(Address(point:p,site:s.i,use:shops ? .mixed:.detached,
                                              floors:floors,access:edge.form.tier))''')
    patch('Settlements','''                    let door = offset(p,angle,0,-sign*d/2)
                    let kerb = offset(gate,angle,0,sign*edge.form.width/2)
                    fittedStrip(door,kerb,shops ? 4:2.6,0.14,light,6)''','')
    patch('Settlements','''        let saved = s
        if !pendingPavement.isEmpty {''','''        let saved = s
        if !ribbonParcels.isEmpty {
            let held = Set(ribbonParcels.map(\\.p))
            addresses.removeAll {held.contains($0.point)}
            for lot in ribbonParcels {
                if map.cruise?.procedural == true && railway.workingEdge(lot.p,margin:39) { continue }
                s = lot.site
                fabric = lot.fabric
                frontageRoad = lot.form
                groundPlate(lot.p,lot.w+2.5,lot.d+3,lot.yaw,lot.yard,38,0.12)
                house(lot.p,lot.yaw,lot.w,lot.d,lot.floors,lot.style)
                let u = simd_normalize(lot.gate-lot.p)
                fittedStrip(lot.p+u*(lot.d/2),lot.gate-u*(lot.form.width/2),lot.shops ? 4:2.6,0.14,light,6)
            }
            ribbonParcels.removeAll()
            s = saved
        }
        if !pendingPavement.isEmpty {''')
    patch('Settlements','            var ends = [Point:StreetEnd]()','''            for (i,_) in pendingPavement {
                let e = roads[i]
                if e.form.tier == .local && railway.workingEdge((e.a+e.b)/2,margin:30) {
                    roads[i] = RoadEdge(a:e.a,b:e.b,form:.distributor)
                }
            }
            var ends = [Point:StreetEnd]()''')
    patch('Settlements','''                    if !shore && rand()<rate''',
          '''                    if !shore && !railway.workingEdge(p,margin:39) && rand()<rate''')
    patch('Settlements','''        let w = farm ? 23.0:13, d = farm ? 15.0:11''',
          '''        if map.cruise?.procedural == true && railway.workingEdge(p,margin:39) { return }
        let w = farm ? 23.0:13, d = farm ? 15.0:11''')
    patch('Settlements','''        let country = s.geo=="plains" || s.geo=="valley" || s.geo=="basin"''',
          '''        let works = lines.contains { path in path.contains { railway.workingEdge($0) } }
        let country = !works && (s.geo=="plains" || s.geo=="valley" || s.geo=="basin")''')
    patch('Settlements','let form: RoadForm = i==1 && country ? .farm:.street',
          'let form: RoadForm = works ? .distributor:i==1 && country ? .farm:.street')
    patch('RegionalRail','for q in [end,e.a,e.b] {',
          'for q in TrialStationLanding.options(e,origin:origin,projection:end) {')
    patch('RegionalRail','                            choices.append((run,i,q))',
          '                            choices.append((TrialStationLanding.cost(e,origin:origin,endpoint:q),i,q))')
    patch('RegionalRail','emitApproach(drive,kit:&kit,regional:regional)',
          'emitApproach(drive,kit:&kit,regional:true)')
    patch('RegionalRail','                    let regional = network.edges[i].kind == .regional\n','')
    patch('Settlements','''        let samples = route.samples
        let n = samples.count-1
        for i in 1...n {''','''        let samples = route.samples
        let fromTown = !express && outward[a] != nil && TrialTownGateway.avenue(route,atStart:true,tile:map.cruise)
        let toTown = !express && outward[b] != nil && TrialTownGateway.avenue(route,atStart:false,tile:map.cruise)
        let n = samples.count-1
        for i in 1...n {''')
    patch('Settlements','''            if avenue { form = .avenue }''',
          '''            let extend = run>=104 && ((fromTown && from<350) || (toTown && to<350))
            if avenue || extend { form = .avenue }''')
    patch('Cruise','trial.freightDistrict(region,terrain,&mask,clear:&clear',
          'trial.freightDistrict(region,terrain,&mask,homes:builder.addresses,clear:&clear')
