import Foundation
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

extension TrialPortYard {
    /// The truck intake, silos, conveyor and open hatch must fit together.
    /// A dry bulk call only displaces a container call on a mixed quay.
    struct Elevator {
        let berth, rows, columns: Int
        let west, front, rear, height: Double
        var width: Double { Double(columns)*13+16 }
        var belt: Double { west+Double(columns)*6.5 }
        var intake: Double { west+width-8 }

        static func fit(_ slots:[Berth],_ lanes:[Double],_ front:Double,_ back:Double,
                        _ gate:Double,_ crops:Double)->Elevator? {
            guard slots.count>1, crops>0.12 else { return nil }
            let deep=Int((back-front-16)/13)
            let wanted=2+Int(6*crops)
            var best=Double.infinity, choice:Elevator?
            for (a,b) in zip(lanes,lanes.dropFirst()) {
                let maxColumns=min(wanted,Int((b-a-32)/13))
                if maxColumns<2 || deep<2 {continue}
                for columns in 2...maxColumns {
                    let rows=min(deep,Int(ceil(Double(wanted*wanted)/Double(columns))))
                    let bank=Double(columns)*13
                    let width=bank+16
                    // Retain a working container block in another parcel.
                    guard zip(lanes,lanes.dropFirst()).contains(where:{ lo,hi in
                        lo != a && hi-lo>=44
                    }) else {continue}
                    for (i,slot) in slots.enumerated() {
                        let reach=slot.hull.scale.z
                        let hold=slot.center-4*reach
                        let preferred=min(b-8-width,max(a+8,hold-bank/2))
                        for west in [a+8,b-8-width,preferred] {
                            let offset=abs(west+bank/2-hold)
                            if offset>28*reach {continue}
                            let shortage=abs(Double(wanted*wanted-rows*columns))
                            let left=west-a-8, right=b-8-width-west
                            let waste=(left<19 ? left:0)+(right<19 ? right:0)
                            let score=offset+shortage*10+abs(west+width-8-gate)*0.13
                                + waste*2+(reach-1)*50
                            if score>=best {continue}
                            best=score
                            choice=Elevator(berth:i,rows:rows,columns:columns,west:west,
                                            front:front+8,rear:back-8,height:20+14*crops)
                        }
                    }
                }
            }
            return choice
        }

        func emit(to batch:inout CivicBatch,at:(Double,Double)->Point,
                  yaw:Double,level:Double,slot:Berth) {
            func box(_ x:Double,_ z:Double,_ y:Double,_ w:Double,_ h:Double,
                     _ d:Double,_ tint:Int) {
                batch.add("block",at(x,z),level+y,yaw,w,h,d,tint)
            }
            let cream=0xdedbc8, steel=0x395864, gold=0xd99534
            let rowPitch=(rear-front)/Double(rows)
            let diameter=min(12.4,rowPitch-0.6)
            let gallery=height+1.6
            for j in 0..<rows {
                let z=front+(Double(j)+0.5)*rowPitch
                for i in 0..<columns {
                    let x=west+(Double(i)+0.5)*13
                    batch.add("drum",at(x,z),level,yaw,diameter,height,diameter,cream)
                    batch.add("drum",at(x,z),level+height,yaw,diameter+0.42,0.62,diameter+0.42,steel)
                    batch.add("drum",at(x,z),level+height+0.62,yaw,4.5,1.1,4.5,cream)
                }
                box(belt,z,gallery,Double(columns-1)*13+4,1.6,2.45,0xaeafa1)
            }
            // Two continuous truck lanes run past a covered weigh hopper.
            let mid=(front+rear)/2, last=rear-rowPitch/2
            box(intake,mid,0,14,0.11,rear-front,0x525a5b)
            for side in [-1.0,1] {
                box(intake+side*6.25,mid,0.11,0.78,6.5,11,steel)
                box(intake+side*3,mid,0.11,4.7,0.12,17,0x988c74)
            }
            box(intake,mid,6.6,14,1.1,13,steel)
            box(intake-6.25,mid,0.11,2.5,gallery+3,5.5,cream)
            box((intake-6.25+belt)/2,mid,gallery+1.65,intake-6.25-belt,1.65,2.5,steel)
            // The treadway passes over the apron lane. The ship loader
            // stands seaward of the crane rails, clear of the truck loop.
            let off=slot.hull.beam/2+3.6, origin=4.8
            box(belt,(origin+last)/2,gallery+1.65,2.8,1.7,last-origin+3,gold)
            box(belt,origin,0,5.1,gallery+5,5.2,steel)
            box(belt,(origin-off)/2,gallery,3.3,1.75,origin+off+3,gold)
            let deck=Alignment.sea+8.02*slot.hull.scale.y-level
            let length=slot.hull.scale.z*74, beam=slot.hull.beam*0.73
            let x=slot.center-4*slot.hull.scale.z
            for sign in [-1.0,1] {
                box(x,-off+sign*beam/2,deck,length,1.4,1.15,steel)
                box(x+sign*length/2,-off,deck,1.1,1.4,beam,steel)
            }
            box(x,-off,deck,length,0.85,beam,0xb48d52)
            box(belt,-off,deck+0.86,1.65,gallery-deck,1.65,cream)
        }
    }
}
