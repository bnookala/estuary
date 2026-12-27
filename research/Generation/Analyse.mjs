import fs from 'node:fs'
import {join,dirname,resolve} from 'node:path'
import {pathToFileURL,fileURLToPath} from 'node:url'
import assert from 'node:assert/strict'
import {faces,split,area} from './Blocks.mjs'
import {walk} from './Port.mjs'
import {bend,westX} from './Bank.mjs'
const here=dirname(fileURLToPath(import.meta.url)),dir=resolve(process.argv[2])
const {plan}=await import(pathToFileURL(resolve('src/plan.mjs')))
const source=[walk,bend,westX].map(f=>f.toString()).join('\n')
const port=plan(1847),n=[...port.nodes.values()],index=new Map(n.map((p,i)=>[p.id,i]))
const nodes=n.map(e=>[e.x,e.z])
const edges=[...port.edges.values()].map(({a,b,w,kind})=>[index.get(a.id),index.get(b.id),w,kind==='bridge'?a.j:0])
const lots=port.blocks.flatMap(b=>b.parcels)
const widths={}
for(const period of new Set(lots.map(b=>b.period))) {
  const l=lots.filter(b=>b.period===period).map(b=>b.lot).sort((a,b)=>a-b)
  widths[period]=(l[Math.floor(l.length/2)]+l[Math.ceil(l.length/2)-1])/2
}
const river=[-1,1].map(s=>Array.from({length:201},(_,i)=>{let z=i*30-3000;return[port.center(z)+s*port.width(z),z]}))
const harbour={nodes,edges,river:[...river[0],...river[1].reverse()],forms:port.buildings.map(b=>[b.x,b.z,b.w,b.d]),start:index.get('-1/0/0'),target:index.get('1/0/0')}
// West-bank lattice including its endpoints, excluding the separate
// hamlet loops. The fieldbook shows a central crop.
const west=n.map((q,i)=>[q,i]).filter(([q])=>q.s<0 && q.i<=15)
const ids=new Map(west.map(([,i],j)=>[i,j]))
const pts=west.map(([q])=>[q.x,q.z,q.i,port.center(q.z)-port.width(q.z)])
const links=edges.filter(([a,b])=>ids.has(a)&&ids.has(b)).map(([a,b,w])=>[ids.get(a),ids.get(b),w])
harbour.west={pts,links}
harbour.east=n.map(q=>q.s>0?1:0)
const rowOrder=new Map()
for(const pt of pts){
  if(!rowOrder.has(pt[1]))rowOrder.set(pt[1],[])
  rowOrder.get(pt[1]).push(pt)
}
let minGap=Infinity
for(const row of rowOrder.values()){
  row.sort((a,b)=>a[2]-b[2])
  for(const q of row)for(const delta of [-40,0,40]) {
    assert(Math.abs(westX(q,false,delta)-q[0]-bend(q[1],delta))<1e-7)
    if(q[2]>=2)assert(westX(q,true,delta)===westX(q,true,0))
  }
  for(let j=1;j<row.length;j++)for(const delta of [-40,0,40]){
    const gap=westX(row[j-1],true,delta)-westX(row[j],true,delta)
    minGap=Math.min(gap,minGap)
    assert(gap>35)
  }
}
const bankStudy={nodes:pts.length,fixed:pts.filter(q=>q[2]>=2).length,minGap}
function report(closed){
  const {d,direct}=walk(harbour,harbour.start,closed)
  assert(d.every((x,i)=>Number.isFinite(x)&&x+1e-5>=direct[i]))
  const count=ds=>ds.filter(x=>x<=800).length
  return {closed,direct:direct[harbour.target],network:d[harbour.target],within800:[count(direct),count(d)]}
}
const portStats={bankStudy,n:n.length,edges:edges.length,parcels:lots.length,north:lots.filter(l=>l.dir===-1).length,south:lots.filter(l=>l.dir===1).length,widths,routes:[0,2,-2].map(report)}
function regular(streets){
  const seg=streets.map(([x,y,u,v])=>[Math.hypot(u-x,v-y),Math.atan2(v-y,u-x)*180/Math.PI])
  const sum=seg.reduce((a,[l])=>a+l,0)
  return Math.max(...Array.from({length:90},(_,i)=>seg.reduce((a,[l,h])=>a+(Math.abs((h+405-i)%90-45)<=5?l:0),0)/sum))
}
const key=b=>b.slice(0,2).map(Math.round).join()
function junctions(streets){
  const nodes=new Map()
  const add=(a,b)=>{
    if(!nodes.has(a))nodes.set(a,new Set())
    nodes.get(a).add(b)
  }
  for(const e of streets){
    const a=e.slice(0,2).join(),b=e.slice(2,4).join()
    add(a,b)
    add(b,a)
  }
  const j=[...nodes.values()].filter(s=>s.size>=3)
  return {junctions:j.length,four:j.filter(s=>s.size===4).length}
}
const stats=[],atlas=[]
const seeds=[1847,31,712,2026,9013]
for(const seed of seeds) {
 const load=name=>fs.readFileSync(join(dir,seed+'-'+name+'.json'),'utf8')
 const baseline=load('control')
 for(const other of ['replay','isolated'])assert(baseline===load(other),seed+' '+other+' changed')
 const shared=JSON.parse(load('shared'))
 for(const [i,town] of JSON.parse(baseline).entries()){
  const changed=shared[i]
  const set=new Set(changed.forms.map(key)),retained=town.forms.map(b=>set.has(key(b))?1:0)
  const roadSet=new Set(changed.streets.map(e=>e.join()))
  const f=faces(town.streets),proposals=f.map(split).filter(Boolean)
  const row={seed,name:town.name,volume:town.forms.length,match:retained.reduce((a,b)=>a+b),after:changed.forms.length,
    roads:town.streets.length,sameRoads:town.streets.filter(e=>roadSet.has(e.join())).length,
    ...junctions(town.streets),aligned:regular(town.streets),faces:f.length,eligible:proposals.length,lots:proposals.reduce((v,p)=>v+p.lots.length,0)}
  stats.push(row)
  if(seed===1847) {
    const plate={...town,retained,stats:row}
    if(town.i===8) {
      const block=proposals.find(p=>Math.round(p.points[0][0])===-312&&Math.round(p.points[0][1])===-47)
      assert(block&&block.lots.every(l=>area(l.roof)>45))
      block.green=area(block.court)
      block.renew=block.lots.findIndex(l=>l.merged)
      assert(block.renew>=0)
      const r=block.lots[block.renew]
      assert(r.edge===block.lots[block.renew+1].edge)
      const inside=(p,q)=>p.every(([x,y],i)=>{const [u,v]=p[(i+1)%p.length];return (u-x)*(q[1]-y)-(v-y)*(q[0]-x)>=-1e-6})
      // This is a local replacement. Its roof stays on the two
      // adjacent grants and the shared court remains empty.
      const neighbor=block.lots[block.renew+1]
      assert(r.merged.every(p=>inside(r.poly,p)||inside(neighbor.poly,p)))
      assert(block.lots.every(l=>l.roof.every(q=>inside(l.poly,q))))
      block.existing=town.forms.filter(q=>inside(block.points,q))
      block.centre=block.points.reduce((v,p)=>v.map((x,i)=>x+p[i]/4),[0,0])
      plate.block=block
      console.log('Reedbank',block.points,block.area,block.green,block.lots.length,block.renew,r.id,r.width,block.lots[block.renew+1].width,block.existing.length)
    }
    atlas.push(plate)
  }
 }
}
const totals=seeds.concat('all').map(seed=>{
 const rows=stats.filter(r=>seed==='all'||seed===r.seed)
 return Object.fromEntries(['seed','volume','match','after','roads','sameRoads','faces','eligible','lots'].map(k=>[k,k==='seed'?seed:rows.reduce((a,r)=>a+r[k],0)]))
})
console.log(portStats);console.table(totals)
fs.writeFileSync(join(dir,'metrics.json'),JSON.stringify({portStats,totals,stats},null,2))
const fits=JSON.parse(fs.readFileSync(join(dir,'fit.json')))
const goals=JSON.parse(fs.readFileSync(join(here,'Targets.json')))
assert(fits.length===goals.length)
const calibrations=fits.map(({startMap,...f},i)=>{
 const g=goals[i]
 assert(f.name===g.name&&f.basis===g.basis)
 assert.deepEqual(startMap,atlas.find(t=>t.name===f.template).streets)
 assert(f.steps.every((v,j)=>!j||v<f.steps[j-1]))
 return {...f,...g}
})
const results=calibrations.map(({fitMap,...r})=>r)
const reportRows=['# Calibration results','','Five training seeds and three evaluation seeds per target. Lower scores indicate a closer fit on the selected street metrics. The change is a relative drop in error. The comparison does not measure visual realism.','', 'Primary references use the published network where available. New York uses all five boroughs. The additional Manhattan run and ten extra U.S. center samples are excluded from the primary rollup.','', 'City | Reference | Generator | Start | Tuned | Drop | Four-way tuned / target | Fallbacks','---|---|---|---:|---:|---:|---:|---:']
const percent=n=>(100*n).toFixed(1)+'%'
for(const r of results){
 const title=r.name==='New York'&&r.basis==='OSM sample'?'Lower Manhattan center':r.name
 reportRows.push([title,r.basis,r.template,r.baseTest.toFixed(3),r.finalTest.toFixed(3),percent(1-r.finalTest/r.baseTest),percent(r.after[4])+' / '+percent(r.target[4]),r.fallbacks].join(' | '))
}
const primary=results.filter(f=>f.name!=='Manhattan'&&(f.basis!=='OSM sample'||!results.some(q=>q.name===f.name&&q.basis!=='OSM sample')))
assert.equal(primary.length,28)
function total(list,k){return list.reduce((a,t)=>a+t[k],0)}
for(const list of [primary,results.filter(t=>t.basis==='OSM sample'),results]){
 const diff=list.map(t=>1-t.finalTest/t.baseTest).sort((a,b)=>a-b)
 console.log('FIT',list.length, 'mean initial',total(list,'baseTest')/list.length,'mean final',total(list,'finalTest')/list.length,'median reduction',percent((diff[Math.floor(diff.length/2)]+diff[Math.floor((diff.length-1)/2)])/2),'improved',diff.filter(d=>d>0).length,'fallbacks',total(list,'fallbacks'),'trials',total(list,'trials'))
}
reportRows.push('','[Method and caveats](README.md) · [Fieldbook](Estuary-Fieldbook.html) · [Boeing’s published targets](https://arxiv.org/pdf/1808.00600#page=7) · [U.S. municipal data](https://github.com/gboeing/street-network-analysis/tree/1373d4e612fa4f9cc65be7e2eb057e4c733acf78/cities-usa) · [© OpenStreetMap contributors](https://www.openstreetmap.org/copyright) via [Overpass](https://overpass-api.de/).','')
fs.writeFileSync(join(dir,'Results.md'),reportRows.join('\n'))
fs.writeFileSync(join(dir,'Parameters.json'),JSON.stringify(results,null,2)+'\n')

const json=JSON.stringify({harbour,atlas,portStats,totals,calibrations},(k,v)=>typeof v==='number'?Math.round(v*10000)/10000:v)
const html=fs.readFileSync(join(here,'Atlas.html'),'utf8').replace('/*PORT*/',()=>source).replace('/*DATA*/',()=>json)
fs.writeFileSync(join(dir,'Estuary-Fieldbook.html'),html)
