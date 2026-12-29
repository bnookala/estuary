import Foundation
import simd

extension SiteModel {
    /// Street to the front, tracks behind. Keep the waiting rooms low and
    /// bring daylight into the ticket hall over their roofs. A terminus
    /// gets a taller concourse and a pair of end pavilions.
    static func station(width:Double, depth:Double, seed:UInt32, terminus:Bool, clock:Bool = true) -> SiteModel {
        var hall = SiteModel(width:width,depth:depth,seed:seed)
        let masonry = [0xb27b61,0xc6b294,0x998376,0xa66b50][Int(seed%4)]
        let roof = [0x537574,0x505b67,0x566a63][Int((seed>>4)%3)]
        let stone = 0xe1d8bc, glass = 0x51818b
        let entry = width*(terminus ? 0.39:0.31)
        let wing = (width-entry)/2
        let upper = terminus ? 12.8:8.9
        let canopy = min(2.2,depth*0.22)
        let front = -depth/2+canopy
        hall.box(0,canopy/2,0,entry,upper,depth-canopy,glass,2)
        hall.box(0,canopy/2-0.25,upper,entry+0.55,0.44,depth-canopy+0.5,stone)
        hall.part("gable",0,canopy/2-0.25,upper+0.44,entry+0.55,terminus ? 3.1:1.7,depth-canopy+0.5,roof,3)
        hall.box(0,front-canopy/2,3.65,entry+1.4,0.37,canopy,roof)
        hall.box(0,front-0.09,0,entry*0.56,3.28,0.25,0x34454b,0,1)
        let bays = max(3,Int(entry/3.7))
        for i in 0...bays {
            let x = entry*(Double(i)/Double(bays)-0.5)
            hall.box(x,front-0.18,0,0.39,upper,0.42,stone,0,1)
        }
        if terminus {
            hall.box(0,front-0.47,4.12,entry+0.3,0.47,0.23,roof)
            if clock { hall.stationClock(z:front-0.44,y:8.3,size:3.75) }
        }
        for sign in [-1.0,1.0] {
            let w = terminus ? min(7.4,wing*0.64):0
            let span = wing-w
            let x = sign*(entry+span)*0.5
            hall.box(x,0.25,0,span,6.7,depth-1.3,masonry,19)
            hall.box(x,0.25,6.7,span,0.48,depth-0.86,stone)
            hall.part("hip",x,0.25,7.18,span,1.85,depth-0.86,roof,3)
            if terminus {
                let end = sign*(width-w)/2
                hall.box(end,0,0,w,11.7,depth-0.48,masonry,1)
                hall.box(end,0,11.7,w,0.62,depth,stone)
                hall.box(end,0,12.32,w-1.3,2.2,depth-1.4,glass,40)
                hall.part("hip",end,0,14.52,w-0.4,3.1,depth-0.5,roof,3)
            }
        }
        // Preserve the tall glazed ticket hall and give each masonry
        // waiting room the same rhythm of openings along the platform.
        let finish = FacadeStyle.make(use:.civic,neighborhood:terminus ? .oldTown:.residential,
            seed:seed,overrides:.init(material:terminus ? .stone:.brick,windows:terminus ? .tall:.paired))
        hall.finishWalls(finish,paint:masonry,includingGlass:false)
        return hall
    }

    /// Recessed square dial, kept on the street side of the mullions.
    mutating func stationClock(z:Double,y:Double,size:Double) {
        let edge = 0x284347
        box(0,z,y-size/2,size,size,0.24,edge)
        box(0,z-0.13,y-size*0.44,size*0.88,size*0.88,0.12,0xf7e8bd)
        for i in 0..<12 {
            let angle = Double(i)*Double.pi/6
            let d = size*(i%3==0 ? 0.073:0.042)
            box(cos(angle)*size*0.36,z-0.21,y+sin(angle)*size*0.36-d/2,d,d,0.07,edge,0,1)
        }
        box(0,z-0.26,y-0.02*size,0.05*size,0.32*size,0.08,edge)
        box(-0.1*size,z-0.26,y-0.03*size,0.24*size,0.06*size,0.08,edge)
    }

    /// The station-side row of columns stays on the platform even when
    /// the cantilever reaches over the train at the end of the line.
    static func platformRoof(length:Double, depth:Double, color:Int, terminus:Bool) -> SiteModel {
        var roof = SiteModel(width:length,depth:depth,seed:0)
        let post = 2.75-depth/2
        let eave = terminus ? 5.2:4.2
        let pitch = terminus ? 1.5:0.64
        let bays = max(2,Int(length/12))
        let span = (length-3)/Double(bays)
        for i in 0...bays {
            let x = (Double(i)-Double(bays)/2)*span
            roof.box(x,post,0,0.41,eave,0.46,0x405358)
            roof.box(x,0,eave-0.34,0.33,0.36,depth-0.24,0x59696b,0,1)
        }
        roof.box(0,0.16-depth/2,eave-0.56,length,0.77,0.32,color)
        // Two sloped leaves with a continuous strip of roof glazing.
        for side in [-1.0,1.0] {
            roof.box(0,side*depth*0.25,eave+pitch/2,length,0.25,depth/2,0xc6d3cb,
                     rise:-side*pitch)
            roof.box(0,side*depth*0.1,eave+pitch*0.8+0.26,length-1,0.08,depth*0.2,0x62888e,
                     rise:-side*pitch*0.4)
        }
        return roof
    }
}
