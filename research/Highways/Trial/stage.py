#!/usr/bin/env python3
"""Create a disposable build of the native visual experiment. Never modify the input tree."""
from pathlib import Path
import shutil, subprocess

here=Path(__file__).resolve().parent
root=here.parents[2]
out=root/'.native/trial'
out.mkdir(exist_ok=True,parents=True)
work=out/'experiment'
# Freeze the comparison at the same kit and shader revision on both sides.
base='b51a4be6243d7c38b7a4ebc6c318f7e883c9f969'
work.mkdir(exist_ok=True)
subprocess.run(['tar','-xf','-','-C',work],input=subprocess.check_output(
    ['git','-C',root,'archive',base,'Native/Assets','Native/Mac','Native/EstuaryKit','tools/build-mac.sh']),check=True)
src=work/'Native/EstuaryKit'
for f in here.glob('Trial*.swift'):
    shutil.copy2(f,src/f.name)

def patch(name,old,new):
    path=src/(name+'.swift')
    data=path.read_text()
    assert data.count(old)==1,(name,old,data.count(old))
    path.write_text(data.replace(old,new))

patch('Cruise','        var operations:EstuaryAirport?', '''        var trial = TrialPlan()
        if procedural && !hostAirportTraffic {
            trial.make(region,terrain,roads:builder.roads,directory:d)
        }
        var operations:EstuaryAirport?''')
patch('Cruise','        if let field=region.airport {','''        if let field=region.airport, field.reclamation == nil, procedural && !hostAirportTraffic {
            TrialAir.emit(field,terrain:terrain,to:&bytes,directory:&d)
        } else if let field=region.airport {''')
patch('Airports','    let layout: AirportPlan.Layout','    lazy var layout: AirportPlan.Layout = plan.layout')
patch('Airports','        layout = plan.layout\n','')
patch('Cruise','UrbanFabric.emit(region,terrain,roads:', 'UrbanFabric.emit(region,terrain,trial:&trial,roads:')
patch('Cruise','        // Plant after accepting the city.', '''        trial.finish(region,terrain,clear:&clear,to:&bytes,directory:&d)
        // Plant after accepting the city.''')
patch('UrbanFabric','static func emit(_ tile: CruiseColumn,_ map: Landscape,roads:', 'static func emit(_ tile: CruiseColumn,_ map: Landscape,trial:inout TrialPlan,roads:')
patch('UrbanFabric','        func reserved(_ p: Point) -> Bool {','        let proposedPort = trial.port\n        func reserved(_ p: Point) -> Bool {')
patch('UrbanFabric','if mask.contains(p) || commons.contains(p)', 'if proposedPort?.excludesHousing(p)==true || mask.contains(p) || commons.contains(p)')
patch('UrbanFabric','MetroRail(tile,map,blocked:{ reserved($0) || regional.near($0) })',
      'MetroRail(tile,map,blocked:{ trial.blocked($0) || reserved($0) || regional.near($0) })')
# Protect foundations but let the street graph run underneath the viaduct.
patch('UrbanFabric','        let approaches = d.streetNetwork?.collectorApproaches ?? []', '''        let vacated=trial.released
        if trench != nil {
            for s in graph.segments {
                trial.walls.street(s.a,s.b,halfWidth:s.footpath ? 1.6:survey.roads[s.road].width/2+2.6)
            }
            for e in d.streetNetwork?.edges ?? [] where e.kind != .metro {
                trial.walls.street(e.a,e.b,halfWidth:8.6)
            }
        }
        let widened=trial.promoted, frontageZone=trial.approachLand, corridor=trial.rampLand
        for line in trial.lines {
            let radius = line.kind=="main" ? 6.5+Double(line.lanes)*3.6 : 5.5
            for (a,b) in zip(line.points,line.points.dropFirst()) {
                decks.street(a,b,halfWidth:radius)
            }
        }
        let approaches = d.streetNetwork?.collectorApproaches ?? []''')
patch('Surveys','''        let options = fitted.filter { $0.site == site.name }
        guard !options.isEmpty else { return .init(site.name, "Pasture", 1, 0.94, -0.09, 0.09, 1, 0.23, 0.24) }
        return options[Int((seed &* 2_654_435_761) ^ UInt32(site.i * 7177)) % options.count]''',
'''        var r = CitySurvey.Random(state:planKey(site.center,seed))
        let stretch = min(1.24,max(0.81,sqrt(site.w/max(1,site.d))))
        let bend = min(1.18,0.38+0.73*r.draw()+abs(site.grade))
        return .init(site.name,"Survey",0.82+r.draw()*0.26,bend,r.draw()*0.38-0.23,
                     (r.draw()-0.5)*0.38,stretch,r.draw()*0.55,r.draw()*0.51)''')
patch('CitySurvey','''        let profile = metro.profile, compact = profile==4 || profile==5
        let formal = profile==0 || profile==7
        let pitch = [1960.0,1720,1280,1410,1190,1320,1150,1810,1580][profile]
        let variance = [0.076,0.33,0.44,0.40,0.57,0.38,0.59,0.23,0.26][profile]''',
'''        var charterStream = Random(state:planKey(metro.center,worldSeed ^ 0xaf22))
        let growth = min(1,Double(metro.hubs.count)/15)
        let pitch = 1870.0 - growth*510 + charterStream.draw()*270
        let variance = 0.12 + charterStream.draw()*0.38''')
patch('CitySurvey','                    let direction = metro.angle','''                    let compact = field.jobs*0.6+field.density*0.55 > 0.56
                    let formal = spine.influence>0.5 && simd_length(g)<0.017
                    let direction = metro.angle''')
patch('MetroRail','''        let spread = [43,51,40,41,33,34,41,43,32][metro.profile]
        let maxLegs = [4,4,3,3,6,5,4,4,6][metro.profile]''','''        let demand = min(1,Double(hubs.count)/14)
        let spread = Int(51-17*demand+9*rng.draw())
        let maxLegs = Int(3+2*demand+2*rng.draw())''')
patch('MetroRail','        let bearing = spine.influence>0.46 ? spine.bearing:metro.angle','''        let corridors = hubs.filter { simd_distance($0,hub)>1400 }.sorted {
            simd_distance_squared($0,hub)<simd_distance_squared($1,hub)
        }
        let axis = (corridors.first ?? (hub+Point(cos(spine.bearing),sin(spine.bearing))))-hub
        let bearing = atan2(axis.y,axis.x)''')
patch('MetroRail','        for index in 0..<2 {','''        let branches = min(2,max(1,corridors.filter{simd_distance($0,hub)<17500}.count))
        for index in 0..<branches {''')
patch('MetroRail','            let angle = index==0 ? base:first + Double.pi/2','''            let others = corridors.map{ atan2($0.y-hub.y,$0.x-hub.x) }
            let second = others.max { abs(sin($0-first)) < abs(sin($1-first)) } ?? first
            if index==1 && abs(sin(second-first)) < 0.58 { break }
            let angle = index==0 ? base:second''')

# One bounded cut envelope per tile. This is a visual clip against terrain
# material 27 only. The accepted street paths stay at the original level.
patch('Scene','struct Directory: Decodable {','struct Directory: Decodable {\n    var trialCut: TrialCut? = nil')
patch('UrbanFabric','        let proposedPort = trial.port','        let proposedPort = trial.port, trench = trial.cut\n        var decks = PavementSetbacks()')
patch('UrbanFabric','if proposedPort?.excludesHousing(p)==true || mask.contains(p)','if decks.contains(p) || trench?.transition(p)==true || proposedPort?.excludesHousing(p)==true || mask.contains(p)')
patch('Renderer','    var turf = AirportTurf()','    var turf = AirportTurf()\n    var cutFrame:Vector = .zero, cutBounds:Vector = .zero')
patch('Renderer','                    local.turf = AirportTurf(tile.column.airport)','''                    local.turf = AirportTurf(tile.column.airport)
                    if let cut = tile.directory.trialCut {
                        local.cutFrame = Vector(Float(cut.p.x), Float(cut.p.y), Float(cut.u.x), Float(cut.u.y))
                        local.cutBounds = Vector(Float(cut.run), Float(cut.width+0.2), 0, 0)
                    }''')
shader=work/'Native/Assets/World.metal'
data=shader.read_text()
assert data.count('    float4 turfFrame, turfBounds;')==1 and data.count('    } else if(k==27) {')==1
shader.write_text(data.replace('    float4 turfFrame, turfBounds;', '    float4 turfFrame, turfBounds, cutFrame, cutBounds;').replace(
    '    } else if(k==27) {','''    } else if(k==27) {
        if(cam.cutBounds.x>0.) {
            float2 delta=v.p.xz-cam.cutFrame.xy;
            float2 axis=cam.cutFrame.zw;
            if(abs(dot(delta,axis))<cam.cutBounds.x &&
               abs(dot(delta,float2(-axis.y,axis.x)))<cam.cutBounds.y) discard_fragment();
        }'''))
# Keep the public stop ID and construction grammar, but survey the developed
# half extents independently from population and relief across this site.
patch('Cruise','''                d.stops[i] = .init(name:town.name,geo:site.geo,family:site.family,x:p.x,y:town.elevation,z:p.y,
                                   grade:site.grade,w:site.w,d:site.d,i:i,camera:site.camera)''',
'''                let g = WorldGeography(seed:worldSeed)
                func relief(_ dir:Point) -> Double {
                    let delta = abs(g.height(town.location+dir)-g.height(town.location-dir))
                    return min(1,delta/120)
                }
                let reach = min(1,sqrt(Double(town.population)/30000))
                let breadth = 1180 + 570*reach - 135*relief(Point(740,0))
                let depth = 752 + 260*reach - 104*relief(Point(0,520))
                d.stops[i] = .init(name:town.name,geo:site.geo,family:site.family,x:p.x,y:town.elevation,z:p.y,
                                   grade:site.grade,w:breadth,d:depth,i:i,camera:site.camera)''')

# The grade-separated road and the city must agree about the final street
# section, even if a bridge, police station or public park is planned later.
patch('UrbanFabric','rail.station(p) || railSurvey.protected(p) || commons.contains(p)',
      'proposedPort?.excludesHousing(p)==true || rail.station(p) || railSurvey.protected(p) || commons.contains(p)')
patch('UrbanFabric','max(broad.contains(road) ? 12.6:0,wider.contains(road) ? 10:0,',
      'max(widened.contains(road) ? 15.2:0,broad.contains(road) ? 12.6:0,wider.contains(road) ? 10:0,')
patch('UrbanFabric','return e.footpath ? 2.7:max(arterials.contains(i) ? 12.6:0,',
      'return e.footpath ? 2.7:max(widened.contains(e.road) ? 15.2:0,arterials.contains(i) ? 12.6:0,')
patch('UrbanFabric','        var paving = PavementSetbacks()', '''        // Fit a complete, rotated foundation against the highway envelope.
        // A mid-point test misses the corners of a wide frontage.
        var paving = decks''')
patch('UrbanFabric','            let peak = remnant == nil ? skyline(m,world,u,v)*m.urbanWeight*fade(0.28,0.90,f.jobs):0',
'''            let transit = access.strength(p)
            let hub = transit*transit*min(1.0,0.36+0.72*f.density+0.42*f.jobs)
            let approachBlock = frontageZone.contains(p) || corridor.contains(p) ||
                poly.contains(where:{widened.contains($0.incoming)})
            let metropolis = skyline(m,world,u,v)*m.urbanWeight*fade(0.28,0.90,f.jobs)
            let peak = remnant == nil ? max(metropolis,0.59*hub):0''')
patch('UrbanFabric','let industry = block.industry || regional.goods(p)',
      'let industry = (block.industry && hub<0.43) || regional.goods(p)')
patch('UrbanFabric','let walk = industry ? 0:access.strength(p)','let walk = industry ? 0:transit')
patch('UrbanFabric','let grain = f.density+0.18*walk','let grain = f.density+0.52*walk+(approachBlock ? 0.2:0)')
patch('UrbanFabric','let floors = vintage*2+level*3+0.65*nearby.services',
      'let floors = vintage*2+level*3+0.65*nearby.services+hub*(5+6*vintage)')
patch('UrbanFabric','let shop = industry || (remnant == nil && random()<',
'''let boulevard = approachBlock || frontageZone.contains(edge.a+axis*edge.length*0.5)
                let shop = industry || boulevard || hub>0.38 || (remnant == nil && random()<''')
patch('UrbanFabric','let apartment = shop || replacement ||',
'''let apartment = shop || replacement || corridor.contains(foot) || frontageZone.contains(foot) ||''')
patch('UrbanFabric','                    var ceiling = Double.infinity',
'''                    if !industry && !tower {
                        let storeys = 2+floor(1.8*random()+5.0*hub+2*f.jobs)
                        if hub>0.28 || boulevard {h=max(h,3.35*storeys)}
                    }
                    var ceiling = Double.infinity''')
patch('Cruise','            mask.protect(d.draws,bytes)', """            mask.protect(d.draws,bytes)
            trial.freightDistrict(region,terrain,&mask,clear:&clear,to:&bytes,directory:&d)
            trial.reclaim(region,terrain,&mask,clear:&clear,to:&bytes,directory:&d)
            trial.infill(region,terrain,&mask,to:&bytes,directory:&d)""")
patch('UrbanFabric','        var civic = CivicBatch()\n        if tile.procedural {',
      """        trial.join(map,roads,survey,&graph,rail)
        let gradeChanges=trial.lowApproaches
        var civic = CivicBatch()
        if tile.procedural {""")
patch('UrbanFabric','if proposedPort?.excludesHousing(p)==true || rail.station(p)',
      'if gradeChanges.contains(p) || proposedPort?.excludesHousing(p)==true || rail.station(p)')
patch('UrbanFabric','                reserved(p) || map.isWet(p) || avenue.contains(p) || track(p) || regional.facilities.contains(p)',
      '                gradeChanges.contains(p) || reserved(p) || map.isWet(p) || avenue.contains(p) || track(p) || regional.facilities.contains(p)')
patch('UrbanFabric','                    let streetLife = max(activity.homes,activity.shops)',
      '''                    if vacated.contains(edge.a+axis*midpoint) {continue}
                    let streetLife = max(activity.homes,activity.shops)''')

# Keep the underlying street graph and its parks. Fit the foundation
# first. An exposed parcel with a good street can still serve businesses.
patch('UrbanFabric','let vacated=trial.released',
      'let vacated=trial.released, noise=TrialExposure(trial.lines)')
patch('UrbanFabric','let dx = axis*wide/2, dz = normal*deep/2',
      """let dx = axis*wide/2, dz = normal*deep/2
                    if !industry && corridor.contains(foot) && noise.unsuitable(foot,dx,dz) {
                        if !shop || noise.pinched(foot,dx,dz) {continue}
                    }""")
# Large contiguous groves are retained on less developed land. On expensive
# urban land let separate owners release parts of a forest for redevelopment.
patch('UrbanFabric','            if block.park {',
      """            let reuse = min(0.87,0.49*f.jobs+0.29*f.density+0.24*walk+(industry ? 0.27:0))
            if block.park && (block.outline.count<4 || f.density<0.38 || random()>reuse) {""")
from stage_air import stage_air
from stage_boulevard import apply_boulevard
stage_air(patch)
apply_boulevard(patch,shader)
# At altitude, bias turf behind the pavement. Both use this survey's
# frame. Keep foreground geometry and all other terrain at normal depth.
source=shader.read_text()
mark="    if(kind==85 || kind==86) o.clip.z-="
assert source.count(mark)==1
shader.write_text(source.replace(mark,"""    if(kind==27 && cam.turfBounds.x>0.) {
        float2 edge=abs(float2(o.local.z,o.size.z)-cam.turfFrame.xy)-cam.turfBounds.xy;
        if(max(edge.x,edge.y)<0.) o.clip.z+=z*2.4e-7*smoothstep(1300.,3200.,z);
    }
"""+mark))
from stage_freight import stage_freight
stage_freight(patch)
# Keep the shipping traffic renderer, clock, lights and density control.
# Install the extra timetable only on roads built in this trial.
patch('RoadTraffic','struct RoadTraffic {', '''struct RoadTraffic {
    var highways: TrialTraffic?
    init() {}''')
patch('RoadTraffic','        let camera = SIMD2(eye.x,eye.z), reach = Float(range*range)',
      '''        highways?.sample(seconds:seconds,eye:eye,range:range,density:density,emit)
        let camera = SIMD2(eye.x,eye.z), reach = Float(range*range)''')
patch('UrbanFabric','                        strip.light(index:k,marked:marked,cuts:&cuts,in:&civic)',
      '''                        trench?.bridge(strip,cuts,&civic)
                        strip.light(index:k,marked:marked,cuts:&cuts,in:&civic)''')
from stage_station import stage_station
stage_station(patch)
patch("UrbanFabric","                    let current = StreetWallSetback.Neighbour(center:foot,width:wide,height:h)",
      """                    if !trial.lines.isEmpty && service == nil && !industry && !shop && !tower {
                        trial.roadside.record(foot,roof:high+h,width:wide,depth:deep)
                    }
                    let current = StreetWallSetback.Neighbour(center:foot,width:wide,height:h)""")
from stage_places import stage_places
stage_places(patch)
print(work)
# Road colours carry the lane allocation into the same shader that knows
# about curb returns, crosswalks and packed setbacks on both approaches.
source=shader.read_text()
flags="o.source.w=float((code.x>>16u)|((code.y>>16u)<<8u));"
start="uint2 flags=uint2(uint(v.source.w)&255u,uint(v.source.w)>>8u);"
finish="if(curb>.5) c=hardscape(v.local.xz,c,length(fwidth(v.local.xz)));"
assert all(source.count(marker)==1 for marker in [flags,start,finish,"if(!crowded && k==43 &&"])
shader.write_text(source.replace(flags,flags+"\n        if(obj.tint.w==1. || obj.tint.w==9.) o.source.w+=65536.;")
    .replace("obj.tint.w==8. && obj.size.w<67.","(obj.tint.w==8. || obj.tint.w==9.) && obj.size.w<67.")
    .replace(start,"bool cycle=v.source.w>=65536.;\n        "+start.replace("uint(v.source.w)>>8u","(uint(v.source.w)>>8u)&255u"))
    .replace("if(!crowded && k==43 &&","if(!cycle && !crowded && k==43 &&")
    .replace(finish, """if(cycle && !crowded && edge>1.8 && edge<4.32) {
            float active=smoothstep(.4,2.6,gap)*paintClear*(1.-smoothstep(420.,1060.,dist));
            float buffer=smoothstep(3.76,3.84,edge);
            float3 paint=mix(float3(.16,.494,.419),float3(.79,.78,.69),buffer);
            float arrow=abs(abs(edge-2.86)-.55*fract(v.local.z*.061*sign(v.local.x))*11.);
            if(arrow<.094 && abs(edge-2.86)<.56) paint=float3(.91,.88,.79);
            c=mix(c,paint+.045*grain,active);
        }
        """+finish))
from stage_curb import stage_curb
stage_curb(patch)
patch("Cruise", "            let before = d.draws.count\n            EnergySites.emit", """            let outdoors=trial.outdoors(region,terrain,&mask,clear:&clear,to:&bytes,directory:&d)
            trial.writeViews(region,terrain,cityViews+outdoors)
            let before = d.draws.count
            EnergySites.emit""")
patch("Cruise","        trial.finish(region,terrain,clear:","        let cityViews=trial.finish(region,terrain,clear:")
