import Foundation
#if TRIAL_MODULE
@testable import EstuaryKit
#endif

// Run with check_transfers.sh. Keep geometry fixed while changing only the
// inland market. Neither the ship envelopes nor the gate should move.
func checkPortMarkets() {
    checkPortRoads()
    var count=0, grain=0, chilled=0, both=0, diverted=0
    var arrangements=Set<Int>()
    for span in stride(from:170.0,through:700.0,by:10) {
        for depth in stride(from:136.0,through:292,by:12) {
            for gate in stride(from:28-span/2,through:span/2-28,by:24) {
                for demand in [0.0,0.5,1] {
                    let plain=TrialPortYard(span:span,depth:depth,gate:gate,demand:demand)
                    precondition(plain.elevator==nil && !plain.blocks.contains{$0.chilled})
                    let p=TrialPortYard(span:span,depth:depth,gate:gate,demand:demand,
                                        crops:0.25+demand*0.7,consumers:1-demand*0.5)
                    precondition(p.roads==plain.roads && p.berths.map(\.center)==plain.berths.map(\.center))
                    precondition(!p.blocks.isEmpty && p.blocks.contains{!$0.chilled})
                    let access=p.loadingAccess
                    precondition(access.first==p.roads.first && access.last==p.roads.last)
                    if access.count<p.roads.count { diverted+=1 }
                    for (i,slot) in p.berths.enumerated() where i != p.elevator?.berth {
                        precondition(slot.cranes.count==(slot.hull == .coaster ? 2:3))
                        for x in slot.cranes {
                            precondition(access.allSatisfy{abs(x-$0)>(p.large ? 9:7)+2.6+4})
                        }
                    }
                    count+=1
                    let cold=p.blocks.contains{$0.chilled}
                    if cold {chilled+=1}
                    guard let bank=p.elevator else {continue}
                    grain+=1
                    if cold {both+=1}
                    arrangements.insert(bank.rows*100+bank.columns)
                    precondition(bank.columns>=2 && bank.rows>=2)
                    precondition(Double(bank.rows)*13<=bank.rear-bank.front)
                    precondition(bank.front>=p.front+8 && bank.rear<=p.back-8)
                    let east=bank.west+bank.width
                    let slot=p.berths[bank.berth]
                    precondition(p.berths.count>1)
                    precondition(abs(slot.center-4*slot.hull.scale.z-bank.belt)<=28*slot.hull.scale.z+0.001)
                    precondition(p.roads.allSatisfy{$0<=bank.west-7.99 || $0>=east+7.99})
                    for b in p.blocks {
                        let half=(b.cross ? b.width:b.length)/2
                        precondition(b.center.x+half<=bank.west+0.001 || b.center.x-half>=east-0.001)
                    }
                }
            }
        }
    }
    precondition(grain>0 && both>0 && chilled>both && diverted>0 && arrangements.count>1)
    print("Port markets",count,"grain",grain,"chilled",chilled,"both",both,
          "bin arrangements",arrangements.count,"restricted crane crossings",diverted)
}

/// The three truck mouths need room even for almost parallel approaches,
/// either side of the quay and either width of divided road.
func checkPortRoads() {
    var count=0
    for i in -18...18 { for j in -18...18 { for lanes in [2,3] {
        let (a,b)=TrialPort.spread(Double(i)*0.085,Double(j)*0.085,lanes)
        precondition(max(abs(a),abs(b))<1.7)
        precondition(abs(a-b)>1.16 && (i==j || (a>b)==(i>j)))
        count+=1
    }}}
    var map=StreetNetworkMap(regional:[])
    map.append(Point(-100,0),Point(100,0),.regional)
    func lane(_ y:Double)->[RouteSample] {
        [0.0,17,38].map { step in
            RouteSample(point:Point(17,y+38-step),distance:step,ground:0,level:0.32,water:false,creek:false)
        }
    }
    precondition(!map.attachQuay(lane(2)))
    precondition(map.attachQuay(lane(0)))
    for x in [-100.0,100] {
        precondition(map.route(from:Point(17,38),to:Point(x,0))?.count==4)
    }
    print("Truck approach angles",count,"both directions connected")
}
