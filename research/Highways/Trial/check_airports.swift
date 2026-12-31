import Foundation
import simd

let start=UInt32(CommandLine.arguments[1])!, end=UInt32(CommandLine.arguments[2])!
var divided=0, shared=0, combined=0, halls=0
var clusters=[Int:Int](), islands=[Int:Int](), far=0, gates=0, requested=0
var changed=0, servedByOne=0, servedBySeveral=0
var sizes=Set<Point>(), counts=[Int:Int](), sites=0, turned=0, expanded=0, planes=0
var changes=[Double](), areas=[Double]()
var wings=0, crossings=0, apronSamples=0, direct=0, transfers=0, linear=0
for seed in start...end {
    let atlas=SettlementAtlas(seed:seed,around:.zero)
    guard atlas.hasAirport else {continue}
    let index=EstuaryCruise.index(atlas.airport)
    let (assets,_) = try Directory.cruiseAssets(url:URL(fileURLWithPath:"Native/Assets/Port.esk"),seed:seed)
    var d=assets
    var tile=CruiseColumn(index.x,row:index.y,directory:&d,procedural:true)
    guard let original=tile.airport, original.reclamation==nil else {continue}
    var proposal=original
    proposal.halfSize=TrialAir.searchBounds(original,tile)
    tile.airport=proposal
    let landscape=Landscape(directory:d,cruise:tile)
    let initial=TrialAir.initial(proposal,landscape)
    let site=TrialAir.fit(proposal,landscape,initial)
    let repeatSite=TrialAir.fit(proposal,landscape,TrialAir.initial(proposal,landscape))
    precondition(site.center==repeatSite.center && site.half==repeatSite.half && site.yaw==repeatSite.yaw)
    precondition(!site.strips.isEmpty && site.strips.count==repeatSite.strips.count)
    let layout=TrialAir.campus(site)
    let duplicate=TrialAir.campus(repeatSite)
    // Counterfactual, with the exact same strip survey and random stream.
    // A smaller market should surrender gates even without a different seed.
    let quiet=TrialAir.Survey(center:site.center,half:site.half,yaw:site.yaw,
                              demand:site.demand*0.50,strips:site.strips,terminalState:site.terminalState)
    let smaller=TrialAir.campus(quiet)
    precondition(smaller.requested<=layout.requested && smaller.capacity<=layout.capacity)
    if smaller.capacity<layout.capacity {changed+=1}
    let banks=layout.terminals
    if !layout.satellites.isEmpty {
        if banks.count==1 {servedByOne+=1} else {servedBySeveral+=1}
    }
    precondition(banks.flatMap(\.piers).map(\.x)==duplicate.terminals.flatMap(\.piers).map(\.x))
    precondition(layout.satellites.map(\.center)==duplicate.satellites.map(\.center))
    precondition(!banks.isEmpty && banks.count==duplicate.terminals.count)
    precondition(layout.capacity>=layout.requested && layout.capacity<=layout.requested+1)
    precondition(layout.doors+260 < site.half.y)
    for bank in banks {
        halls+=1
        let primary=bank.primary
        precondition(bank.piers.contains(where:{$0.x==primary.x}))
        // Test both limits of the distributor setback. Every intermediate
        // position should lead to the same choice of curb capacity.
        let street=min(site.half.y-141,layout.doors+179)
        let curb=TrialAir.Forecourt(bank,site.demand,street)
        let farStreet=min(site.half.y-141,layout.doors+243)
        let outer=TrialAir.Forecourt(bank,site.demand,farStreet)
        let quietCurb=TrialAir.Forecourt(bank,quiet.demand,street)
        precondition(outer.divided==curb.divided)
        if curb.divided && !quietCurb.divided {combined+=1}
        precondition(curb.near>bank.doors && curb.near<=curb.far && curb.far<street)
        precondition(curb.far>=quietCurb.far)
        if curb.divided {
            divided+=1
            precondition(street-curb.far>110)
        } else { shared+=1 }
    }
    for (a,b) in zip(banks,banks.dropFirst()) { precondition(b.left-a.right>70) }
    for s in layout.satellites {
        precondition(s.center.y-s.depth/2-layout.lead>85 && layout.cross-s.center.y-s.depth/2>85)
    }
    for r in site.strips {
        let outside=TrialAir.reverseTaxi(r,site.half.y)
        precondition(outside<r.z-125 && r.taxi>r.z+125 && outside > -site.half.y+100)
    }
    if site.strips[0].z+site.half.y>520 {far+=1}
    clusters[banks.count,default:0]+=1
    islands[layout.satellites.count,default:0]+=1
    gates+=layout.capacity
    requested+=layout.requested
    let field=AirportPlan(center:site.center,elevation:original.elevation,yaw:site.yaw,
                          seed:original.seed,family:original.family,
                          magneticVariation:original.magneticVariation,trialSurvey:site)
    tile.airport=field
    let map=Landscape(directory:d,cruise:tile)
    let axis=Point(cos(site.yaw),sin(site.yaw))
    let limit=simd_abs(site.center)+simd_abs(axis)*site.half.x+simd_abs(Point(-axis.y,axis.x))*site.half.y
    precondition(max(limit.x,limit.y)<=CruiseColumn.width/2-1190)
    for strip in site.strips {
        for x in stride(from:strip.start,through:strip.end,by:32) {
            precondition(abs(map.ground(field.world(strip.point(x)))-field.elevation)<0.01)
        }
    }
    var bytes=Data()
    TrialAir.emit(field,terrain:map,to:&bytes,directory:&d,survey:site)
    let model=TrialAir.captured!, paved=model.airportPavement!
    // Recheck the emitted mesh, including the former slivers of grass
    // between each pair of satellite halls and both shuttle turnouts.
    for bank in banks {
        let principal=bank.primary.x
        for pier in bank.piers where pier.x != principal {
            wings+=1
            let roof=model.parts.filter {
                abs($0.position.x-pier.x)<pier.width/2 && $0.position.y>bank.root &&
                $0.position.y<bank.doors && $0.y>12
            }
            precondition(roof.contains{$0.mesh=="barrel"} && !roof.contains{$0.mesh=="sawtooth"})
        }
    }
    let routes=layout.transfers
    precondition(routes==duplicate.transfers && routes.count==layout.satellites.count)
    precondition(zip(routes,routes.dropFirst()).allSatisfy { $0<$1 })
    for (s,x) in zip(layout.satellites,routes) {
        transfers+=1
        if s.length>s.depth*7.5 {linear+=1}
        let door=s.entrance(to:x)
        if abs(x-door.curb.x)<0.001 {direct+=1}
        precondition(paved.supports(door.curb+Point(door.side*31,0)))
    }
    for (a,b) in zip(layout.satellites,layout.satellites.dropFirst()) {
        crossings+=1
        precondition(b.left-a.right>=154-0.0001)
        for x in stride(from:a.right,through:b.left,by:8) {
            for y in stride(from:layout.lead,through:layout.cross,by:8) {
                precondition(paved.supports(Point(x,y)))
                apronSamples+=1
            }
        }
    }
    let aircraft=model.parts.filter{$0.mesh=="airliner"}
    let walls=model.parts.filter{$0.mesh=="block" && ($0.kind==40 || $0.kind==13)}
    for part in model.parts {
        let r=simd_abs(part.position)+part.extent
        precondition(r.x<=site.half.x+10 && r.y<=site.half.y+10)
    }
    for (i,plane) in aircraft.enumerated() {
        precondition(paved.supports(plane.position))
        if plane.y != 0.32 {
            let tip=Point(-plane.axis.y,plane.axis.x)*17.8*plane.height
            let nose=plane.axis*(19*plane.height)
            for delta in [tip,-tip,nose,-nose] {precondition(paved.supports(plane.position+delta))}
        }
        for other in aircraft.prefix(i) {
            precondition(simd_distance(plane.position,other.position)>=17.5*(plane.height+other.height))
        }
        for wall in walls {
            let delta=simd_max(simd_abs(plane.position-wall.position)-wall.extent,Point.zero)
            precondition(simd_length(delta)>=17.5*plane.height)
        }
    }
    let old=original.halfSize.x*original.halfSize.y/250000
    let area=site.half.x*site.half.y/250000
    print("Field",seed,index,"km²",old,"to",area,"dimensions",site.half*2,
          "bearing",site.yaw,"strips",site.strips.count,"planes",aircraft.count,"terminals",banks.count,"satellites",layout.satellites.count,"piers",banks.map{$0.piers.count},"rear",site.strips[0].z+site.half.y>520)
    sites+=1
    sizes.insert(site.half)
    counts[site.strips.count,default:0]+=1
    planes+=aircraft.count
    if site.yaw != original.yaw {turned+=1}
    if area>old {expanded+=1}
    changes.append(1-area/old)
    areas.append(area)
}
precondition(sites>0)
print("Sites",sites,"distinct dimensions",sizes.count,"strip counts",counts,"turned",turned,"planes",planes)
print("Area range",areas.min()!,areas.max()!,"expanded",expanded,"median saving",
      (changes.sorted()[(sites-1)/2]+changes.sorted()[sites/2])/2)

print("Terminal groups",clusters,"satellites",islands,"far aprons",far,"gates",gates,"requested",requested)
print("Fewer gates under reduced demand",changed,"satellites serving one terminal",servedByOne,
      "satellites serving multiple terminals",servedBySeveral)
print("Terminal buildings",halls,"split curbs",divided,"shared curbs",shared,"combined at half demand",combined)
print("Secondary roofs",wings,"satellite transfers",transfers,"straight",direct,"linear roofs",linear,
      "paved crossings",crossings,"apron samples",apronSamples)
