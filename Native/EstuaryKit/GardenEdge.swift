import simd

/// Beyond an enclosed kitchen garden there can still be room for an
/// orchard. Unfenced titles keep their existing shade tree near the house.
enum GardenEdge {
    struct Lawn {
        let pad:PavementSetbacks.Pad
        let level, rise, bank:Double
    }

    static func fit(center:Point,axis:Point,width:Double,depth:Double,spare:Double,
                    planted:Bool,paving:PavementSetbacks,ground:(Point)->Double,
                    blocked:(Point)->Bool) -> Lawn? {
        let start = planted ? 22.0:0
        let run = min(spare,44)-start
        guard width>=7, run>=6 else { return nil }
        let n = Point(-axis.y,axis.x)
        let c = center+n*(depth/2+0.35+start+run/2)
        guard let pad = paving.fit(.init(center:c,width:width,depth:run),along:axis),
              pad.depth>=6, pad.width>=7 else { return nil }
        let x = axis*(pad.width/2), z = n*(pad.depth/2), p = pad.center
        let level = ground(p)
        let rise = ground(p+z)-ground(p-z), bank = ground(p+x)-ground(p-x)
        guard hypot(rise/pad.depth,bank/pad.width)<=0.05 else { return nil }
        let count = max(2,Int(ceil(pad.depth/7)))
        for i in 0...count {
            let t = Double(i)/Double(count)-0.5
            for j in [-0.5,0,0.5] {
                let q = p+x*(2*j)+z*(2*t)
                let h = ground(q)
                guard h>0.65, abs(h-level-bank*j-rise*t)<0.075, !blocked(q) else { return nil }
            }
        }
        return Lawn(pad:pad,level:level,rise:rise,bank:bank)
    }

    static func emit(center:Point,axis:Point,width:Double,depth:Double,spare:Double,
                     seed:UInt32,planted:Bool,paving:PavementSetbacks,ground:(Point)->Double,
                     blocked:(Point)->Bool,to batch:inout CivicBatch) -> PavementSetbacks.Pad? {
        guard let lawn = fit(center:center,axis:axis,width:width,depth:depth,spare:spare,
                             planted:planted,paving:paving,ground:ground,blocked:blocked) else { return nil }
        let p = lawn.pad.center, w = lawn.pad.width, d = lawn.pad.depth
        let n = Point(-axis.y,axis.x), yaw = atan2(axis.y,axis.x)
        var rng = CitySurvey.Random(state:seed ^ 0xafc754e1)
        let tint = [0x789353,0x789052,0x6e884b,0x7c9958][Int(4*rng.draw())]
        batch.add("surface",p,lawn.level+0.102-lawn.rise/2,yaw,w,1,d,tint,4,1,
                  rise:lawn.rise,bank:lawn.bank)
        if rng.draw()<0.66 {
            let q = p+n*(d/2-0.4)
            batch.add("block",q,lawn.level+lawn.rise*(0.5-0.4/d)-0.08,yaw,
                      w,1.15+rng.draw()*0.65,0.74,0x496d39,0,1,bank:lawn.bank)
        }
        // Use the far end of deep plots and leave a central lawn open.
        guard d>=10, rng.draw()<0.71 else { return lawn.pad }
        let side = rng.draw()<0.5 ? -1.0:1.0
        let q = p+axis*(side*(w/2-3.2))+n*(d/2-4)
        let rear = simd_dot(q-center,n)-depth/2
        guard planted || rear>12 else { return lawn.pad }
        let spread = 4.1+1.7*rng.draw()
        batch.add("crown",q,ground(q)-0.1,yaw,spread,spread*1.34,spread,
                  rng.draw()<0.5 ? 0x617f43:0x527240,9,1)
        return lawn.pad
    }
}
