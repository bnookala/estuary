import Foundation
import simd

extension SiteModel {
    /// Two wings on the station's retained apron. Local +X follows the
    /// tracks. The platform edge is at -4.6 and the vehicle lane at +4.6.
    /// Only the landing beside the hall is flush with the high platform.
    static func stationForecourt(hallWidth:Double,seed:UInt32) -> SiteModel {
        let end = hallWidth/2
        let span = hallWidth>=50 ? 46.0:37.0
        var site = SiteModel(width:hallWidth+2*span,depth:9.2,seed:seed)
        let stone = seed & 32 == 0 ? 0xc8bca8:0xbcbab1
        let frame = 0x365659, leaf = seed & 16 == 0 ? 0x6b833b:0x547243
        let roof = [0x456d71,0x944e36,0x486078][Int((seed>>6)%3)]
        let high = 0.98, run = 17.0, landing = 3.6
        for sign in [-1.0,1.0] {
            func x(_ distance:Double) -> Double { sign*(end+distance) }
            // Top of the passenger apron is 5 cm above the road. The
            // ramps climb parallel to the tracks at just under 6%.
            site.box(x(span/2),0,-0.13,span,0.13,9.2,stone,52)
            site.box(x(landing/2),-2.8,0,landing,high,3.6,0xd4c9b3)
            let mid = x(landing+run/2), yaw = sign*Double.pi/2
            site.box(mid,-2.8,-high/2,3.6,high,run,0xd4c9b3,0,0,yaw,rise:high)
            // Leave the high end open to the platform. Screen the drop
            // along the sloping edge and the remaining low-level plaza.
            site.box(x((span+landing)/2),-4.51,0,span-landing,1.82,0.16,frame)
            site.box(mid,-1.08,high/2,0.16,0.82,run,frame,0,0,yaw,rise:high)
            site.box(x(landing/2),-1.08,high,landing,0.82,0.16,frame)

            // A short passenger shelter faces the drop-off bay. Keep
            // the full length of the outer two metres open for walking.
            if span>40 || (sign>0) == (seed & 1 == 0) {
                let bay = x(10.6)
                site.box(bay,0.85,3.16,10.5,0.28,3.08,roof)
                site.box(bay,2.33,3.09,10.55,0.08,0.16,0xede3cf,0,1)
                for d in [-4.6,0,4.6] {
                    site.box(bay+d,-0.39,0,0.18,3.16,0.18,frame)
                    site.box(bay+d,0.86,2.97,0.14,0.19,2.94,frame,0,1)
                }
                for d in [-2.3,2.3] {
                    site.part("bench",bay+d,0.49,0,3.1,1.1,0.86,0x905c3e,0,1,.pi)
                }
            }
            // The ramp foot needs a clear turn before the first tree.
            // Older, larger halls have room for a third planted island.
            for i in 0..<(span>40 ? 3:2) {
                let pos = x(25.3+Double(i)*8.6)
                site.part("planter",pos,-1.49,0,5.4,0.62,4.4,0xab9b87)
                site.part("crown",pos,-1.49,0.55,5.3,7.6,5.3,leaf,9)
                site.part("bench",pos,1.42,0,3.4,1,0.84,0x85634b,0,1,.pi)
            }
        }
        return site
    }
}
