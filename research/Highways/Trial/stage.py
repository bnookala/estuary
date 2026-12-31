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
patch('UrbanFabric','if mask.contains(p) || commons.contains(p)', 'if proposedPort?.reserves(p)==true || mask.contains(p) || commons.contains(p)')
patch('UrbanFabric','MetroRail(tile,map,blocked:{ reserved($0) || regional.near($0) })',
      'MetroRail(tile,map,blocked:{ trial.blocked($0) || reserved($0) || regional.near($0) })')
# Protect foundations but let the street graph run underneath the viaduct.
patch('UrbanFabric','        let approaches = d.streetNetwork?.collectorApproaches ?? []', '''        trial.join(map,d.streetNetwork)
        for line in trial.lines {
            let radius = line.kind=="main" ? 13.0+Double(line.lanes)*3.6 : 9.0
            for p in line.points { setbacks.reserve(p,radius) }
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
patch('UrbanFabric','        let proposedPort = trial.port','        let proposedPort = trial.port, trench = trial.cut')
patch('UrbanFabric','if proposedPort?.reserves(p)==true || mask.contains(p)','if trench?.transition(p)==true || proposedPort?.reserves(p)==true || mask.contains(p)')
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
print(work)
