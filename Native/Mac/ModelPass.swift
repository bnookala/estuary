import Foundation
import simd

/// Studio views of the same assemblies used by the street and river
/// surveys. Separate plots by more than the shadow extent of a neighbour.
struct ModelPass {
    var kit = CivicBatch()
    var shots = [(String,WorldCamera,Float)]()

    init(seed:UInt32) {
        func exhibit(_ name:String,_ site:ReferenceSite,offset:UInt32 = 0,
                     angle:Double = 0.52, tilt:Double = 0.63, focus:Double = 0, range:Double = 1) {
            let model = site.model(seed:seed &+ offset), base = site.ground
            let i = shots.count
            let p = Point(Double(i%6)*1024+512,Double(i/6)*1024+512)
            let span = max(model.width,model.depth)
            let edge = 0.5*(abs(sin(angle))*model.width+abs(cos(angle))*model.depth)
            let near = edge*cos(tilt)-focus*sin(tilt)
            let distance = max(span*range*1.52,near+(edge*sin(tilt)+focus*cos(tilt))/0.321)
            let azimuth = Double.pi+angle
            let eye = p-Point(sin(azimuth),-cos(azimuth))*(distance*cos(tilt))
            let camera = WorldCamera(eye:.init(Float(eye.x),Float(distance*sin(tilt)+focus),Float(eye.y)),
                                     azimuth:Float(azimuth),tilt:Float(tilt),fov:40)
            shots.append((name,camera,11))
            let h = min(2,0.026*span)
            let floor = name=="Wind" ? 2700.0:1024
            kit.add("surface",p,-h,0,floor,1,floor,0xe2e3db)
            kit.add("block",p,-h,0,model.width,h,model.depth,base,base==0x346c79 ? 62:4)
            model.emit(to:&kit,center:p,yaw:0,datum:0)
        }

        exhibit("House",.house,angle:0.67,tilt:0.66,focus:1.5)
        exhibit("Garden",.garden,offset:8,angle:2.57,tilt:0.66,focus:1.5)
        for site in ReferenceSite.allCases {
            guard let use = site.facility else { continue }
            let tall = use == .powerPlant || use == .hospital || use == .hotel
            let sports = use == .baseball || use == .stadium
            exhibit(use.rawValue,site,angle:sports ? 0.34:0.58,
                    tilt:sports ? 0.94:0.61,focus:tall ? 12:use == .garage ? 7:3,range:sports ? 1.08:1)
        }
        exhibit("Tennis",.tennis,tilt:0.9)
        exhibit("Basketball",.basketball,tilt:0.79)
        exhibit("Station",.station,focus:5)
        exhibit("Terminus",.terminus,focus:5)
        exhibit("trainDepot",.trainDepot,angle:1.08,tilt:0.53,focus:3,range:0.87)
        exhibit("subwayDepot",.subwayDepot,angle:1.08,tilt:0.53,focus:3,range:0.87)
        exhibit("Dam",.dam,angle:2.64,tilt:0.49,focus:3)
        exhibit("Wind",.wind,angle:0.41,tilt:0.56,focus:65,range:1.52)
        exhibit("Roofs",.street,angle:0.21,tilt:1.05,focus:1.8)
    }
}
