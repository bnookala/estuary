import Foundation
import simd

// Build actual city columns and inspect the accepted geometry and service
// data instead of assuming a metro or high-speed market for any one seed.
var metros=0, services=0, legs=0, express=0
for argument in CommandLine.arguments.dropFirst() {
    try autoreleasepool {
        let spec=argument.split(separator:",").map{Int($0)!}
        let seed=UInt32(spec[0])
        let hub=MetroScale(seed:seed,around:.zero,procedural:true).center
        let key=EstuaryCruise.index(hub)
        let (source,_)=try Directory.cruiseAssets(url:URL(fileURLWithPath:"Native/Assets/Port.esk"),seed:seed)
        let bake=try CruiseBake(spec.count>1 ? spec[1]:key.x,row:spec.count>2 ? spec[2]:key.y,directory:source)
        let d=bake.directory
        let map=Landscape(directory:d,cruise:bake.column)
        let views=TrialRailSurvey.views(bake.column,map,d)
        let fast=views.filter{$0.name=="high-speed"}.count
        print("RAIL",seed,bake.column.key,bake.column.row,"express",fast)
        express+=fast
        let stops=d.regionalRail?.stops ?? []
        for (i,s) in stops.enumerated() where s.passenger {
            let plan=TrialStation.regional(s,map:map,end:i==0 ? -1:i==stops.count-1 ? 1:0)
            print("CATCHMENT",s.name,plan.demand,plan.hallWidth)
        }
        guard let metro=d.metroRail, !metro.lines.isEmpty else {return}
        metros+=1
        guard let tram=metro.feeder else {return}
        let line=tram.line, last=line.nodes.count-1
        precondition(line.stops.count>=3 && line.stops.last==last)
        precondition(views.filter{$0.name=="light-depot"}.count==1)
        precondition(views.filter{$0.name=="light-rail"}.count==line.stops.count)
        let cars=d.tracks.filter{$0.mesh=="railcar" && $0.tint==line.color}
        precondition(cars.count==6 && cars.allSatisfy{$0.count==320*(line.stops.count-1)})
        for car in cars {
            bake.bytes.withUnsafeBytes { data in
                for i in 0..<car.count {
                    let p=data.loadUnaligned(fromByteOffset:car.offset+i*16,as:SIMD4<Float>.self)
                    precondition(p.x.isFinite && p.y.isFinite && p.z.isFinite && p.w.isFinite)
                }
            }
        }
        let transfer=metro.lines.flatMap { trunk in trunk.stops.map {simd_distance(trunk.nodes[$0].p,line.nodes[0].p)} }.min()!
        precondition(transfer<=102.001)
        print("PROFILE",tram.streetLevel,"transfer",transfer,"m")
        for (i,n) in line.nodes.enumerated() {
            precondition(n.y-n.ground >= (tram.streetLevel ? 0.189:8.099) && n.y-n.ground <= (tram.streetLevel ? 1.6:21) && metro.near(n.p))
            if i>0 {
                let prev=line.nodes[i-1]
                let step=simd_distance(n.p,prev.p)
                precondition((29...34).contains(step))
                precondition(abs(n.y-prev.y) <= (tram.streetLevel ? Alignment.railway.grade*step:0.856))
            }
        }
        for i in line.stops {
            let n=line.nodes[i]
            precondition(metro.station(n.p))
            if !tram.streetLevel || i==last {
                precondition(line.nodes[max(0,i-1)].y==n.y && line.nodes[min(last,i+1)].y==n.y)
            }
        }
        let end=line.nodes[last], u=line.axis(last)
        let v=Point(-u.y,u.x), shop=end.p+u*(30+tram.shopLength/2)
        precondition(tram.cutsShop(shop-v*24,shop+v*24,8)==tram.streetLevel)
        precondition(!tram.cutsShop(shop+v*26,shop+v*36,8))
        for i in 0...last {
            for sign in [-1.0,1] {
                let index=TrialRailLight.car(line,at:Double(i),offset:13.1*sign)
                let j=max(0,min(last-1,Int(floor(index))))
                let p=line.nodes[j].p+(line.nodes[j+1].p-line.nodes[j].p)*(index-Double(j))
                precondition(abs(simd_distance(p,line.nodes[i].p)-13.1)<0.001)
            }
        }
        for step in stride(from:30.0,through:tram.shopLength+30,by:1) {
            let q=end.p+u*step
            precondition(metro.near(q) && metro.station(q) && !map.isWet(q))
        }
        services+=1
        legs+=line.stops.count-1
        let length=zip(line.nodes,line.nodes.dropFirst()).reduce(0.0){$0+simd_distance($1.0.p,$1.1.p)}
        print("TRAM",line.stops.count,"stops",length,"metres",tram.shopLength,"m depot",end.p)
        fflush(stdout)
    }
}
print("Accepted metros",metros,"feeders",services,"legs",legs,"high speed stations",express)
