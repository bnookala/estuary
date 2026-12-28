import Foundation
import simd

/// Studio views of the same assemblies used by the street and river
/// surveys. Separate plots by more than the shadow extent of a neighbour.
struct ModelPass {
    var kit = CivicBatch()
    var shots = [(String,WorldCamera,Float)]()

    init(seed:UInt32) {
        func exhibit(_ name:String,_ model:SiteModel,_ base:Int = 0x809e5e,
                     angle:Double = 0.52, tilt:Double = 0.63, focus:Double = 0, range:Double = 1) {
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

        // Two homes on an identical frontage highlight the independent
        // decisions about the plan, finish and use of the rear strip.
        for i in 0..<2 {
            let key = seed &+ UInt32(i*8)
            var lot = SiteModel(width:21,depth:30,seed:key)
            let home = SiteModel.house(width:17,depth:13,seed:key,height:i==0 ? 5.4:8.2,
                                       roof:i==0 ? 0x985548:0x4a5862,wall:0xe3cda9)
            lot.append(home,at:0,-4.5)
            lot.plate(home.entryX,-13,2,4,0xcabb9f)
            if let x = home.garageX { lot.plate(x,-13,3.4,4,0xc5beb2) }
            lot.append(.yard(width:20,depth:12,seed:key),at:0,8.5)
            exhibit(i==0 ? "House":"Garden",lot,angle:i==0 ? 0.67:2.57,tilt:0.66,focus:1.5)
        }
        let plots: [(Facility,Double,Double)] = [
            (.playground,38,26),(.pool,65,43),(.baseball,116,112),(.stadium,158,109),
            (.elementary,75,52),(.middle,93,58),(.high,123,115),(.fire,59,36),(.police,61,44),
            (.hospital,107,73),(.cemetery,92,64),(.powerPlant,112,81),(.library,61,37),
            (.university,154,102),(.garage,64,49),(.parking,53,36),
            (.busDepot,84,56),(.taxiDepot,52,43),(.dataCenter,106,75),(.hotel,94,62)
        ]
        let paving = 0xa8a59c
        for (use,w,d) in plots {
            let model = use.model(width:w,depth:d,seed:seed)
            let tall = use == .powerPlant || use == .hospital || use == .hotel
            let sports = use == .baseball || use == .stadium
            exhibit(use.rawValue,model,use.paved ? paving:0x809e5e,angle:sports ? 0.34:0.58,
                    tilt:sports ? 0.94:0.61,focus:tall ? 12:use == .garage ? 7:3,range:sports ? 1.08:1)
        }
        exhibit("Tennis",.tennis(width:40,depth:40,seed:seed),tilt:0.9)
        exhibit("Basketball",.basketball(width:36,depth:23,seed:seed),tilt:0.79)
        for end in [false,true] {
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
            exhibit(end ? "Terminus":"Station",station,paving,focus:5)
        }
        for metro in [false,true] {
            let yard = SiteModel.railDepot(length:metro ? 100:112,seed:seed,subway:metro,
                                            color:metro ? 0x1a859a:0xbd492f,tracks:true)
            var plot = SiteModel(width:yard.width+2,depth:yard.depth,seed:seed)
            plot.append(yard,at:0,0,y:metro ? 0:0.13)
            exhibit(metro ? "subwayDepot":"trainDepot",plot,paving,angle:1.08,tilt:0.53,focus:3,range:0.87)
        }
        exhibit("Dam",.dam(width:126,depth:32,seed:seed),0x346c79,angle:2.64,tilt:0.49,focus:3)
        exhibit("Wind",.turbine(width:106,depth:106,seed:seed),angle:0.41,tilt:0.56,focus:65,range:1.52)
    }
}
