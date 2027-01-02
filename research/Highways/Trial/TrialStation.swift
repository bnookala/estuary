import Foundation
import simd

/// Both rail networks retain their track centres, railcar clocks and
/// construction envelopes. Fit the parts passengers use inside those limits.
enum TrialStation {
    static func load(_ tile:CruiseColumn,_ p:Point,_ y:Double) -> Double {
        let field=tile.metro.sample(tile.origin+p,elevation:y)
        return max(0,min(1,0.58*field.density+0.37*field.jobs+0.19*field.corridor))
    }

    static func regional(_ stop:RegionalRail.Stop,map:Landscape,end:Double) -> TrialStationLayout {
        let terminus=end != 0
        var demand=0.0,bias=0.0
        if let tile=map.cruise {
            let n=Double(tile.populations[stop.name] ?? 0)
            let demandAtTown=min(1,sqrt(n/36000))
            func score(_ x:Double)->Double {
                let q=stop.at(x,-110)
                return load(tile,q,map.ground(q))
            }
            let a=score(-310), b=score(310)
            demand=max(0.46*score(0)+0.27*(a+b),demandAtTown)
            bias=b-a
            // The stub end carries the buffer stops, not a second exit.
            bias-=0.24*end
        }
        return TrialStationLayout(demand:demand,bias:bias,regional:true,terminus:terminus,
                                  transfer:false,freight:stop.freight)
    }

    /// The outer edge of a cantilever always rests above the passenger
    /// platform. Only the high, unsupported lip can project over a vehicle.
    static func shelter(_ plan:TrialStationLayout,_ span:ClosedRange<Double>,
                        outer:Point,along u:Point,inward v:Point,height:Double,
                        wide:Bool,color:Int,kit:inout CivicBatch) {
        let length=span.upperBound-span.lowerBound
        let p=outer+u*((span.lowerBound+span.upperBound)/2)
        let yaw=atan2(-v.x,v.y)
        let w=plan.depth, base=height+(wide ? 5.2:3.92)
        let pitch=wide ? 1.46:0.86
        let bays=max(2,Int(length/(wide ? 11:14)))
        let column=min(2.63,w*0.39)
        for i in 0...bays {
            let x=(Double(i)/Double(bays)-0.5)*(length-2.4)
            let q=p+u*x
            kit.add("block",q+v*column,height,yaw,0.37,base-height+pitch*column/w,0.46,0x3d5053)
            kit.add("block",q+v*(w/2),base-0.29,yaw,0.45,0.32,w-0.18,0x516263,rise:pitch)
        }
        // Pitch the roof up from the street. Glazing runs between the
        // metal leaves. The line colour is visible from both approaches.
        func leaf(_ start:Double,_ end:Double,_ tint:Int) {
            let t=end-start
            kit.add("block",p+v*((end+start)*w/2),base+pitch*start,
                    yaw,length,0.24,t*w,tint,rise:pitch*t)
        }
        leaf(0,0.27,0xccd2c9)
        leaf(0.27,0.57,0x62959c)
        leaf(0.57,1,0xe7dfcf)
        kit.add("block",p+v*0.12,base-0.51,yaw,length,0.81,0.26,color)
        kit.add("block",p+v*(w-0.09),base+pitch-0.18,yaw,length,0.42,0.21,0x4d6466)
    }

    /// A high span at a busy stop leaves the rail gauge and transfer lifts
    /// clear. Ribs track the rise of the glazed barrel, including the ends.
    static func shed(_ plan:TrialStationLayout,_ span:ClosedRange<Double>,
                     origin:Point,axis u:Point,height:Double,color:Int,kit:inout CivicBatch) {
        let length=span.upperBound-span.lowerBound, v=Point(-u.y,u.x)
        let p=origin+u*((span.lowerBound+span.upperBound)/2)
        let yaw=atan2(u.y,u.x), w=plan.depth/2
        let spring=height+5.3, pitch=2.0+1.68*plan.demand
        let bays=max(2,Int(length/13))
        for sign in [-1.0,1] {
            let edge=p+v*(sign*10.85)
            kit.add("block",edge,spring-0.68,yaw,length,0.84,0.9,color)
            for i in 0...bays {
                let x=(Double(i)/Double(bays)-0.5)*(length-1.4)
                kit.add("block",edge+u*x,height,yaw,0.52,spring-height,0.53,0x40575c)
            }
        }
        for i in -4..<4 {
            let a=Double(i)/4,b=Double(i+1)/4
            let start=spring+pitch*(1-a*a), rise=pitch*(a*a-b*b)
            let q=p+v*((a+b)*w/2)
            let tint=abs(a+b)<0.6 ? 0x518693:abs(a+b)<1.3 ? 0xc6d3d2:0x9dafae
            kit.add("block",q,start,yaw,length,0.33,w/4,tint,rise:rise)
            for j in 0...bays {
                let x=(Double(j)/Double(bays)-0.5)*(length-1.4)
                kit.add("block",q+u*x,start-0.19,yaw,0.55,0.64,w/4,0xf1e8d0,rise:rise)
            }
        }
    }

    static func metroPlan(_ lines:[MetroRail.Line],index:Int,stop i:Int,tile:CruiseColumn,
                          ground:(Point)->Double) -> TrialStationLayout {
        let line=lines[index], node=line.nodes[i], u=line.axis(i), v=Point(-u.y,u.x)
        func score(_ x:Double,_ z:Double)->Double {
            let p=node.p+u*x+v*z
            return load(tile,p,ground(p))
        }
        let a=score(-250,0), b=score(250,0)
        let demand=score(0,0)*0.42+(a+b)*0.18+(score(0,-210)+score(0,210))*0.11
        let transfer=lines.count>1 && i==line.interchange
        return TrialStationLayout(demand:demand,bias:b-a,regional:false,
                                  terminus:i==0 || i==line.nodes.count-1,transfer:transfer,
                                  lower:transfer && index==0)
    }

    static func metro(_ lines:[MetroRail.Line],index:Int,stop i:Int,tile:CruiseColumn,
                      plan:TrialStationLayout,roads:Clearing,paving:PavementSetbacks,
                      ground:(Point)->Double,kit:inout CivicBatch) {
        let line=lines[index], node=line.nodes[i], u=line.axis(i), v=Point(-u.y,u.x)
        let yaw=atan2(u.y,u.x), level=node.y+1.06
        let transfer=lines.count>1 && i==line.interchange
        let lower=transfer && index==0
        func at(_ x:Double,_ z:Double)->Point { node.p+u*x+v*z }
        let demand=plan.demand
        let length=plan.length
        let other=transfer ? lines[1-index]:nil
        let across=other.map { $0.axis($0.interchange) }
        let cosine=abs(simd_dot(u,across ?? v))
        let sine=sqrt(max(0.000001,1-cosine*cosine))
        // Keep new entrances outside both deck projections. Check the
        // complete lift footprint against the reserved streets below.
        var lifts=[Double]()
        for sign in [-1.0,1] {
            let q=at(0,sign*7.95)
            kit.add("block",q,node.y-1.43,yaw,length,2.49,6.95,0xcac9bb)
            kit.add("surface",at(0,sign*4.99),level+0.02,yaw,length,1,0.55,0xf4c450)
            var best=Double.infinity, entrance:Double?
            let distance=length/2-8
            let width=7.1+4.8*demand
            for j in -15...15 {
                let x=distance*Double(j)/15
                if transfer && (abs(x)-width/2)*sine<13+19*cosine {continue}
                let p=at(x,sign*14.65)
                guard let pad=paving.fit(.init(center:p,width:width,depth:6.7),along:u),
                      pad.width==width, pad.depth==6.7 else {continue}
                if !tile.procedural && roads.contains(p) {continue}
                let corners=[p+u*(width/2),p-u*(width/2)].flatMap { [$0-v*3.1,$0+v*3.1] }
                if corners.contains(where:{abs(ground($0)-ground(p))>0.75}) {continue}
                let focus=at(x*3,sign*85)
                let approach=load(tile,focus,ground(focus))
                var walk=0.25*abs(x-distance*sign*0.55)-22*approach
                // Seek a nearby cross street, with a level landing.
                for run in [-21.0,21] where roads.contains(p+u*run) {walk-=4}
                if walk<best {best=walk;entrance=x}
            }
            guard let x=entrance else {continue}
            lifts.append(x)
            let p=at(x,sign*14.65), y=ground(p)
            let rise=ground(p+v*6)-ground(p-v*6)
            let bank=ground(p+u*(width/2+2))-ground(p-u*(width/2+2))
            kit.add("surface",p,y+0.2-rise/2,yaw,width+4,1,12,0xbeb8a5,45,rise:rise,bank:bank)
            kit.add("block",p,y-0.9,yaw,width,level-y+4.67,6.7,0x709194,40)
            kit.add("block",p,level+3.77,yaw,width+0.46,0.51,6.92,line.color)
            kit.add("block",p+v*(sign*4.55),y+3.34,yaw,width+0.65,0.34,2.9,0xe1daca)
            kit.add("block",p+v*(sign*3.36),y+0.1,yaw,width*0.48,3.2,0.16,0x334a50)
        }

        var gap:ClosedRange<Double>?
        if lower {
            // The transfer concourse provides shelter over the middle.
            let half=max(21.3,(11*cosine+2.9)/sine+1.2)
            gap=(-half)...half
        } else if !transfer && !lifts.isEmpty {
            // Direct crossing between side platforms above the trains,
            // sited at the mean door position. No piers in the train path.
            let x=lifts.reduce(0,+)/Double(lifts.count)
            let w=5+3*demand, h=level+4.65
            kit.add("block",at(x,0),h,yaw,w,0.63,21.65,0xb2aa9a)
            kit.add("block",at(x,0),h+0.63,yaw,w-0.3,3.16,21.4,0x68959c,40)
            kit.add("block",at(x,0),h+3.79,yaw,w+0.24,0.38,21.76,line.color)
            for sign in [-1.0,1] {
                kit.add("block",at(x,sign*9.17),level,yaw,w-0.5,4.7,3.2,0x798d8c,40)
            }
            gap=(x-w/2-0.25)...(x+w/2+0.25)
        }
        for span in plan.spans(removing:gap) {
            if plan.vault {
                shed(plan,span,origin:node.p,axis:u,height:level,color:line.color,kit:&kit)
            } else {
                for sign in [-1.0,1] {
                    shelter(plan,span,outer:at(0,sign*11.26),along:u,inward:v * -sign,
                            height:level,wide:false,color:line.color,kit:&kit)
                }
            }
        }
        if ProcessInfo.processInfo.environment["ESTUARY_SURVEY"] != nil {
            print("PLATFORM",tile.origin+node.p,"metro",index,"load",demand,"length",length,
                  "vault",plan.vault,"entries",lifts.count,"transfer",transfer)
        }
    }
}
