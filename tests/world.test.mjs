import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {plan} from '../src/plan.mjs'
import {buildWorld,ranges} from '../src/world.mjs'
import {makeTraffic} from '../src/motion.mjs'
import {encodeBuildings,routeData} from '../src/pack.mjs'

const seeds=[1847,2026,46544,4294967295,...Array.from({length:45},(_,i)=>i*763+1)]
const world=buildWorld()
function validateNetwork(p){
  const seen=new Set(),q=[p.nodes.values().next().value]
  while(q.length){
    const n=q.pop()
    if(seen.has(n.id))continue
    seen.add(n.id)
    assert.ok(n.links.length>=2,'dead end at '+n.id)
    assert.equal(new Set(n.links).size,n.links.length)
    for(const id of n.links){
      const to=p.nodes.get(id)
      assert.ok(to.links.includes(n.id))
      q.push(to)
    }
  }
  assert.equal(seen.size,p.nodes.size)
  const occupied=new Set(p.blocks.map(b=>b.id)),villages=new Set(p.villages.map(v=>v.node.id.split('/').slice(1,3).join('/')))
  for(const e of p.edges.values()){
    assert.ok(Math.hypot(e.a.x-e.b.x,e.a.z-e.b.z)>1)
    if(e.kind==='bridge'){
      assert.ok(e.a.s!==e.b.s&&e.a.z===e.b.z&&e.a.i===0&&e.b.i===0)
    }else{
      assert.equal(e.a.s,e.b.s)
      assert.ok(e.blocks.some(id=>occupied.has(id))||villages.has(e.village))
      for(const n of [e.a,e.b])assert.ok((n.x-p.center(n.z))*n.s>p.width(n.z)+e.w/2)
    }
  }
  for(const block of p.blocks){
    for(const lot of block.parcels){
      assert.ok(block.roads.some(e=>e.a.z===lot.streetZ&&e.b.z===lot.streetZ&&
        Math.min(e.a.x,e.b.x)<=lot.x&&Math.max(e.a.x,e.b.x)>=lot.x),'missing frontage at '+lot.id)
      assert.ok(lot.dir*(lot.streetZ-lot.z)>lot.d/2)
    }
  }
}
// Intersect street centreline with the building footprint expanded by the
// pavement half-width. This is conservative at corners. Index by northing.
function checkClearance(p){
  const bins=new Map()
  for(const edge of p.edges.values()){
    const {a,b,w}=edge
    for(let row=Math.floor((Math.min(a.z,b.z)-w/2)/100);row<=Math.floor((Math.max(a.z,b.z)+w/2)/100);row++){
      if(!bins.has(row))bins.set(row,[])
      bins.get(row).push(edge)
    }
  }
  for(const {x,z,w,d,id} of p.buildings){
    for(let row=Math.floor((z-d/2)/100);row<=Math.floor((z+d/2)/100);row++){
      for(const e of bins.get(row)||[]){
        const {a,b}=e
        const x0=x-(w+e.w)*.5,x1=x+(w+e.w)*.5
        if(Math.max(a.x,b.x)<x0||Math.min(a.x,b.x)>x1)continue
        const z0=z-(d+e.w)*.5,z1=z+(d+e.w)*.5
        if(Math.max(a.z,b.z)<z0||Math.min(a.z,b.z)>z1)continue
        let from=0,to=1
        for(const [lo,hi,u,v] of [[x0,x1,a.x,b.x],[z0,z1,a.z,b.z]]){
          if(u===v)continue
          const l=(lo-u)/(v-u),h=(hi-u)/(v-u)
          from=Math.max(from,Math.min(l,h));to=Math.min(to,Math.max(l,h))
        }
        assert.ok(from>to,'pavement overlap '+[p.seed,id,e.id,x,z,w,d].join(' '))
      }
    }
  }
}
test('connected roads and frontage, including both banks and rural loops',()=>{
  for(const seed of seeds)validateNetwork(plan(seed))
})
test('buildings clear the street network, parts have positive finite dimensions',()=>{
  for(const seed of seeds){
    const {p,parts}=buildWorld(seed)
    checkClearance(p)
    for(const a of parts){
      if(!Number.isFinite(a.x+a.y+a.z+a.w+a.d+a.h+a.a+a.l+a.r+a.slope)||Math.min(a.w,a.d,a.h)<=0)
        assert.fail(seed+' '+JSON.stringify(a))
    }
  }
})
test('reproducible parcels, routes and building bytes',()=>{
  const {p}=world,other=buildWorld(1847)
  assert.deepEqual(encodeBuildings(other.p),encodeBuildings(p))
  assert.deepEqual(routeData(p),routeData(other.p))
  assert.notDeepEqual(routeData(p).nodes,routeData(plan(2026)).nodes)
  const data=routeData(p)
  assert.ok(data.blocks.every(row=>row[2].every(i=>Number.isInteger(i))))
  assert.deepEqual(readFileSync(new URL('../exchange/1847/ESTY.wsb',import.meta.url)),encodeBuildings(p))
})
test('kit triangles and additive levels of detail',()=>{
  const kit=JSON.parse(readFileSync(new URL('../art/parts.json',import.meta.url)))
  for(const [name,v] of Object.entries(kit)){
    assert.equal(v.length%21,0,name)
    assert.ok(v.every(Number.isFinite))
  }
  const parts=world.parts
  assert.ok(parts.every(a=>kit[a.mesh]&&ranges[a.level]))
  const visible=h=>parts.filter(a=>Math.hypot(a.x,a.z,Math.max(0,h-a.y-a.h))<=ranges[a.level])
  const values=[5900,1200,360,30].map(h=>visible(h).length)
  assert.ok(values.every((v,i)=>i===0||v>values[i-1]))
})
test('traffic seeks repeatably without replay',()=>{
  const run=makeTraffic(world.p)
  function sample(time){
    const out=[]
    run(time,[0,80,0],(...a)=>out.push(a))
    return out
  }
  const a=sample(76),b=sample(712)
  assert.notDeepEqual(a,b)
  assert.deepEqual(a,sample(76))
  assert.equal(a.filter(x=>x[0]==='railcar').length,20)
  assert.ok(a.every(x=>x.slice(1).every(Number.isFinite)))
})
test('WSB1 header, northing, elevations, ring order, triangle and successor bounds',()=>{
  const buf=encodeBuildings(world.p)
  assert.equal(buf.toString('ascii',0,8),'WSB1ESTY')
  assert.equal(buf.readUInt32LE(12)*4,buf.length)
  const n=buf.readUInt32LE(8)
  assert.equal(n*48+16,buf.length)
  let offset=16
  for(const b of world.p.buildings){
    let top=0
    for(const slab of b.volumes||[b]){
      assert.ok(Math.abs(buf.readInt16LE(offset)/2-b.x)<=.25)
      assert.ok(Math.abs(buf.readInt16LE(offset+2)/2+b.z)<=.25)
      assert.equal(buf.readUInt16LE(offset+8),top)
      assert.ok((top=buf.readUInt16LE(offset+10))>0)
      assert.deepEqual([...buf.subarray(offset+12,offset+14)],[4,2])
      for(let j=0;j<4;j++)assert.equal(buf[offset+32+j*4],(j+1)%4)
      for(const i of buf.subarray(offset+32,offset+48))assert.ok(i<4)
      offset+=48
    }
  }
  assert.equal(offset,buf.length)
})

import {flightCamera,flightDuration} from '../src/flight.mjs'
test('the approach loops and clears the bridge towers and buildings',()=>{
  for(const seed of seeds){
    const p=plan(seed)
    assert.deepEqual(flightCamera(p,0),flightCamera(p,flightDuration))
    for(let t=0;t<flightDuration;t+=.25){
      const {eye:[x,y,z]}=flightCamera(p,t)
      if(y<62)assert.ok(Math.abs(x-p.center(z))<p.width(z)*.52)
      if(y<280)for(const b of p.buildings){
        if(Math.abs(x-b.x)<b.w*.5+1&&Math.abs(z-b.z)<b.d*.5+1)
          assert.ok(y>b.h+9,'camera at '+seed+' / '+t+'s intersects '+b.id)
      }
    }
  }
})

test('port retains narrow market plots among later assemblies on both banks',()=>{
  const p=plan(1847)
  const lots=period=>p.buildings.filter(b=>b.period===period)
  const average=period=>lots(period).reduce((n,b)=>n+b.lot,0)/lots(period).length
  assert.ok(average('founding')<average('expansion'))
  assert.ok(average('expansion')<average('outskirts'))
  assert.ok(average('renewal')>average('outskirts'))
  for(const s of [-1,1]){
    for(const period of ['founding','renewal','outskirts']){
      assert.ok(lots(period).some(b=>b.x*s>0))
    }
    assert.ok(p.blocks.some(b=>b.s===s && new Set(b.parcels.map(h=>h.period)).size>1))
  }
})
