import Foundation
import simd

// Test curved ramps at the simulated clock, including a negative time and
// arbitrary seeks. A receiver must get the exact point and level of the car.
func check(_ traffic:TrialTraffic) {
    var joins=0
    for service in traffic.services {
        for pair in zip(service.legs,service.legs.dropFirst()) {
            let a=traffic.paths[pair.0.path], b=traffic.paths[pair.1.path]
            let first=a.nodes.first { $0.time==pair.0.to }!
            let second=b.nodes.first { $0.time==pair.1.from }!
            precondition(first.p==second.p && first.h==second.h)
            joins+=1
        }
    }
    precondition(joins==traffic.turns+traffic.transfers)
    func sample(_ seconds:Double,_ density:Double)->[TrafficPose] {
        var cars=[TrafficPose]()
        traffic.sample(seconds:seconds,eye:.zero,range:30000,density:density) { car in
            precondition(car.yaw.isFinite && car.rise.isFinite && car.level.isFinite)
            cars.append(car)
        }
        return cars
    }
    precondition(sample(5,0).isEmpty)
    var poses=0
    for clock in [-4.7,0,4.3,18.7,39,72.3,133.7,95213.5] {
        let full=sample(clock,1), low=sample(clock,0.5), again=sample(clock,1)
        precondition(low.count<=full.count && full.count==again.count)
        var current=0
        for (a,b) in zip(full,again) {
            precondition(a.seed==b.seed && a.point==b.point && a.yaw==b.yaw && a.level==b.level)
            if current<low.count && a.seed==low[current].seed && a.point==low[current].point {current+=1}
        }
        precondition(current==low.count)
        poses+=full.count
    }
    print("TIMETABLE",traffic.turns,"turns",traffic.transfers,"transfers",traffic.misses,
          "unmatched",joins,"continuous joins",poses,"poses")
}

// The same viaduct can face housing on one side and an open lot on
// the other. Translation across index cells cannot change that decision.
for base in [Point.zero, Point(-106,88), Point(237.3,-164.9)] {
    var sample=TrialRoadside()
    let normal=Point(0,1)
    precondition(sample.empty && sample.exposure(base,normal,8)==0)
    for x in [-13.0,13.0] {
        sample.record(base+Point(x,28),roof:14,width:16,depth:16)
    }
    precondition(sample.exposure(base,normal,8)>1.1)
    precondition(sample.exposure(base,-normal,8)==0)
    precondition(sample.exposure(base,normal,40)==0)
    precondition(sample.exposure(base-normal*120,normal,8)==0)
}

// Demand changes the timetable even when geometry and the random keys stay fixed.
let road=TrialLine(points:(0...150).map { Point(Double($0*10),0) },
    heights:[Double](repeating:15,count:151),kind:"main",lanes:2,seed:117)
let slip=TrialLine(points:bezier(Point(660,-7.1),Point(810,-7.1),Point(840,-40),Point(840,-150),60),
    heights:(0...60).map { 15-Double($0)/6 },kind:"ramp",lanes:1,seed:411)
let empty=TrialTraffic([road,slip]) { _ in 0 }
let busy=TrialTraffic([road,slip]) { _ in 1 }
precondition(busy.turns==1 && busy.misses==0 && busy.paths[0].duration>empty.paths[0].duration)
precondition(busy.services[0].fill>empty.services[0].fill)
check(busy)

// A flyover climbs from one outer lane onto the other. At both joins
// there must be an uninterrupted path and a gap in the receiving timetable.
let upper=TrialLine(points:(0...150).map { Point(1080,750-Double($0*10)) },
    heights:[Double](repeating:25,count:151),kind:"main",lanes:2,seed:619)
let link=TrialLine(points:bezier(Point(420,-7.1),Point(820,-7.1),Point(1072.9,-180),Point(1072.9,-480),128),
    heights:(0...128).map { 15+Double($0)*10/128 },kind:"ramp",lanes:1,seed:153)
let bridge=TrialTraffic([road,upper,link]) { p in min(1,abs(p.x)/1400) }
precondition(bridge.turns==1 && bridge.transfers==1 && bridge.misses==0)
check(bridge)
let transfer=bridge.services.last!
let middle=transfer.legs[1]
let departure=transfer.phase+transfer.legs[0].duration
let arrival=departure+middle.duration
for (join,point) in [(departure,link.points.first!),(arrival,link.points.last!)] {
    var witnessed=false
    for trip in 0..<20 {
        let time=join+transfer.interval*Double(trip)
        var poses=[TrafficPose]()
        bridge.sample(seconds:time,eye:.zero,range:5000,density:1) { poses.append($0) }
        if let crossing=poses.first(where:{simd_distance($0.point,point)<0.001}) {
            witnessed=true
            let dir=Point(-sin(crossing.yaw),cos(crossing.yaw))
            let normal=Point(-dir.y,dir.x)
            for other in poses where other.seed != crossing.seed {
                let delta=other.point-crossing.point
                if abs(simd_dot(delta,normal))<2.5 && abs(crossing.level-other.level)<4 {
                    precondition(abs(simd_dot(delta,dir))>(other.vehicle.length+crossing.vehicle.length)/2)
                }
            }
        }
    }
    precondition(witnessed)
}

checkPortMarkets()

// Fit the entire quay range with variable landside gate position and cargo pressure.
var count=0, blank=0, mixed=0, mixedFleet=0
var maxBoxes=0
for span in stride(from:170.0,through:700.0,by:10) {
    for depth in stride(from:136.0,through:292,by:12) {
        for gate in stride(from:28-span/2,through:span/2-28,by:24) {
            for demand in [0.0,0.5,1] {
                let p=TrialPortYard(span:span,depth:depth,gate:gate,demand:demand)
                precondition(p.roads.contains(where:{abs($0-gate)<0.01}))
                let ships=p.berths
                precondition(!ships.isEmpty)
                precondition(ships.first!.center-ships.first!.hull.length/2 > -span/2+11.9)
                precondition(ships.last!.center+ships.last!.hull.length/2 < span/2-11.9)
                for (a,b) in zip(ships,ships.dropFirst()) {
                    precondition(b.center-a.center > (a.hull.length+b.hull.length)/2+23.9)
                }
                for (a,b) in zip(p.roads,p.roads.dropFirst()) {
                    precondition(b-a>=19.99)
                }
                for (i,b) in p.blocks.enumerated() {
                    let w=b.cross ? b.width:b.length
                    let d=b.cross ? b.length:b.width
                    precondition(abs(b.center.x)+w/2 < span/2-15.99)
                    precondition(b.center.y-d/2 > p.front+7.99)
                    precondition(b.center.y+d/2 < p.back-7.99)
                    precondition(p.roads.allSatisfy { abs($0-b.center.x) > w/2+7.99 })
                    for c in p.blocks.prefix(i) {
                        let dx=c.cross ? c.width:c.length
                        let dz=c.cross ? c.length:c.width
                        precondition(abs(b.center.x-c.center.x)>(w+dx)/2-0.01 || abs(b.center.y-c.center.y)>(d+dz)/2-0.01)
                    }
                }
                if p.blocks.isEmpty {blank+=1}
                if p.blocks.contains(where:{$0.cross}) && p.blocks.contains(where:{!$0.cross}) {mixed+=1}
                if p.berths.contains(where:{$0.hull == .regional}) && p.berths.contains(where:{$0.hull == .coaster}) {mixedFleet+=1}
                count+=1
                maxBoxes=max(maxBoxes,p.blocks.count)
            }
        }
    }
}
precondition(blank==0 && mixed>0 && mixedFleet>0)
print("Synthetic sites",count,"empty",blank,"mixed orientations",mixed,"mixed hulls",mixedFleet,"max blocks",maxBoxes)

// The caller can supply arbitrary additional region seeds, or seed,column,row.
for arg in CommandLine.arguments.dropFirst() {
    try autoreleasepool {
        let parts=arg.split(separator:",").map{Int($0)!}
        let seed=UInt32(parts[0])
        let hub=MetroScale(seed:seed,around:.zero,procedural:true).center
        let index=EstuaryCruise.index(hub)
        let (source,_)=try Directory.cruiseAssets(url:URL(fileURLWithPath:"Native/Assets/Port.esk"),seed:seed)
        let bake=try CruiseBake(parts.count>1 ? parts[1]:index.x,row:parts.count>2 ? parts[2]:index.y,directory:source)
        print("Region",seed,bake.column.key,bake.column.row)
        if let traffic=bake.directory.traffic?.highways {check(traffic)}
        fflush(stdout)
    }
}
