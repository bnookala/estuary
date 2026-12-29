import Foundation

/// Floor plates above the street wall, in metres relative to the centre
/// of its first setback. The front of the building is at negative Z.
/// The full-height centre carries the roof. Side wings give up individual
/// corners for light before their last floors stop below the roofline.
struct ApartmentStack {
    struct Volume {
        let x, z, width, depth, bottom, top:Double
    }

    struct Terrace {
        let x, z, width, depth, level:Double
        let facesRear:Bool
    }

    let crown:Volume
    let wings:[Volume]
    let terrace:Terrace?

    static func fit(_ step:StreetWallSetback,height:Double,seed:UInt32) -> Self? {
        let w = step.width, d = step.depth
        let count = Int(floor((height-step.wall+0.001)/3.25))
        guard count>=4, w>=18, d>=14 else { return nil }
        // Narrow, short buildings usually keep their single setback.
        // A taller facade beside a low neighbour can take a second step.
        var rng = CitySurvey.Random(state:seed ^ 0x63ac4825)
        let tall = count>=7
        guard (tall && w>=24 && step.side != 0) || rng.draw() < (tall ? 0.74:0.42) else { return nil }
        let nearLeft = step.side == 0 ? rng.draw()<0.5 : step.side>0
        let paired = w>=24 && count>=6 && (tall || rng.draw()<0.58)
        // Preserve space for a circulation core, rooms and the original
        // rooftop service bays. Divide wings on whole facade bays.
        let budget = min(w-12,w*0.47)
        func span(_ share:Double) -> Double {
            let bays = max(2,round(share/(2.7+0.6*rng.draw())))
            return min(share,bays*3.1,12)
        }
        let first = span(paired ? budget*(0.49+0.06*rng.draw()):min(budget,w*0.32))
        let second = paired ? span(budget-first):0
        let sign = nearLeft ? -1.0:1.0
        let core = Volume(x:sign*(second-first)/2,z:0,width:w-first-second,depth:d,
                          bottom:step.wall,top:height)
        var wings = [Volume]()
        var garden:Terrace?
        // The first recess faces the street on the low neighbour's side.
        // A second may look into the courtyard or stagger the street edge.
        let firstFloor = max(1,Int(Double(count)*(0.20+0.21*rng.draw())))
        func wing(_ x:Double,_ width:Double,primary:Bool) {
            let rear = !primary && rng.draw()<0.52
            let end = count-(primary && tall ? 2+Int(rng.draw()*2):1)
            let cut = primary ? firstFloor:min(end-1,firstFloor+1+Int(rng.draw()*2))
            let run = min(d-8,11.5,max(4.6,d*(0.25+0.22*rng.draw())))
            let edge = step.wall+Double(cut)*3.25
            let top = step.wall+Double(end)*3.25
            wings.append(Volume(x:x,z:0,width:width,depth:d,bottom:step.wall,top:edge))
            wings.append(Volume(x:x,z:(rear ? -1:1)*run/2,width:width,depth:d-run,bottom:edge,top:top))
            if width>=5.2 && (garden==nil || (seed & 0x100) != 0) {
                garden = Terrace(x:x,z:(rear ? 1:-1)*(d-run)/2,width:width,
                                 depth:run,level:edge,facesRear:rear)
            }
        }
        wing(sign*(w-first)/2,first,primary:true)
        if paired { wing(-sign*(w-second)/2,second,primary:false) }
        return Self(crown:core,wings:wings,terrace:garden)
    }
}
