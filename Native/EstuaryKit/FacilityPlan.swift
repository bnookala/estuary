import Foundation
import simd

/// A public or commercial programme consumes a whole surveyed block.
/// Minimum dimensions are in metres. Never shrink a court or a fire bay
/// to squeeze it onto a remaining residential grant.
enum Facility: String, CaseIterable {
    case playground, pool, baseball, stadium
    case elementary, middle, high, university, library
    case fire, police, hospital, cemetery, powerPlant, garage, parking
    case busDepot, taxiDepot, dataCenter, hotel

    var minimum: Point {
        switch self {
        case .playground: return Point(31,22)
        case .pool: return Point(34,23)
        case .baseball: return Point(66,66)
        case .stadium: return Point(118,76)
        case .elementary: return Point(48,34)
        case .middle: return Point(68,46)
        case .high: return Point(91,58)
        case .university: return Point(98,65)
        case .library: return Point(32,23)
        case .fire: return Point(36,26)
        case .police: return Point(40,28)
        case .hospital: return Point(66,48)
        case .cemetery: return Point(46,35)
        case .powerPlant: return Point(74,48)
        case .garage: return Point(38,28)
        case .parking: return Point(31,22)
        case .busDepot: return Point(62,45)
        case .taxiDepot: return Point(38,28)
        case .dataCenter: return Point(68,46)
        case .hotel: return Point(44,32)
        }
    }

    private var building: BuildingUse? {
        switch self {
        case .elementary,.middle,.high: return .school
        case .university: return .university
        case .library: return .library
        case .hospital: return .hospital
        case .police: return .police
        case .fire: return .fire
        case .hotel: return .hotel
        case .busDepot,.taxiDepot,.dataCenter,.powerPlant: return .workshop
        default: return nil
        }
    }

    private func coreWidth(_ w:Double,_ d:Double) -> Double {
        switch self {
        case .baseball: return d
        case .pool,.library: return 86
        case .playground: return 49
        case .fire,.police: return 72
        case .elementary,.middle,.high: return 120
        case .garage: return 106
        case .taxiDepot: return 72
        case .busDepot: return 108
        case .hotel: return 126
        default: return w
        }
    }

    private func hasVisitorLot(_ w:Double,_ d:Double) -> Bool {
        self != .playground && w-coreWidth(w,d)>=36
    }

    func driveWidth(_ pad:PublicSpace) -> Double {
        let busLoop = (self == .elementary || self == .middle || self == .high) &&
            pad.width>=58 && pad.depth>=52
        return paved || busLoop || hasVisitorLot(pad.width,pad.depth) ? 6.1:3.1
    }

    var paved: Bool {
        switch self {
        case .fire,.police,.hospital,.powerPlant,.garage,.parking,
             .busDepot,.taxiDepot,.dataCenter,.hotel: return true
        default: return false
        }
    }

    /// A wide site can share its entrance among several uses. Reserve
    /// the strips before building the centre, so a canopy or outfield
    /// can never cover a neighbouring court or visitor parking aisle.
    func model(width w:Double,depth d:Double,seed:UInt32,streetFloors:Int = 0,
               neighborhood:Neighborhood = .residential) -> SiteModel {
        var model = compound(width:w,depth:d,seed:seed,streetFloors:streetFloors)
        finish(&model,neighborhood:neighborhood)
        return model
    }

    fileprivate func finish(_ model:inout SiteModel,neighborhood:Neighborhood) {
        guard let building else { return }
        let overrides = FacadeOverrides(material:self == .dataCenter ? .panel:nil)
        let style = FacadeStyle.make(use:building,neighborhood:neighborhood,seed:model.seed,overrides:overrides)
        model.finishWalls(style,includingGlass:self == .library)
    }

    fileprivate func compound(width w:Double,depth d:Double,seed:UInt32,streetFloors:Int) -> SiteModel {
        let span = coreWidth(w,d)
        let strip = (w-span)/2
        guard strip>=9 else { return core(width:w,depth:d,seed:seed,streetFloors:streetFloors) }
        var site = SiteModel(width:w,depth:d,seed:seed)
        let key = seed ^ 0x87135a4b
        let sports = self == .pool || self == .baseball || self == .middle || self == .high
        let front = -d/2
        let wing = strip-4
        let x = (w+span)/4
        site.append(core(width:span,depth:d,seed:seed,streetFloors:streetFloors),at:0,0)
        for sign in [-1.0,1] {
            let side = x*sign
            let road = paved || (sign>0 && hasVisitorLot(w,d))
            let path = road ? 6.0:2.5
            let reach = min(42,d-path-3)
            let start = front+path+1
            let length: Double
            if sign<0 && sports && wing>=18 && reach>=36 {
                let count = min(2,floor(wing/18))
                let court = self == .baseball
                    ? SiteModel.basketball(width:32,depth:18*count,seed:key)
                    : SiteModel.tennis(width:36,depth:18*count,seed:key)
                length = court.width
                site.append(court,at:side,start+length/2,yaw:.pi/2)
            } else if sign<0 && (self == .library || self == .elementary) && wing>=13 && reach>=16 {
                length = min(24,reach)
                site.append(.playground(width:wing,depth:length,seed:key),at:side,start+length/2)
            } else if wing>=14 && reach>=11 && road {
                length = min(reach,32)
                site.append(.parking(width:wing,depth:length,seed:key),at:side,start+length/2)
            } else { length = 0 }
            if length>0 {
                let color = road ? 0x626361:0xc6b69b
                site.plate((side+sign*path/2)/2,front+path/2,abs(side)+path/2,path,color,6,0.18)
                site.plate(side,front+path+0.5,path,1,color,6,0.17)
            }
            let remaining = d-path-1-length
            if remaining>=10 {
                let z = (d-remaining)/2
                site.plate(side,z,strip-1,remaining-1,0x739051,4)
                let n = min(8,Int(remaining/10))
                for i in 0..<n {
                    let row = start+length+(Double(i)+0.5)*remaining/Double(n)
                    let shift = (i%2==0 ? -1.0:1.0)*(strip-8)*0.24
                    site.part("crown",side+shift,row,0.05,7.4,9+Double(i%3),7.4,0x557440,9)
                }
            }
        }
        return site
    }

    private func core(width w:Double,depth d:Double,seed:UInt32,streetFloors:Int) -> SiteModel {
        switch self {
        case .playground: return .playground(width:w,depth:d,seed:seed)
        case .pool: return .pool(width:w,depth:d,seed:seed)
        case .baseball: return .baseball(width:w,depth:d,seed:seed)
        case .stadium: return .stadium(width:w,depth:d,seed:seed)
        case .elementary,.middle,.high:
            return .school(width:w,depth:d,seed:seed,stage:self == .high ? .high:self == .middle ? .middle:.elementary,
                           streetFloors:streetFloors)
        case .university: return .university(width:w,depth:d,seed:seed)
        case .library: return .library(width:w,depth:d,seed:seed)
        case .fire: return .fire(width:w,depth:d,seed:seed)
        case .police: return .police(width:w,depth:d,seed:seed)
        case .hospital: return .hospital(width:w,depth:d,seed:seed)
        case .cemetery: return .cemetery(width:w,depth:d,seed:seed)
        case .powerPlant: return .powerPlant(width:w,depth:d,seed:seed)
        case .garage: return .garage(width:w,depth:d,seed:seed)
        case .parking: return .streetParking(width:w,depth:d,seed:seed)
        case .busDepot: return .busDepot(width:w,depth:d,seed:seed)
        case .taxiDepot: return .taxiDepot(width:w,depth:d,seed:seed)
        case .dataCenter: return .dataCenter(width:w,depth:d,seed:seed)
        case .hotel: return .hotel(width:w,depth:d,seed:seed,streetFloors:streetFloors)
        }
    }

    struct Demand {
        let density, jobs, transit: Double
        let collector, industrial: Bool
    }

    /// Weights are competing uses of the same land, not probabilities of
    /// spawning overlapping buildings. Give scarce wide plots to big uses.
    static func choose(_ pad:PublicSpace,_ area:Demand,
                       preference:(Facility)->Double = { _ in 1 }) -> Facility? {
        let slope = hypot(pad.gradeX,pad.gradeZ)
        let busy = max(area.jobs,area.transit)
        let main = area.collector || area.transit>0.25
        let families = max(0.05,area.density-0.78*area.jobs)
        var choices = [(Facility,Double)](), total = 0.0
        func offer(_ use:Facility,_ weight:Double) {
            guard weight>0, pad.width>=use.minimum.x, pad.depth>=use.minimum.y else { return }
            let bid = weight*preference(use)
            guard bid>0 else { return }
            total += bid
            choices.append((use,total))
        }
        if area.industrial {
            if slope<0.022 {
                offer(.powerPlant,2.6)
                offer(.dataCenter,1.8)
                offer(.busDepot,area.collector ? 2.2:0.8)
            }
            if main { offer(.fire,0.28) }
            offer(.parking,0.6)
        } else {
            if slope<0.017 {
                offer(.baseball,2.5*families)
                offer(.pool,0.46*families)
                if main || area.density>0.5 { offer(.stadium,4+busy*4) }
            }
            if area.density<0.68 && busy<0.32 { offer(.cemetery,0.54) }
            if pad.width<78 { offer(.playground,0.74*families) }
            offer(.elementary,families)
            offer(.middle,1.35*families)
            offer(.high,2.4*families)
            if main || busy>0.24 {
                offer(.library,0.15+busy*0.48)
                offer(.police,0.09+0.39*busy)
                offer(.fire,0.22)
                offer(.hospital,0.19+busy)
                offer(.university,0.5+busy*3)
            }
            // A feeder bus yard outside the industrial district needs
            // both a wide approach and an active transit interchange.
            if area.collector && area.transit>0.25 && slope<0.022 {
                offer(.busDepot,area.transit)
            }
            if busy>0.28 {
                offer(.hotel,1.2*busy)
                offer(.taxiDepot,0.45*busy+0.45*area.transit)
            }
            if busy>0.12 {
                offer(.garage,busy*area.density)
                offer(.parking,busy*(1.2-area.density))
            }
        }
        var rng = CitySurvey.Random(state:pad.seed ^ 0x35dc7163)
        let draw = rng.draw()*total
        return choices.first { draw<$0.1 }?.0
    }
}

struct FacilitySite {
    let pad: PublicSpace
    let use: Facility
    let facing: Double
    let entrance: Point
    var collector = false
    var lowRise = false
    var avenueTrees = [Point]()
    var streetFloors = 0
    var hotelFloors: Int?
    var parkingEntrance:Point? = nil
    var parkingLayoutSeed:UInt32?
    struct SideAccess {
        let offset:Double
        let end:Point
    }
    var sideAccess:SideAccess? = nil
    struct FireApron {
        let width, sidewalk:Double

        /// Continue the hall asphalt to the road. The sidewalk turns down
        /// into a short, flush end on either side of the truck exit. All
        /// panels share the original plane, including its crossfall.
        func emit(to kit:inout CivicBatch,entrance:Point,gate:Point,yaw:Double,
                  base:Double,top:Double,bank:Double) {
            let run = simd_distance(entrance,gate), depth = run+0.2
            let inward = (gate-entrance)/run, across = Point(cos(yaw),sin(yaw))
            let slope = (top-base)/depth, cross = bank/width
            let start = min(run+0.1,sidewalk>1.8 ? sidewalk-1.8 : -0.1)
            let end = min(sidewalk,run+0.1)
            let lip = min(0.72,width*0.05)
            func panel(_ a:Double,_ b:Double,_ x:Double,_ span:Double,_ walk:Bool) {
                guard b>a else { return }
                let center = entrance+inward*((a+b)/2)+across*x
                kit.add("surface",center,base+(a+0.1)*slope+x*cross,yaw,span,1,b-a,
                        walk ? 0x9c968a:0x717477,walk ? 52:6,rise:(b-a)*slope,bank:span*cross)
            }
            panel(-0.1,run+0.1,0,width-2*lip,false)
            for x in [-(width-lip)/2,(width-lip)/2] {
                panel(-0.1,start,x,lip,false)
                panel(start,end,x,lip,true)
                panel(end,run+0.1,x,lip,false)
            }
        }
    }
    var fireApron:FireApron?
    var fireApronWidth:Double? { fireApron?.width }
    var neighborhood: Neighborhood = .residential
    var yaw: Double { pad.yaw + (facing<0 ? 0:.pi) }

    /// Continue the apparatus apron across a short straight setback. A
    /// longer run gives trucks room to converge before reaching the curb.
    /// Use the actual central apron, excluding any compound parking wings.
    private func widenedApron(on road:PublicSpace.Edge, paving:PavementSetbacks?,
                              ground:(Point)->Double,blocked:(Point)->Bool) -> FireApron? {
        let gate = pad.point(0,facing*pad.depth/2)
        let run = simd_distance(gate,entrance)
        guard use == .fire, run<=24, abs(pad.gradeX)<=0.02,
              let slab = buildingPlan().parts.first, slab.mesh=="surface",
              abs(slab.position.x)<0.01, abs(slab.position.y-slab.depth/2+pad.depth/2)<0.01
            else { return nil }
        let axis = simd_normalize(road.b-road.a)
        let width = max(10,min(slab.width,slab.width-run*0.52))
        let half = width/2, along = simd_dot(entrance-road.a,axis)
        let top = pad.height(0,facing*pad.depth/2)+0.07
        let base = ground(entrance)+0.28
        // Keep the widened mouth away from street ends. The 10 cm lap
        // into the target road can accommodate only a very small skew.
        guard abs(simd_dot(axis,pad.normal))*half<0.08,
              min(along,simd_length(road.b-road.a)-along)>=half+4,
              hypot((base-top)/run,pad.gradeX)<=0.0699 else { return nil }
        let walk = road.margin>5 ? 2.3:1.65
        let inner = run-walk-1.2
        if let paving, inner>0 {
            let center = gate+pad.normal*(facing*inner/2)
            guard let pad = paving.fit(.init(center:center,width:width,depth:inner),along:pad.axis),
                  pad.width==width, pad.depth==inner else { return nil }
        }
        let nx = Int(ceil(width/2)), nz = Int(ceil(run/2))
        for i in 0...nx {
            let x = width*Double(i)/Double(nx)-half
            for j in 0...nz {
                let t = Double(j)/Double(nz)
                let p = gate+pad.axis*x+pad.normal*(facing*t*run)
                let lift = blend(top,base,t)+pad.gradeX*x-ground(p)
                guard !blocked(p), lift>=0.13, lift<=0.55,
                      t*run>=run-walk-0.1 || paving?.paved(p) != true else { return nil }
                if j==nz && abs(lift-0.28)>0.065 { return nil }
            }
        }
        return FireApron(width:width,sidewalk:walk)
    }

    /// Intersect the front path with a *surviving* segment. Local road
    /// simplification can retire the original frontage of the cadastral block.
    static func fit(_ pad:PublicSpace, streets:[PublicSpace.Edge], perimeter:[PublicSpace.Edge] = [],
                    jobs:Double, density:Double,
                    transit:Double, industry:Bool, ground:(Point)->Double,
                    blocked:(Point)->Bool, paving:PavementSetbacks? = nil, canInset:Bool = true,
                    preference:(Facility,Facility.Demand)->Double = { _,_ in 1 }) -> FacilitySite? {
        var best: FacilitySite?, score = Double.infinity
        var crossedStreet = false
        for side in [-1.0,1] {
            let out = pad.normal*side
            let gate = pad.center+out*(pad.depth/2)
            let y = pad.height(0,side*pad.depth/2)
            for e in streets {
                let delta = e.b-e.a, len = simd_length(delta)
                if len<7 { continue }
                let axis = delta/len, normal = Point(-axis.y,axis.x)
                let cross = simd_dot(normal,out)
                guard abs(cross)>0.78 else { continue }
                let distance = simd_dot(e.a-gate,normal)/cross
                let run = distance-e.margin/abs(cross)
                guard run>0.8, run<62 else { continue }
                let end = gate+out*run
                let collector = e.margin>=5
                let cost = run-(collector ? 9:0)
                guard cost<score, abs(ground(end)+0.24-y)<0.105*run+0.24 else { continue }
                let area = Facility.Demand(density:density,jobs:jobs,transit:transit,
                                           collector:collector,industrial:industry)
                guard let use = Facility.choose(pad,area,preference:{ preference($0,area) }) else { continue }
                func approach(_ offset:Double,_ width:Double,_ elevation:Double = 0.07) -> Point? {
                    let start = gate+pad.axis*offset
                    let span = simd_dot(e.a-start,normal)/cross-e.margin/abs(cross)
                    guard span>0.8, span<62 else { return nil }
                    let finish = start+out*span
                    let along = simd_dot(finish-e.a,axis), half = width/2
                    let y0 = pad.height(offset,side*pad.depth/2)+elevation, y1 = ground(finish)+0.28
                    guard along>=half, along<=len-half, half<=2 || abs(y0-y1)<=0.0699*span else { return nil }
                    // The old boundary can sit beyond a newer street. Only
                    // the walk on the destination curb may overlap a drive.
                    if let paving {
                        let walk = e.margin>5 ? 2.3:1.65
                        let inner = span-(walk+0.1)/abs(cross)
                        if inner>0 {
                            let probes = max(1,Int(ceil(inner/2)))
                            for k in 1...probes {
                                if paving.paved(start+out*(inner*Double(k)/Double(probes))) {
                                    if offset==0 { crossedStreet = true }
                                    return nil
                                }
                            }
                        }
                    }
                    let steps = max(1,Int(ceil(span/4)))
                    for i in 1...steps {
                        let t = Double(i)/Double(steps), q = start+out*(span*t)
                        let deck = blend(y0,y1,t)
                        for dx in [-half,0,half] {
                            let p = q+pad.axis*dx
                            if blocked(p) || ground(p)>deck-0.02 || deck-ground(p)>0.85 { return nil }
                        }
                    }
                    return finish
                }
                guard let front = approach(0,use.driveWidth(pad)) else { continue }
                var parking:Point?
                if use == .university,
                   let x = SiteModel.campusDrive(width:pad.width,seed:planKey(pad.center,pad.seed ^ 0x73c94f1a)) {
                    parking = approach(-side*x,6,0.06)
                }
                // Schools have a central crossing. Move vehicles to the
                // side of that crossing if there is a second safe approach.
                // Hospitals already have a walk beside the ambulance drive.
                var extra:SideAccess?
                if [.elementary,.middle,.high].contains(use), pad.width>=58, pad.depth>=52 {
                    for x in [-7.5,7.5] {
                        let padX = -side*x
                        if let lane = approach(padX,6.1) {
                            extra = SideAccess(offset:padX,end:lane)
                            break
                        }
                    }
                } else if use == .hospital {
                    let padX = -side*4.3
                    if let walk = approach(padX,2,0.10), simd_distance(walk,front)>4.05 {
                        extra = SideAccess(offset:padX,end:walk)
                    }
                }
                score = cost
                let district = Neighborhood.district(industry:industry,jobs:jobs,density:density,
                    historic:pad.town != nil && density>0.6,coastal:pad.datum<8)
                var candidate = Self(pad:pad,use:use,facing:side,entrance:front,collector:collector,
                            parkingEntrance:parking,sideAccess:extra,neighborhood:district)
                if use == .fire {
                    candidate.fireApron = candidate.widenedApron(on:e,paving:paving,ground:ground,blocked:blocked)
                }
                best = candidate
            }
        }
        if best==nil && crossedStreet && canInset {
            // Lengthen a short, steep entrance by pulling the building
            // back inside its title. Hold the centre, plane and seed fixed,
            // then recheck programme, grade and both street frontages.
            for inset in [2.0,4.0] where pad.depth-2*inset>=20 {
                let smaller = PublicSpace(center:pad.center,axis:pad.axis,width:pad.width,
                    depth:pad.depth-2*inset,datum:pad.datum,gradeX:pad.gradeX,gradeZ:pad.gradeZ,
                    use:pad.use,seed:pad.seed,town:pad.town,snowy:pad.snowy,arid:pad.arid,exits:pad.exits)
                if let alternative = fit(smaller,streets:streets,perimeter:perimeter,jobs:jobs,
                    density:density,transit:transit,industry:industry,ground:ground,blocked:blocked,
                    paving:paving,canInset:false,preference:preference) { return alternative }
            }
        }
        best?.surveyApproach(streets:streets,perimeter:perimeter,ground:ground,blocked:blocked)
        return best
    }

    func buildingPlan() -> SiteModel {
        let w = pad.width, d = pad.depth
        // Low seed bits already selected the parcel. Re-mix before
        // choosing a roof, class layout or parking deck count.
        let seed = parkingLayoutSeed ?? planKey(pad.center,pad.seed ^ 0x73c94f1a)
        var model:SiteModel
        switch use {
        case .university:
            model = .university(width:w,depth:d,seed:seed,parkingAccess:parkingEntrance != nil,
                                streetFloors:streetFloors)
        case .hotel:
            if let floors = hotelFloors {
                model = .streetHotel(width:w,depth:d,seed:seed,floors:floors)
            } else if lowRise {
                model = .neighborhoodInn(width:w,depth:d,seed:seed)
            } else {
                model = use.compound(width:w,depth:d,seed:seed,streetFloors:streetFloors)
            }
        case .hospital:
            model = .hospital(width:w,depth:d,seed:seed,lowRise:lowRise,streetFloors:streetFloors)
        default:
            model = use.compound(width:w,depth:d,seed:seed,streetFloors:streetFloors)
        }
        use.finish(&model,neighborhood:neighborhood)
        return model
    }

    @discardableResult
    func emit(to kit:inout CivicBatch,ground:(Point)->Double) -> SiteModel {
        let w = pad.width, d = pad.depth
        let lawn = pad.snowy ? 0xe2e8e9:pad.arid ? 0xa09a64:0x779556
        let paved = use.paved && !(lowRise && use == .hotel)
        if let drop = schoolLawnDrop(ground:ground) {
            // Same pad bounds and building datum. Only the turf ahead of
            // the shade trees slopes down to the surrounding lawn.
            let inward = -facing*pad.normal
            let front = pad.height(0,facing*d/2)
            let slope = -facing*pad.gradeZ, bank = -facing*pad.gradeX*w
            kit.add("block",pad.center-inward*(d/2-1),front-drop-1.65,yaw,w,1.65,2,
                    lawn,4,rise:2*slope+drop,bank:bank)
            kit.add("block",pad.center+inward,front+2*slope-1.65,yaw,w,1.65,d-2,
                    lawn,4,rise:(d-2)*slope,bank:bank)
        } else {
            kit.add("block",pad.center,pad.datum-pad.gradeZ*d/2-1.65,pad.yaw,w,1.65,d,
                    paved ? 0xafa899:lawn,paved ? 52:4,rise:pad.gradeZ*d,bank:pad.gradeX*w)
        }
        let model = buildingPlan()
        let seed = model.seed
        model.emit(to:&kit,center:pad.center,yaw:yaw,datum:pad.datum,
                   gradeX:-facing*pad.gradeX,gradeZ:-facing*pad.gradeZ)
        if let parkingEntrance, let x = SiteModel.campusDrive(width:w,seed:seed) {
            let gate = pad.point(-facing*x,facing*d/2)
            let base = ground(parkingEntrance)+0.28
            kit.add("surface",(gate+parkingEntrance)/2,base,yaw,6,1,simd_distance(gate,parkingEntrance)+0.2,
                    0x555959,6,rise:pad.height(-facing*x,facing*d/2)+0.06-base)
        }
        let gate = pad.point(0,facing*d/2), run = simd_distance(gate,entrance)
        let y = pad.height(0,facing*d/2)+0.07
        let base = ground(entrance)+0.28
        if let fireApron {
            fireApron.emit(to:&kit,entrance:entrance,gate:gate,yaw:yaw,base:base,top:y,
                           bank:-facing*pad.gradeX*fireApron.width)
        } else {
            let width = sideAccess != nil && use != .hospital ? 2.8:use.driveWidth(pad)
            if walkUpSchool {
                kit.add("block",(gate+entrance)/2,base-0.36,yaw,width,0.36,run,
                        0xd0bfa1,52,rise:y-base,bank:-facing*pad.gradeX*width)
            } else {
                kit.add("surface",(gate+entrance)/2,base,yaw,width,1,run+0.2,
                        width>4 ? 0x777774:0xc6b69b,6,rise:y-base)
            }
        }
        if let extra = sideAccess {
            let start = pad.point(extra.offset,facing*d/2)
            let base = ground(extra.end)+0.28
            let pedestrian = use == .hospital
            kit.add("surface",(start+extra.end)/2,base,yaw,pedestrian ? 2:6.1,1,
                    simd_distance(start,extra.end)+0.2,pedestrian ? 0xe3d2ae:0x616262,6,
                    rise:pad.height(extra.offset,facing*d/2)+(pedestrian ? 0.10:0.07)-base)
        }
        landscape(to:&kit,ground:ground)
        return model
    }
}

extension FacilitySite {
    /// Choose from a separate set of blocks so adding a service never
    /// displaces a winning park. Compare by area and accessibility, with
    /// seeded tie-breaking independent of block enumeration order.
    static func metro(_ survey:CitySurvey,_ graph:CitySurvey.Graph,widths:[Double],
                      airport:AirportPlan?,regional:RegionalRail,access:(Point)->Double,
                      parks:Set<Int>,existing:[FacilitySite],paving:PavementSetbacks,edge:DistrictEdge?,
                      setback:(Int)->Double,ground:(Point)->Double,blocked:(Point)->Bool) -> CivicDistricts {
        var roads = [[PublicSpace.Edge]](repeating:[],count:survey.roads.count)
        for (i,e) in graph.segments.enumerated() where !e.footpath && widths[i]<12.5 {
            roads[e.road].append(.init(a:e.a,b:e.b,margin:widths[i]/2))
        }
        // A survey road can extend for kilometres. Require the shared
        // park frontage to lie within a short walk of this block.
        var green = [Int:[Point]]()
        for id in parks {
            let block = survey.blocks[id]
            for side in block.outline { green[side.incoming,default:[]].append(block.center) }
        }
        let district = CivicStreet(survey,graph,parks:parks)
        func perimeter(_ poly:CitySurvey.Polygon) -> [PublicSpace.Edge] {
            poly.indices.map { j in
                PublicSpace.Edge(a:poly[(j+poly.count-1)%poly.count].p,b:poly[j].p,
                                 margin:setback(poly[j].incoming)/2+4)
            }
        }
        func eligibleCenter(_ p:Point) -> Bool {
            guard max(abs(p.x),abs(p.y))<CruiseColumn.width/2-150 else { return false }
            if let airport {
                let q = simd_abs(airport.local(p))
                if q.y<1360 && q.x<7240 { return false }
            }
            return true
        }
        var bids = [CivicDistricts.Bid]()
        for id in graph.occupied {
            let b = survey.blocks[id], p = b.center, f = b.field
            guard !b.park, !parks.contains(id), b.seed%4==1 || (f.density>0.48 && b.seed%4==3),
                  f.density>=0.23 || b.industry, eligibleCenter(p) else { continue }
            let poly = b.outline
            let edges = perimeter(poly)
            guard let pad = PublicSpace.fit(edges,center:p,seed:b.seed,jobs:f.jobs,density:f.density,
                                            ground:ground,blocked:blocked) else { continue }
            guard let fit = paving.fit(.init(center:pad.center,width:pad.width,depth:pad.depth),along:pad.axis),
                  fit.width==pad.width, fit.depth==pad.depth else { continue }
            let transit = access(p)
            let streets = poly.flatMap { roads[$0.incoming] }
            let nearPark = poly.contains { side in
                green[side.incoming]?.contains { simd_distance_squared(p,$0)<260*260 } == true
            }
            guard var site = Self.fit(pad,streets:streets,perimeter:edges,jobs:f.jobs,density:f.density,transit:transit,
                industry:b.industry || regional.goods(p),ground:ground,blocked:blocked,paving:paving,preference:{ use,area in
                    CivicDistricts.weight(use,area,corridor:f.corridor,nearPark:nearPark)
                }) else { continue }
            // If a large destination does not belong here, release its
            // land to the normal grant pass instead of forcing another use.
            switch site.use {
            case .hotel,.hospital,.university,.stadium,.taxiDepot,.garage:
                let context = district.context(b,streets:roads,exposure:edge?.exposure(p) ?? 0)
                guard context.supports(site.use,collector:site.collector) else { continue }
                if site.use == .hotel { site.lowRise = !context.commercial }
                if site.use == .hospital { site.lowRise = !context.builtUp || f.density<0.57 || f.jobs<0.24 }
            default: break
            }
            let space = min(1,pad.width*pad.depth/11500)
            var rng = CitySurvey.Random(state:b.seed ^ 0xba731562)
            var score = rng.draw()*0.47+space*0.35+f.density*0.22
            switch site.use {
            case .hospital,.university,.hotel:
                score += transit*0.65+f.jobs*0.40+f.corridor*0.35
            case .middle,.high,.elementary:
                score += (nearPark ? 0.31:0) + f.density*0.4 - f.jobs*0.5
            default: score += transit*0.15
            }
            bids.append(.init(block:id,site:site,score:score))
        }
        var plan = CivicDistricts(bids,existing:existing)
        // Choose programmes first. A shorter driveway must not change
        // which block wins a school, park or neighbouring parking lot.
        for id in plan.blocks.keys.sorted() {
            guard let site = plan.blocks[id], site.use == .parking else { continue }
            let block = survey.blocks[id], poly = block.outline, f = block.field
            let demand = Facility.Demand(density:f.density,jobs:f.jobs,transit:access(block.center),
                collector:site.collector,industrial:block.industry || regional.goods(block.center))
            if let moved = ParkingFrontage.fit(site,streets:poly.flatMap { roads[$0.incoming] },
                perimeter:perimeter(poly),paving:paving,ground:ground,blocked:blocked,demand:demand,
                eligibleCenter:eligibleCenter) {
                plan.moveParking(in:id,to:moved)
            }
        }
        for (id,site) in plan.blocks {
            plan.frontage.add(site,block:survey.blocks[id],roads:roads)
        }
        return plan
    }
}
