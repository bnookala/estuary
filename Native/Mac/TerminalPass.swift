import Foundation
import simd

/// Reproducible comparison plates. Each subject owns one GPU assembly,
/// shared by its views. Match the two long piers at a common plan scale.
struct TerminalPass {
    var shots = [(String,WorldCamera,Float)]()
    var exhibits = [String:EstuaryRenderer.Exhibit]()

    init(renderer:EstuaryRenderer, seed:UInt32) throws {
        let sites: [ReferenceSite] = [
            .airportLocal, .airportArc, .airportPiers, .airportHub,
            .airportRotunda, .airportCourt, .airportWheels,
            .airportBay,.airportFan,.airportLake,.airportWest,.airportDelta,.airportOrchard,.airportStar,.airportTerrace,
            .railLocal, .railCity, .railGrand, .feeder, .intermodal, .deepwater, .cruise, .cruisePair
        ]
        for site in sites {
            let design = ReferenceDesign(seed:seed, site:site)
            let plot = try ReferencePlot(design,base:false,renderer:renderer)
            let name = String(describing:site)
            func shot(_ label:String, _ camera:WorldCamera) {
                let key = name + "-" + label
                exhibits[key] = plot.exhibit
                shots.append((key,camera,11))
            }
            func frame(_ label:String, _ center:Point, _ height:Double, _ distance:Double,
                       _ yaw:Double, _ pitch:Double, _ fov:Double = 40) {
                let eye = center - Point(sin(yaw),-cos(yaw)) * (distance*cos(pitch))
                let position = SIMD3(Float(eye.x),Float(distance*sin(pitch)+height),Float(eye.y))
                shot(label,WorldCamera(eye:position,azimuth:Float(yaw),tilt:Float(pitch),fov:Float(fov)))
            }
            switch site {
            case .airportLocal,.airportArc,.airportPiers,.airportHub:
                frame("plan",.zero,0,3880,0,.pi/2)
                let local = site == .airportLocal
                frame("gates",Point(0,local ? 306:180),10,local ? 850:1610,Double.pi+0.25,0.67)
                let station = [ReferenceSite.airportLocal:238.0,.airportArc:242,.airportPiers:312,.airportHub:402][site]!
                frame("transfer",Point(station,663),10,478,-0.56,0.56)
                frame("entrance",Point(0,715),14,local ? 905:1260,-0.22,0.67)
                let face = site == .airportArc ? Point(0,50) : site == .airportHub ? Point(443,25) :
                    local ? Point(-166,215) : Point(-181,109)
                frame("apron",face,7,local ? 252:334,Double.pi+0.84,0.48)
            case .airportRotunda,.airportCourt,.airportWheels:
                let ring = site == .airportRotunda, twin = site == .airportCourt
                // Hold the architecture and seed fixed across all headings.
                for pattern in AirportPlan.CrossingLayout.allCases where pattern != .parallel {
                    let key = name+"-"+pattern.rawValue
                    frame(pattern.rawValue,.zero,0,6040,0,.pi/2)
                    if pattern != site.airport(seed:seed)?.crossingLayout {
                        var variant = design
                        variant.crossing = pattern
                        exhibits[key] = try ReferencePlot(variant,base:false,renderer:renderer).exhibit
                    }
                }
                frame("gates",Point(0,-30),12,ring ? 1550:1700,.pi+0.22,0.89)
                frame("entrance",Point(0,1020),13,1750,-0.22,0.78)
                frame("transfer",Point(ring ? 242:twin ? 312:402,663),10,478,-0.56,0.56)
                let face = ring ? Point(-310,-373):twin ? Point(-430,-368):Point(-587,-194)
                frame("apron",face,9,418,.pi+0.74,0.49)
                frame("court",Point(ring ? 0:twin ? -430:0,ring ? -90:twin ? -120:-244),
                      12,ring ? 830:twin ? 538:396,-0.38,0.87)
                frame("crossing",Point(ring ? -1570:twin ? -1415:-1460,-1110),0,952,0.44,1.0)
            case .airportBay,.airportFan,.airportLake,.airportWest,.airportDelta,.airportOrchard,.airportStar,.airportTerrace:
                let settings: [ReferenceSite:(center:Point,pier:Point,front:Point)] = [
                    .airportStar: (Point(0,25),Point(-390,-238),Point(0,241)),
                    .airportTerrace: (Point(-300,0),Point(-486,100),Point(44,254)),
                    .airportBay: (Point(0,155),Point(-496,-196),Point(0,492)),
                    .airportFan: (Point(0,35),Point(557,43),Point(230,85)),
                    .airportLake: (Point(0,175),Point(-456,-231),Point(0,62)),
                    .airportWest: (Point(0,195),Point(495,185),Point(0,-311)),
                    .airportDelta: (Point(0,-8),Point(534,176),Point(0,392)),
                    .airportOrchard: (Point(0,-128),Point(-295,-336),Point(0,377))
                ]
                let view = settings[site]!
                let family = site.airport(seed:seed)?.family
                let shift = family?.branchExtension ?? 0
                let center = Point(0,35+shift/2)
                frame("plan",center,0,shift > 0 ? 2670:1940,0,.pi/2)
                frame("gates",center,15,shift > 0 ? 2620:site == .airportWest ? 2080:1890,0.19,0.96)
                frame("field",.zero,0,6040,0,.pi/2)
                let station = family?.hasCore == true ? Point(0,811):Point(site == .airportOrchard ? 312:242,663+shift)
                frame("transfer",station,14,646,-0.56,0.59)
                var offshore = design
                offshore.island = true
                switch site {
                case .airportBay,.airportWest: offshore.crossing = .grid
                case .airportFan,.airportDelta: offshore.crossing = .diagonal
                case .airportLake,.airportStar: offshore.crossing = .offset
                default: offshore.crossing = .parallel
                }
                frame("island",Point(0,-90),0,7300,0.05,1.22)
                exhibits[name+"-island"] = try ReferencePlot(offshore,base:false,renderer:renderer).exhibit
                frame("court",view.center,13,site == .airportOrchard ? 636:site == .airportStar ? 715:1010,-0.40,site == .airportStar ? 1.02:0.83)
                frame("apron",view.pier+Point(0,site == .airportDelta ? shift:0),9,480,.pi+0.73,0.50)
                frame("entrance",view.front+Point(0,shift),17,710,0.32,0.55)
                if shift > 0 {
                    let delta = site == .airportDelta
                    frame("spine",Point(0,380),14,1000,1.13,0.80)
                    frame("ramp",delta ? Point(-500,574):Point(555,289),3,645,-0.52,0.84)
                    frame("remote",Point(-1063,0),6,1030,1.08,0.63)
                }
            case .railLocal,.railCity,.railGrand:
                shot("overview",plot.camera(aspect:16.0/9,yaw:site == .railGrand ? -1.12:1.12,pitch:0.71,zoom:1.04))
                let z = -plot.depth/2
                let offset = site == .railGrand ? 105.0 : site == .railCity ? 82.0 : 63.0
                frame("detail",Point(0,z+offset),7,offset*1.84,.pi+0.68,0.51)
            default:
                shot("overview",plot.camera(aspect:16.0/9,yaw:0.33,pitch:0.67,zoom:1.025))
                let pair = site == .deepwater || site == .cruisePair
                let passenger = site == .cruise || site == .cruisePair
                let x = pair ? -155.0 : site == .intermodal ? -32.0:0
                if passenger {
                    frame("detail",Point(x,-10),15,255,0.64,0.76)
                } else {
                    frame("detail",Point(x,-plot.depth/2+84),15,site == .feeder ? 183:248,.pi+0.91,0.39)
                }
            }
        }
    }
}
