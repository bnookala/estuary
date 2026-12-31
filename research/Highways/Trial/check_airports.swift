import Foundation
import simd

let start=UInt32(CommandLine.arguments[1])!, end=UInt32(CommandLine.arguments[2])!
var sizes=Set<Point>(), counts=[Int:Int](), sites=0, turned=0, expanded=0, planes=0
var changes=[Double](), areas=[Double]()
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
          "bearing",site.yaw,"strips",site.strips.count,"planes",aircraft.count)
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
