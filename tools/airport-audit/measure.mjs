import fs from 'node:fs'
import assert from 'node:assert/strict'
import {gates,simultaneous,heavyStudy,zones} from './gates.mjs'
import {movement,runwayMargins} from './movement.mjs'

const out=process.argv[2]
const read=name=>fs.readFileSync(out+'/'+name,'utf8')
const data=name=>JSON.parse(read(name+'.json'))
const save=(name,item)=>fs.writeFileSync(out+'/'+name+'.json',JSON.stringify(item,null,2)+'\n')
const fleet=data('fleet'), web=data('web'), ground=data('ground'), native=data('native'), mesh=data('mesh')
const survey=data('sites'), fields=survey.filter(s=>s.sample), coverage=survey.filter(s=>!s.sample)
const count=(a,key)=>a.reduce((n,s)=>n+(s[key].length??s[key]),0)
function aggregate(a) {
    const keys=['routes','missing','unnamed','active','lanes','holds','holdsWithoutSigns','namesWithoutSigns',
        'endsWithoutSigns','offWaterSupport','airliners','unmatched','stands','strips']
    return {fields:a.length,offshore:a.filter(s=>s.island).length,contacts:a.flatMap(s=>s.stands.filter(t=>t.gate)).length,
        ...Object.fromEntries(keys.map(k=>[k,count(a,k)]))}
}
assert.equal(fields.length,30)
assert.equal(coverage.length,168)
assert.equal(fleet.length,14)
for(const p of fleet) assert.equal(native[p.id].count,count(fields,'turns'))
const heavy=heavyStudy(coverage,fleet)
save('heavy',heavy)
const zoning=zones(fields,fleet)
save('zones',fields.map(({family,seed},i)=>({family,seed,zone:zoning[i]})))
const capacity=[...new Set(coverage.map(s=>s.family))].map(family=>{
    const plans=heavy.filter(s=>s.family===family)
    const candidates=id=>plans.map(s=>s.rows.filter(r=>r[id].candidate).length)
    const narrow=candidates('a20n'), wide=candidates('b779')
    return {family,plans:plans.length,contacts:plans.flatMap(s=>s.rows).length,
        narrow:narrow.filter(Boolean).length,wide:wide.filter(Boolean).length,
        narrowGates:narrow.reduce((a,b)=>a+b),wideGates:wide.reduce((a,b)=>a+b)}
})
console.table(capacity)
const check=movement(fields,fleet)
const clearances=runwayMargins(fields,fleet)
const timed=simultaneous(fields,fleet)
const sites=gates(fields,fleet)
const marks=sites.flat()
const moving=check.summary
const matrix=fleet.map(p=>{
    const id=p.id, m=moving.fleet.find(r=>r.id===id)
    const tests=marks.map(s=>s.byID[id])
    const events=clearances[id]
    const size=s=>s.spanLimit>=p.full.span
    const flag=t=>t.lane[1]<0
    assert(tests.every(t=>t.lane[0]!=null && Number.isFinite(t.lane[1])))
    return {id,span:p.full.span,inside:marks.filter(size).length,
        adjacent:tests.filter(t=>t.adjacent.length).length,lane:tests.filter(flag).length,
        laneInside:marks.filter(t=>size(t) && flag(t.byID[id])).length,
        bridge:tests.filter(t=>Math.abs(t.bridge)>2.3).length,
        hold:m.nose[0],push:native[id].pushLimit,out:native[id].taxiOutLimit,in:native[id].inboundLimit,
        runway:new Set(events.map(e=>[e.family,e.seed,e.i].join())).size,
        rollConflict:events.filter(e=>['takeoff','landing'].includes(e.phase)).length,
        pairs:timed.hits.filter(h=>h.a===id && h.b===id).length,
        wing:mesh.find(c=>c.file==='aircraft/'+id+'.glb' && c.hits)?.seconds??null}
})
const summary={engine:read('engine-revision').trim(),host:read('host-revision').trim(),
    capacity,coverage:aggregate(coverage),sample:aggregate(fields),matrix,moving,
    pairIntervals:timed.intervals,times:timed.samples,minimum:timed.minimum,
    pairFlags:timed.hits.length,orderedFlags:new Set(timed.hits.map(t=>t.a+'/'+t.b)).size,
    spanRange:[Math.min(...marks.map(g=>g.spanLimit)),Math.max(...marks.map(g=>g.spanLimit))],
    bundled:ground.filter(g=>g.native).map(g=>g.id)}
save('movement',check)
save('runway',clearances)
save('timed',timed)
save('gates',sites)
save('summary',summary)
console.table(matrix)
console.log('Full audit data in',out)

// Export a local, network-independent viewer. Include only geometry derived
// from the survey and the aircraft measurements, never embed the GLBs.
const labels={courtyard:'Twin courts',necklace:'Three wheels',radialCore:'Bay arc',fanCore:'Fan',midfieldCore:'Midfield'}
const samples=fields.map((s,i)=>{
    const name=labels[s.family]??s.family[0].toUpperCase()+s.family.slice(1)
    const stands=s.stands.filter(g=>g.gate)
    const gates=sites[i].map((g,j)=>({...g,nose:stands[j].nose,entry:stands[j].entry}))
    const needed=new Set(gates.flatMap(g=>Object.values(g.byID).map(v=>v.lane[0])))
    const lanes=Object.fromEntries([...needed].map(k=>[k,[s.laneIDs[k],...s.segments[k]]]))
    const poly=path=>'M'+path.map(([x,z])=>Math.round(x)+','+Math.round(z)).join('L')
    return {name,family:s.family,seed:s.seed,gates,lanes,zone:zoning[i],strips:s.strips,
        pavement:s.segments.map(poly).join(''),buildings:(s.buildings??[]).map(b=>poly(b)+'Z').join('')}
})
const demo=fields.find(s=>s.family==='midfieldCore' && s.seed===1848)
const trace=[4,3].map(k=>{
    const f=demo.turns[k]
    return f.frames.slice(1545*2-f.start,1572*2-f.start+1).map(p=>p.slice(0,3))
})
const report={summary,samples,fleet,web,native,trace,mesh,crew:data('crew')}
const json=JSON.stringify(report,(_,v)=>typeof v==='number'?+v.toFixed(6):v).replaceAll('<','\\u003c')
const page=fs.readFileSync(new URL('viewer.html',import.meta.url),'utf8')
fs.writeFileSync(out+'/audit.html',page.replace('/*AUDIT_DATA*/null',()=>json))
