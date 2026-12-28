import Foundation
import simd

/// Reproducible comparison plates. Each subject owns one GPU assembly,
/// shared by all its views. All four airport plans use the same scale.
struct TerminalPass {
    var shots = [(String,WorldCamera,Float)]()
    var exhibits = [String:EstuaryRenderer.Exhibit]()

    init(renderer:EstuaryRenderer, seed:UInt32) throws {
        let sites: [ReferenceSite] = [
            .airportLocal, .airportArc, .airportPiers, .airportHub,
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
