import Foundation
import simd
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

extension TrialAir {
    /// Use the curb length left after the bends, entrances and crossings.
    /// A second loading lane is worthwhile only where the first is busy,
    /// with enough room left for the passenger walk and transfer courts.
    struct Forecourt {
        let near, far, left, right: Double
        var divided: Bool { far>near }
        init(_ bank: Terminal,_ demand: Double,_ street: Double) {
            near=bank.doors+32
            left=bank.left+12
            right=bank.right-12
            let usable=right-left-106-Double(bank.piers.count)*21
            let load=Double(bank.bays*2)*(11+12*demand)
            far=near + (load>usable && street-near>143 ? 31:0)
        }

        func emit(_ air: Airfield,_ bank: Terminal,_ index: Int,_ street: Double) {
            let tint=air.liveries[(index+1+Int(air.plan.seed%5))%air.liveries.count]
            let r=min(45,(street-near)*0.24)
            let loop=air.circuit(left,right,near,street,r)
            for (a,b) in zip(loop,loop.dropFirst()) {
                air.line(a,b,24,0x858985,0.22)
                air.line(a,b,19,air.asphalt,0.27)
                air.line(a,b,0.41,air.white,0.30)
            }
            air.pad(Point(bank.center,near-19),right-left-69,16,0xbcb7a6,0.24)
            for x in stride(from:left+56,to:right-42,by:31) {
                let bus=air.bits(4)==1 && !divided
                let paint=air.liveries[air.bits(7)]
                if bank.piers.contains(where:{abs($0.x-x)<12}) {continue}
                air.part(bus ? "coach":"saloon",Point(x,near-5.6),0.31,bus ? 2.6:1.96,
                         bus ? 3.1:1.55,bus ? 11.5:4.6,paint,.pi/2)
            }
            if divided {
                // Ease the bus lane out of the main approach and back at
                // the far end. A sheltered island separates the two streams.
                let span=right-left-2*(r+60)
                let a=left+r+60, b=right-r-60
                let mid=(near+far)/2
                for side in [-1.0,1] {
                    let x=side<0 ? a:b
                    let p=Point(x+side*30,mid)
                    var bend=air.arc(Point(x+side*60,near),Point(x+side*42,near),p)
                    bend+=air.arc(p,Point(x+side*18,far),Point(x,far)).dropFirst()
                    for (s,t) in zip(bend,bend.dropFirst()) {
                        let axis=simd_normalize(t-s)
                        air.line(s-axis,t+axis,16,air.asphalt,0.28)
                        air.line(s,t,0.38,air.white,0.34)
                    }
                }
                air.pad(Point(bank.center,far),span,16,air.asphalt,0.28)
                air.pad(Point(bank.center,mid+1),span,12,0xbcb7a6,0.28)
                for x in stride(from:a+4,to:b-2,by:11) {
                    air.pad(Point(x,far),5,0.46,air.white,0.34)
                }
                // Fit whole bus stops between crossings. Splitting the
                // available interval first gives even a one-pier terminal
                // room for a stop on either side of its only crosswalk.
                let stops = [a] + bank.piers.map(\.x) + [b]
                for (start,end) in zip(stops,stops.dropFirst()) {
                    let clear=end-start-12
                    guard clear>=18 else { continue }
                    let bays=max(1,Int(clear/29))
                    let pitch=clear/Double(bays)
                    for j in 0..<bays {
                        let x=start+6+(Double(j)+0.5)*pitch
                        let p=Point(x,mid+1)
                        air.box(p,5,pitch-1,0.9,11,tint)
                        air.box(p,5.9,pitch-3,0.7,9,air.white)
                        for sign in [-1.0,1] {
                            air.box(p+Point(sign*pitch*0.33,0),0.3,0.8,4.7,0.8,air.metal)
                        }
                        if (j+index)%3 != 1 || bays==1 {
                            air.part("coach",Point(x,far-4.8),0.32,2.8,3.5,12,tint,.pi/2)
                        }
                    }
                }
            }
            // Both long and short terminals get a continuous walk from all
            // loading points to the individual doorways and transfer lots.
            air.line(Point(left+65,far+14),Point(right-65,far+14),6,0xc5bfab,0.29)
            for pier in bank.piers {
                let x=pier.x
                air.line(Point(x,near-22),Point(x,far+16),9,0xc5bfab,0.255)
                for lane in (divided ? [near,far]:[near]) {
                    for step in -4...4 {
                        air.pad(Point(x,lane+Double(step)*1.85),8,0.91,air.white,0.36)
                    }
                }
            }
        }
    }
}
