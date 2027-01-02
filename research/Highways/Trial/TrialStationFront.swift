import Foundation
import simd

/// Split a street-facing grant between an office, its shaded entrance
/// court and an upper volume. Keep all three inside the approved footprint
/// and the surveyed airport height. Entrance demand falls with walk distance.
struct TrialStationFront {
    let court, shoulder, setback:Double
    let side:Double
    init?(width:Double,depth:Double,height:Double,walk:Double,jobs:Double,seed:UInt32) {
        // Keep a continuous shopfront on the busiest walks to the station.
        // Only a deep site farther out can yield an entrance court without
        // losing most of its street-facing floor area.
        guard walk>0.27, walk<0.64, jobs>0.38, height>16, width>21, depth>28 else {return nil}
        var random=CitySurvey.Random(state:seed ^ 0x2ad491ab)
        let demand=min(1,walk*0.62+jobs*0.54)
        guard random.draw()<demand else {return nil}
        court=min(depth-15,5.5+4*walk+2.7*random.draw())
        shoulder=min(height-6.7,3.35*Double(2+Int(3*random.draw())))
        setback=min(width-13,2.4+min(8,width*0.22)*random.draw())
        side=random.draw()<0.5 ? 1:-1
    }

    func emit(center p:Point,axis u:Point,width w:Double,depth d:Double,height h:Double,
              datum:Double,gx:Double,gz:Double,finish:FacadeStyle,seed:UInt32,kit:inout CivicBatch) {
        let v=Point(-u.y,u.x), yaw=atan2(u.y,u.x)
        let floor=datum+abs(gx*w*0.5)+abs(gz*d*0.5)
        let wall=p+v*(court*0.5-0.3), depth=d-court-1.0
        let wide=w-1.1, upper=wide-setback, back=min(3.6,depth*0.18)
        let q=wall+u*(side*setback*0.5)+v*(back*0.5)
        kit.add("surface",p,datum-gz*d/2,yaw,w,1,d,0xbfbbae,52,rise:gz*d,bank:gx*w)
        kit.add("block",wall,datum-1.6,yaw,wide,1.62+floor-datum,depth,0x635f56,6)
        kit.add("block",wall,floor,yaw,wide,shoulder,depth,finish.color.rgb,19,trim:finish.encoded())
        kit.add("block",wall,floor+shoulder-0.15,yaw,wide+0.34,0.35,depth+0.34,0xb7b4aa)
        kit.add("block",q,floor+shoulder+0.18,yaw,upper,h-shoulder-0.18,depth-back,
                finish.color.rgb,19,trim:finish.encoded(upper:true))
        kit.add("block",q,floor+h-0.06,yaw,upper+0.25,0.39,depth-back+0.23,0x898784)
        kit.add("block",q+v*(depth*0.17),floor+h+0.31,yaw,upper*0.44,1.56,depth*0.25,0xadaea7)
        // Vary the number of bays with usable frontage. A direct paved
        // path down the middle remains open to the station-facing street.
        let origin=p-v*(d*0.5)
        let canopy=min(13,wide*0.50)
        kit.add("block",origin+v*(court-1.51),floor+3.5,yaw,canopy,0.38,3.03,0x487277)
        let grade=datum-gz*d*0.5
        kit.add("surface",origin+v*(court/2),grade+0.05,yaw,4.4,1,court+0.3,0xddd6c5,6,
                rise:floor-grade+0.05,bank:gx*4.4)
        let bays=max(1,Int((w-9)/13))
        for sign in [-1.0,1] {
            let post=origin+v*(court-2.65)+u*(sign*canopy*0.42)
            kit.add("block",post,datum-0.9,yaw,0.35,floor-datum+4.5,0.35,0x575751,6)
            for i in 0..<bays {
                let x=sign*(4.5+(Double(i)+0.5)*(w*0.5-4.5)/Double(bays))
                let z=min(3,court*0.42), root=origin+u*x+v*z
                let ground=grade+gx*x+gz*z
                let size=min(5.3,court*0.65)
                kit.add("block",root,ground-0.3,yaw,3.8,0.75,2.8,0x989384,6)
                kit.add("crown",root,ground+0.3,yaw,size,6.1,size,seed & 4 == 0 ? 0x698745:0x516f3a,9)
            }
        }
    }
}
