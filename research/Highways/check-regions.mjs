// Usage: node research/Highways/check-regions.mjs [terrain.json ...]
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import './Planner.js';
import './System.js';
import './Service.js';

const catalogue=new Map([...serviceTypes(),...systemTypes()].map(t=>[t.id,t]));
const layers=['cities','highways','airports','ports','rails','streets','buildings','exits'];
const variants=Object.fromEntries(layers.map(k=>[k,new Set()]));
const geometries=plan=>({
  ...Object.fromEntries(layers.map(k=>[k,plan[k].map(o=>o.strips??o.quay??o.p??o)])),
  taxi:plan.airports.flatMap(a=>a.taxi), gates:plan.airports.flatMap(a=>a.gates),
  piers:plan.airports.flatMap(a=>a.terminals), platforms:plan.platforms, sidings:plan.sidings,
  berths:plan.ports.flatMap(p=>p.berths), yards:plan.ports.flatMap(p=>p.yards),
  access:plan.ports.flatMap(p=>p.roads), feeders:plan.feeders,
});
const sizes={}, shapes={};
// Express each local network in its own coordinate frame. Translation,
// rotation, uniform scale and reflection cannot produce a new result.
// This is a variety alarm, not a proof of absence of templates.
function recordShape(layer,lines) {
  const first=lines.find(([a,b])=>Math.hypot(b[0]-a[0],b[1]-a[1])>1e-6);
  if(!first) return;
  const [[x,y],[x1,y1]]=first, dx=x1-x,dy=y1-y, scale=1000/(dx*dx+dy*dy);
  const frame=sign=>JSON.stringify(lines.map(line=>line.map(([u,v])=>[
    Math.round(((u-x)*dx+(v-y)*dy)*scale),
    Math.round(((v-y)*dx-(u-x)*dy)*scale)*sign,
  ])));
  (shapes[layer]??=new Set()).add([frame(-1),frame(1)].sort()[0]);
}
const chosen=new Set(), competing=new Set();
let fourWay=0,threeWay=0,service=0,checks=0;
function verify(plan) {
  const {W,H,height,highways,terminals,exits,feeders,cities,airports,ports,rails,stations}=plan;
  const idx=([x,y])=>{
    assert(x>=0&&x<W&&y>=0&&y<H,'point outside survey');
    return Math.round(x)+Math.round(y)*W;
  };
  const dry=p=>assert(height[idx(p)]>0,'wet site on seed '+plan.seed);
  // Names, seeds, styling and demand scores cannot count as a new placement.
  for(const [key,coords] of Object.entries(geometries(plan))) if(coords.length) {
    (sizes[key]??=new Set()).add(coords.length);
    variants[key]?.add(JSON.stringify(coords));
  }
  for(const h of cities) dry(h.p);
  recordShape('highways',highways);
  recordShape('rail',[...rails,...plan.platforms,...plan.sidings]);
  recordShape('streets',plan.streets);
  for(const f of [...airports,...ports]) {
    assert(feeders.includes(f.road));
    assert.deepEqual(f.access,f.road[0]);
    assert(cities.some(c=>idx(c.p)===idx(f.road.at(-1))));
    f.road.forEach(dry);
  }
  for(const a of airports) {
    recordShape('airport',[...a.strips,...a.taxi,...a.terminals,a.drive]);
    assert(a.gates.length&&a.taxi.length&&a.terminals.length&&a.strips.length);
    for(const g of a.gates) {
      dry(g);
      assert(a.taxi.some(([p])=>p[0]===g[0]&&p[1]===g[1]),'gate has no taxi access');
    }
    for(const line of [...a.strips,...a.taxi,...a.terminals,a.drive]) line.forEach(dry);
  }
  for(const p of ports) {
    recordShape('port',[p.quay,...p.berths,...p.yards,...p.roads]);
    assert(p.berths.length&&p.yards.length);
    for(const berth of p.berths) for(const q of berth) assert(height[idx(q)]<=0);
    p.quay.forEach(dry);
    assert(p.roads.length>=p.yards.length+2);
    for(const row of [...p.yards,...p.roads]) row.forEach(dry);
  }
  plan.streets.forEach(s=>s.forEach(dry));
  plan.buildings.forEach(b=>dry(b.p));
  const network=new Map();
  for(const [i,line] of highways.entries()) {
    assert.equal(plan.profiles[i].length,line.length);
    line.forEach((p,j)=>{
      const k=idx(p);
      if(height[k]<=0) assert.equal(plan.profiles[i][j],'bridge');
      if(!network.has(k)) network.set(k,new Set());
      if(j) network.get(k).add(idx(line[j-1]));
      if(j+1<line.length) network.get(k).add(idx(line[j+1]));
    });
  }
  for(const [k,links] of network) {
    if(links.size===1) {
      assert(terminals.some(p=>idx(p)===k));
      assert(feeders.some(path=>idx(path[0])===k));
    }
    if(links.size>=3) assert(exits.some(e=>idx(e.p)===k&&e.system&&e.legs===links.size));
  }
  if(network.size) {
    const connected=new Set([network.keys().next().value]);
    for(const i of connected) for(const j of network.get(i)) connected.add(j);
    assert.equal(connected.size,network.size);
  }
  for(const e of exits) {
    dry(e.p);
    assert.equal(network.get(idx(e.p)).size,e.system?e.legs:2);
    if(e.system) {if(e.legs===4) fourWay++; else threeWay++}
    else {service++;assert(feeders.some(line=>line.some(p=>idx(p)===idx(e.p))))}
    assert.equal(e.id,e.bids[0].id);
    assert(e.bids.length>1);
    chosen.add(e.id);
    for(const bid of e.bids) {
      const type=catalogue.get(bid.id);
      assert(type?.complete&&type.legs===e.legs,bid.id);
      competing.add(bid.id);
    }
  }
  stations.forEach(dry);
  for(const line of [...plan.platforms,...plan.sidings]) line.forEach(dry);
  for(const [i,line] of rails.entries()) {
    assert(stations.some(s=>idx(s)===idx(line[0])));
    if(i) assert(rails.slice(0,i).some(r=>r.some(p=>idx(p)===idx(line.at(-1)))));
  }
  checks++;
}
const replays=[0,15,123,262,4294967295];
for(const seed of replays) {
  const a=planRegion(seed);
  assert.deepEqual(a,planRegion(seed));
  for(const layer of Object.values(geometries(planRegion(seed,0)))) assert.equal(layer.length,0);
}
for(let seed=0;seed<96;seed++) verify(planRegion(seed,[.55,.8,1,1.4][seed%4]));
const n=168*112;
const flooded={seed:0,height:Array(n).fill(-1),appeal:Array(n).fill(1),marine:Array(n).fill(1)};
for(const layer of Object.values(geometries(planRegion(0,1,flooded)))) assert.equal(layer.length,0);
assert.throws(()=>planRegion(0,1,{...flooded,appeal:[]}));
assert.throws(()=>planRegion(1,1,flooded));
assert.throws(()=>planRegion(-1));
const response=new Set();
for(const seed of replays) {
  const base=planRegion(seed);
  const changed=planRegion(seed,1,null,25);
  verify(changed);
  const a=geometries(base), b=geometries(changed);
  for(const key of Object.keys(a)) if(a[key].length&&b[key].length&&
    JSON.stringify(a[key])!==JSON.stringify(b[key])) response.add(key);
}
for(const layer of Object.keys(geometries(planRegion(0,0)))) {
  assert(response.has(layer),layer+' did not respond to terrain');
  assert(sizes[layer].size>1,layer+' has a fixed count');
}
for(const file of process.argv.slice(2)) {
  const survey=JSON.parse(readFileSync(file,'utf8'));
  const plan=planRegion(survey.seed,1,survey);
  verify(plan);
  assert.deepEqual(plan,planRegion(survey.seed,1,survey));
  console.log('EstuaryKit',survey.seed, layers.map(k=>k+'='+plan[k].length).join(' '));
}
for(const key of layers) assert(variants[key].size>15,key+' lacks variation');
assert(fourWay&&threeWay&&service);
console.log(checks,'surveys checked. Coordinates changed with both plans populated', [...response]);
for(const key of ['airport','port','rail','streets','highways']) assert(shapes[key].size>15,key+' looks repetitive');
console.log('Distinct normalized shapes',Object.fromEntries(Object.entries(shapes).map(([k,v])=>[k,v.size])));
console.log('Distinct nonzero counts',Object.fromEntries(Object.entries(sizes).map(([k,v])=>[k,v.size])));
console.log('Distinct coordinate sets',Object.fromEntries(layers.map(k=>[k,variants[k].size])));
console.log({threeWay,fourWay,service,competing:competing.size,selected:chosen.size});
