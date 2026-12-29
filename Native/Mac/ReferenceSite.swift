import Foundation

/// The viewer and the --models studio pass share fixed plot dimensions.
/// Altering a seed changes what is built on the plot, never its boundaries.
enum ReferenceSite: String, CaseIterable {
    case house = "House and yard", garden = "Two-story house", yard = "Backyard"
    case street = "Residential street"
    case playground = "Playground", pool = "Swimming pool"
    case tennis = "Tennis courts", basketball = "Basketball court", football = "Soccer field"
    case baseball = "Baseball diamond", stadium = "Stadium"
    case elementary = "Elementary school", middle = "Middle school", high = "High school"
    case fire = "Fire station", police = "Police station", hospital = "Hospital"
    case cemetery = "Cemetery", powerPlant = "Power plant", library = "Library"
    case university = "University", garage = "Parking garage", parking = "Parking lot"
    case busDepot = "Bus depot", taxiDepot = "Taxi depot", dataCenter = "Data center"
    case hotel = "Hotel", station = "Rail station", terminus = "Rail terminus"
    case trainDepot = "Train depot", subwayDepot = "Subway depot"
    case airportLocal = "Airport · Regional", airportArc = "Airport · Crescent"
    case airportPiers = "Airport · Piers", airportHub = "Airport · Satellites"
    case airportRotunda = "Airport · Rotunda", airportCourt = "Airport · Twin courts"
    case airportWheels = "Airport · Three wheels"
    case airportBay = "Airport · Bay arc", airportFan = "Airport · Fan"
    case airportLake = "Airport · Midfield", airportWest = "Airport · Boulevard"
    case airportDelta = "Airport · Delta", airportOrchard = "Airport · Orchard"
    case airportStar = "Airport · Starfish", airportTerrace = "Airport · Terraces"
    case railLocal = "Rail terminus · Local", railCity = "Rail terminus · City", railGrand = "Rail terminus · Grand"
    case feeder = "Container · Feeder", intermodal = "Container · Rail", deepwater = "Container · Deepwater"
    case cruise = "Cruise · Single", cruisePair = "Cruise · Twin"
    case dam = "Dam", wind = "Wind turbine"

    func airport(seed:UInt32,crossing:AirportPlan.CrossingLayout? = nil,island:Bool = false,declination:Double = 0) -> AirportPlan? {
        let family:AirportPlan.Family
        switch self {
        case .airportLocal: family = .regional
        case .airportArc: family = .crescent
        case .airportPiers: family = .piers
        case .airportHub: family = .satellites
        case .airportRotunda: family = .rotunda
        case .airportCourt: family = .courtyard
        case .airportWheels: family = .necklace
        case .airportBay: family = .radialCore
        case .airportFan: family = .fanCore
        case .airportLake: family = .midfieldCore
        case .airportWest: family = .boulevard
        case .airportDelta: family = .delta
        case .airportOrchard: family = .orchard
        case .airportStar: family = .starfish
        case .airportTerrace: family = .terraces
        default: return nil
        }
        let works = island && family.largeSite ? AirportReclamation(bridgeLength:4200) : nil
        return AirportPlan(center:.zero,elevation:works == nil ? 0:AirportReclamation.level,
                           yaw:0,seed:seed,family:family,crossing:crossing,reclamation:works,magneticVariation:declination * .pi / 180)
    }

    private typealias Plot = (facility:Facility?, ground:Int, build:(UInt32) -> SiteModel)
    private var plot: Plot {
        let lawn = 0x809e5e, paving = 0xa8a59c
        func site(_ use:Facility,_ width:Double,_ depth:Double) -> Plot {
            (use,use.paved ? paving:lawn,{ use.model(width:width,depth:depth,seed:$0) })
        }
        func rail(_ family:RailTerminus) -> Plot { (nil,0x849b65,family.model) }
        func port(_ family:MarineTerminal) -> Plot { (nil,0x346c79,family.model) }
        switch self {
        case .airportLocal,.airportArc,.airportPiers,.airportHub,.airportRotunda,.airportCourt,.airportWheels,
             .airportBay,.airportFan,.airportLake,.airportWest,.airportDelta,.airportOrchard,.airportStar,.airportTerrace:
            return (nil,0x899155,{ airport(seed:$0)!.model() })
        case .railLocal: return rail(.local)
        case .railCity: return rail(.city)
        case .railGrand: return rail(.grand)
        case .feeder: return port(.feeder)
        case .intermodal: return port(.intermodal)
        case .deepwater: return port(.deepwater)
        case .cruise: return port(.cruise)
        case .cruisePair: return port(.cruisePair)
        case .house,.garden: return (nil,lawn,home)
        case .yard: return (nil,lawn,{ .yard(width:20,depth:12,seed:$0) })
        case .street: return (nil,lawn,residentialStreet)
        case .playground: return site(.playground,38,26)
        case .pool: return site(.pool,65,43)
        case .tennis: return (nil,lawn,{ .tennis(width:40,depth:40,seed:$0) })
        case .basketball: return (nil,lawn,{ .basketball(width:36,depth:23,seed:$0) })
        case .football: return (nil,lawn,{ .football(width:109,depth:71,seed:$0) })
        case .baseball: return site(.baseball,116,112)
        case .stadium: return site(.stadium,158,109)
        case .elementary: return site(.elementary,75,52)
        case .middle: return site(.middle,93,58)
        case .high: return site(.high,123,115)
        case .fire: return site(.fire,59,36)
        case .police: return site(.police,61,44)
        case .hospital: return site(.hospital,107,73)
        case .cemetery: return site(.cemetery,92,64)
        case .powerPlant: return site(.powerPlant,112,81)
        case .library: return site(.library,61,37)
        case .university: return site(.university,154,102)
        case .garage: return site(.garage,64,49)
        case .parking: return site(.parking,53,36)
        case .busDepot: return site(.busDepot,84,56)
        case .taxiDepot: return site(.taxiDepot,52,43)
        case .dataCenter: return site(.dataCenter,106,75)
        case .hotel: return site(.hotel,94,62)
        case .station,.terminus: return (nil,paving,passengerStation)
        case .trainDepot,.subwayDepot: return (nil,paving,railYard)
        case .dam: return (nil,0x346c79,{ .dam(width:126,depth:32,seed:$0) })
        case .wind: return (nil,lawn,{ .turbine(width:106,depth:106,seed:$0) })
        }
    }

    var facility: Facility? { plot.facility }
    var ground: Int { plot.ground }
    func model(seed:UInt32) -> SiteModel { plot.build(seed) }

    private func home(seed:UInt32) -> SiteModel {
        var lot = SiteModel(width:21,depth:30,seed:seed)
        let style = FacadeStyle.make(use:.house,neighborhood:.garden,seed:seed)
        let home = SiteModel.house(width:17,depth:13,seed:seed,height:self == .house ? 5.4:8.2,
                                   roof:style.roofColor,wall:style.color.rgb,style:style)
        lot.append(home,at:0,-4.5)
        lot.plate(home.entryX,-13,2,4,0xcabb9f)
        if let x = home.garageX { lot.plate(x,-13,3.4,4,0xc5beb2) }
        lot.append(.yard(width:20,depth:12,seed:seed),at:0,8.5)
        return lot
    }

    private func passengerStation(seed:UInt32) -> SiteModel {
        let end = self == .terminus
        let width = end ? 84.0:60.0
        var station = SiteModel(width:width,depth:36,seed:seed)
        station.append(.station(width:width-12,depth:10,seed:seed,terminus:end),at:0,-6)
        station.box(0,3,0,width,1,8,0xc4bfb0)
        station.append(.platformRoof(length:width-3,depth:end ? 11:8,color:0x386c70,terminus:end),
                       at:0,end ? 4.5:3,y:1)
        for z in [9.5,14.5] {
            station.plate(0,z,width,4.1,0x616361)
            for side in [-1.0,1] { station.box(0,z+side*0.75,0.07,width,0.15,0.15,0xbdbbb1) }
            if end { station.box(width/2-1.2,z,0,1,1.5,3.3,0xaf4c33) }
        }
        station.part("railcar",-6,14.5,0.22,2.8,3.9,23,0xb24731,0,0,.pi/2)
        return station
    }

    private func railYard(seed:UInt32) -> SiteModel {
        let metro = self == .subwayDepot
        let yard = SiteModel.railDepot(length:metro ? 100:112,seed:seed,subway:metro,
                                        color:metro ? 0x1a859a:0xbd492f,tracks:true)
        var plot = SiteModel(width:yard.width+2,depth:yard.depth,seed:seed)
        plot.append(yard,at:0,0,y:metro ? 0:0.13)
        return plot
    }

    /// Compare roof plans on equal frontages. Both rows face the street,
    /// so the house controls the position of each walk and driveway.
    private func residentialStreet(seed:UInt32) -> SiteModel {
        var street = SiteModel(width:88,depth:71,seed:seed)
        street.plate(0,0,88,7,0x606362)
        for side in [-1.0,1] { street.plate(0,side*4.5,88,2,0xc9beaa,52) }
        // The reference seed includes narrow and wide garages, sheltered
        // porches and cross wings. A new seed regenerates all eight lots.
        let offsets: [UInt32] = [7,0,14,16,18,2,9,12]
        let finishes = [0x476e68,0xa9523d,0x475d71,0x8c6549]
        for (i,offset) in offsets.enumerated() {
            let key = seed &+ offset
            let side = i<4 ? 1.0:-1.0
            let x = Double(i%4)*22-33
            var lot = SiteModel(width:22,depth:30,seed:key)
            let style = FacadeStyle.make(use:.house,neighborhood:.residential,seed:key,streetSeed:seed)
            let home = SiteModel.house(width:16,depth:13,seed:key,height:i%3==1 ? 8.2:5.7,
                                       roof:finishes[(i+i/4)%4],wall:style.color.rgb,style:style)
            lot.append(home,at:0,-2.5)
            lot.plate(home.entryX,-12,1.7,6,0xd7c7aa)
            if let drive = home.garageX {
                lot.plate(drive,-12,3.4,6,0xbeb9ac)
                lot.part("saloon",drive,-12,0.08,1.9,1.51,4.7,0x395367,0,1)
            }
            let tree = (home.garageX ?? home.entryX)>0 ? -7.6:7.6
            lot.part("crown",tree,-12,0,4,5.4,4,0x61813e,9)
            lot.append(.yard(width:21,depth:10.5,seed:key),at:0,9.5)
            street.append(lot,at:x,side*20.5,yaw:side>0 ? 0:.pi)
        }
        return street
    }
}
