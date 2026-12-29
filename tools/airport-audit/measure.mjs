import fs from 'node:fs'
import assert from 'node:assert/strict'
import {apronClearance,simultaneous} from './gates.mjs'
import {movement,runwayMargins} from './movement.mjs'

const out=process.argv[2]
const read=name=>fs.readFileSync(out+'/'+name,'utf8')
const data=name=>JSON.parse(read(name+'.json'))
const save=(name,item)=>fs.writeFileSync(out+'/'+name+'.json',JSON.stringify(item,null,2)+'\n')
const fleet=data('fleet'), web=data('web'), ground=data('ground'), native=data('native'), mesh=data('mesh')
const survey=data('sites'), fields=survey.filter(s=>s.sample), coverage=survey.filter(s=>!s.sample)
const stats=data('acceptance'), crew=data('crew')
const fail=stats.failures
const check=(pass,...args)=>{if(!pass)fail.push(args.join(' '))}
const count=(a,key)=>a.reduce((n,s)=>n+(s[key].length??s[key]),0)
const close=(a,b)=>Math.abs(a-b)<0.0001
assert.equal(fields.length,30)
assert.equal(coverage.length,168)
const ids=fleet.map(p=>p.id).sort()
assert.equal(new Set(ids).size,15)
assert.equal(fleet.length,15)
assert(ids.includes('a388') && ids.includes('b779'))
for(const list of [crew,stats.profiles,web]) assert.deepEqual(list.map(p=>p.id).sort(),ids)
assert.equal(stats.fields.length,168)
const large=stats.fields.filter(f=>f.layout!=='compact').length
const compact=coverage.length-large
const matrix=f=>[f.family,f.seed,f.layout,f.island].join('/')
assert.equal(large,88)
assert.equal(new Set(coverage.map(matrix)).size,168)
assert.deepEqual(stats.fields.map(matrix),coverage.map(matrix))
// Each layout retains the five original banks. Large layouts add one
// four-aircraft bank per direction, each with an A380 and a folding 777-9.
check(stats.turns===coverage.length*20+large*8 && stats.fields.every(f=>
    f.layout==='compact'?f.variants===14 && f.turns===20:f.variants===15 && f.turns===28),'fleet coverage')
check(stats.superTurns===large*2 && stats.superRejected===compact*2 && stats.rejects===coverage.length*2,
    'A380 assignment and rejection')
check(stats.gearChecks>0 && stats.bodySteering>0,'A380 pavement and steering coverage')
check(stats.foldedTurns===coverage.length+large*2,'777-9 fold coverage')
check(stats.additionalBanks===1920 && stats.additionalFlights===10368,"seed sweep")
check(stats.crossings>0 && stats.intervals>=168 && stats.shortestHold>=12,'mixed traffic coverage')
check(ground.length===12 && ground.every(g=>g.native),'native equipment catalogue')
check(mesh.some(v=>v.hits>0 && v.file==='aircraft/b779.glb'),'historical wing strike control')
for(const plane of fleet) {
    const {id}=plane, profile=stats.profiles.find(p=>p.id===id)
    const w=web.find(p=>p.id===id), c=crew.find(p=>p.id===id), control=native[id]
    assert.equal(control.count,count(fields.filter(f=>id!=='a388'||f.layout!=='compact'),'turns'))
    check(control.lostHolds>0 && control.lostQueues>0,id,'negative control')
    check(['noseGear','mainGear','halfTrack','reference','rotate'].every(k=>close(profile[k],plane[k])) &&
        profile.length>=plane.length-0.001 && profile.span>=plane.full.span-0.001 &&
        profile.span>=plane.traffic.span-0.001 && profile.length>=plane.full.length-0.001,id,'dimensions')
    const hull=[...plane.hull,...plane.trafficHull]
    check(hull.every(([x,z])=>Math.hypot(x-plane.reference,z)<=profile.radius &&
        Math.abs(z)*2<=profile.clearanceSpan+0.001),id,'full wings and separation radius')
    const unmatched=profile.wheels.slice()
    for(const {center:[x,,z]} of plane.wheels) {
        const i=unmatched.findIndex(([aft,port])=>close(aft,x) && close(port,z))
        if(i>=0) unmatched.splice(i,1)
    }
    check(plane.wheels.length===profile.wheels.length && unmatched.length===0,id,'wheel positions')
    if(id==='a388') check(plane.wheels.length===11 && plane.mainSteer.length===2 &&
        plane.mainSteer.every(w=>w.limit===15 && w.threshold===20) && c.count===stats.superTurns,id,'gear and turns')
    if(id==='b779') check(plane.folded.span<plane.full.span && profile.clearanceSpan>=plane.full.span &&
        c.count===stats.foldedTurns,id,'extended reservation and fold cycles')
    check(plane.portDoors[0].sill.every((x,i)=>close(x,profile.door[i]) && close(x,w.bridgeTarget[i])),id,'L1')
    check(w.need>=w.unfoldedSemiSpan && plane.steerLimit>=stats.steering,id,'gate and steering limits')
    check(close(profile.runway,control.rollDistance) && close(profile.seconds,control.rollDuration) &&
          close(profile.speed,control.liftSpeed) && close(profile.touchdown,control.touchdown),id,'native performance')
    check(c.count>=(id==='a388'?large*2:coverage.length) && c.marshalled===c.count && c.detach===c.count && c.bridgeExtended===c.count &&
        !c.reinitialized && !c.wallPassed && !c.barLimit && !c.hitchLimit,id,'equipment')
}
check(count(crew,'count')===stats.turns,'crew coverage')
const apron=apronClearance(coverage,fleet)
const moving=movement(fields,fleet), m=moving.summary
const margins=runwayMargins(fields,fleet), timed=simultaneous(fields,fleet)
const heavy=apron.filter(s=>s.heavy)
check(heavy.filter(s=>s.mainTerminal).length===coverage.length*2 &&
    heavy.filter(s=>!s.mainTerminal).length===coverage.length*2 &&
    heavy.filter(s=>s.superjet && !s.mainTerminal).length===large*2 &&
    !heavy.some(s=>s.superjet && s.mainTerminal) &&
    apron.every(s=>s.adjacent>=4 && s.passing>=4),'stand clearance')
check(!m.unmatchedHolds && !m.reversals.length && m.bends===m.withArrow && m.backwards>0,'route guidance')
check(m.fleet.every(p=>p.count>0 && !p.overruns) && Object.values(margins).every(hits=>!hits.length),'runway protection')
check(timed.samples>0 && timed.hits.length===0,'paired wings')
// The 5.4 m bridge foot may meet a curved wall or sit inside it.
// Accumulate winding across both outer walls and courtyard cutouts.
function atTerminal([x,z],buildings) {
    let winding=0
    for(const ring of buildings) for(let i=0;i<ring.length;i++){
        const [a,b]=ring[i],[u,v]=ring[(i+1)%ring.length],dx=u-a,dz=v-b
        const t=Math.max(0,Math.min(1,((x-a)*dx+(z-b)*dz)/(dx*dx+dz*dz||1)))
        if(Math.hypot(x-a-t*dx,z-b-t*dz)<=2.7) return true
        if((z<b)!==(z<v) && x<a+(z-b)*dx/dz) winding+=v>b?1:-1
    }
    return winding!==0
}
function connected777(s,f,p,gate) {
    const frame=f.frames[f.changes.parked+65]
    if(!gate.bridge || !frame || frame[4]!==1 || !atTerminal(f.bridgeRoot,s.buildings)) return false
    const [x,z,yaw]=frame,c=Math.cos(yaw),d=Math.sin(yaw)
    const [aft,,port]=p.door,nx=x+c*p.reference,nz=z+d*p.reference
    return Math.hypot(nx-gate.nose[0],nz-gate.nose[1])<.001 &&
        Math.hypot(nx-c*aft+d*port-f.bridgeDoor[0],nz-d*aft-c*port-f.bridgeDoor[1])<.001 &&
        Math.hypot(f.bridgeDoor[0]-gate.bridge[0],f.bridgeDoor[1]-gate.bridge[1])<.1
}
for(const s of survey) {
    const key=s.family+' '+s.seed
    check(!s.missing && !s.unnamed && !s.holdsWithoutSigns && !s.namesWithoutSigns.length &&
        !s.endsWithoutSigns.length && !s.unmatched && !s.offWaterSupport,key,'network')
    check(s.active===(s.family==='regional'?3:s.layout==='compact'?4:6),key,'schedule')
    for(const f of s.turns) {
        const p=stats.profiles.find(p=>p.id===f.aircraft),gate=s.stands[f.stand]
        check(gate.gate!=null && gate.bridge!=null,key,p.id,'passenger gate')
        if(p.id==='b779' || p.id==='b77w') check(connected777(s,f,p,gate),key,p.id,'terminal bridge')
        check(gate.heavy===(p.span>40) && gate.scale*40.6>=p.clearanceSpan+8,key,p.id,'bay')
    }
}
check(fields.every(f=>fields.some(s=>s.family===f.family && s.turns.some(t=>t.aircraft==='b779' && s.stands[t.stand].mainTerminal))), 'terminal service in each airport family')
check(stats.mainTerminal777+stats.satellite777===stats.foldedTurns,'777-9 passenger concourse coverage')
check(fields.every(s=>s.turns.filter(t=>t.aircraft==='a388').length===(s.layout==='compact'?0:1)),
    'A380 reference flights at every large airport')
const summary={engine:read('engine-revision').trim(),host:read('host-revision').trim(),...stats,
    large,compact,offshore:coverage.filter(s=>s.island).length,contacts:apron.length,heavy:heavy.length,
    routes:count(coverage,'routes'),lanes:count(coverage,'lanes'),holds:count(coverage,'holds'),
    adjacency:Math.min(...apron.map(s=>s.adjacent)),passing:Math.min(...apron.map(s=>s.passing)),
    arrows:m.withArrow,reverseArrows:m.backwards,signs:m.bends,shots:timed.samples,
    flags:timed.hits.length,intervalChecks:timed.intervals,maxTow:Math.max(...crew.map(c=>c.maxBar)),
    status:fail.length?'FAIL':'PASS'}
save('movement',moving)
save('runway',margins)
save('timed',timed)
save('gates',apron)
save('summary',summary)
console.log(summary.status,stats.fields.length,'layouts',stats.turns,'turnarounds',summary.routes,'routes')
if(fail.length) { console.error(fail.length,'failures',fail.slice(0,22)); process.exitCode=1 }

// Retain actual recorded poses and measured silhouettes, never bundle GLBs.
const labels={courtyard:'Twin courts',necklace:'Three wheels',radialCore:'Bay arc',fanCore:'Fan',midfieldCore:'Midfield'}
const samples=fields.map(s=>{
    const name=labels[s.family]??s.family[0].toUpperCase()+s.family.slice(1)
    const gates=s.stands.filter(g=>g.gate)
    const turns=s.turns.map(({aircraft,start,changes,stand,frames,names,inbound,outbound,bridgeRoot,bridgeDoor,crew})=>({
        aircraft,start,changes,names,inbound,outbound,gate:s.stands[stand].gate,bridgeRoot,bridgeDoor,
        crew:Object.fromEntries(Object.entries(crew).map(([tick,actors])=>[tick,actors.map(({model,point:[x,z],heading})=>
            [model,+x.toFixed(2),+z.toFixed(2),+heading.toFixed(2)])])),
        frames:frames.map(([x,z,t,,bridge,fold])=>{
            const p=[+x.toFixed(2),+z.toFixed(2),+t.toFixed(5)]
            if(bridge||fold) p.push(+bridge.toFixed(4),+fold.toFixed(4))
            return p
        })
    }))
    const service=s.stands.filter(g=>g.gate==null).map(g=>g.nose)
    const lanes=s.segments.map(([a,b],i)=>[a,b,s.laneIDs[i],s.laneOneWay[i],s.laneWidths[i]])
    return {name,family:s.family,seed:s.seed,gates,service,turns,west:s.west,strips:s.strips,
        lanes,buildings:s.buildings,aprons:s.aprons,holds:s.stopBars.map(h=>h.center)}
})
const report={summary,samples,fleet,crew}
const json=JSON.stringify(report).replaceAll('<','\\u003c')
const page=fs.readFileSync(new URL('viewer.html',import.meta.url),'utf8')
fs.writeFileSync(out+'/audit.html',page.replace('/*AUDIT_DATA*/null',()=>json))
