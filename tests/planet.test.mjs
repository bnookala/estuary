import {test} from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {stops} from '../src/land.mjs'
import {buildPlanet,passage,voyageDuration,legSeconds,overlook} from '../src/planet.mjs'
import {crossings} from '../src/crossings.mjs'
import {makeTraffic} from '../src/motion.mjs'
import {plan} from '../src/plan.mjs'
import {waterLevel,vessels} from '../src/marine.mjs'
const reference=name=>JSON.parse(readFileSync(new URL('../research/'+name+'.json',import.meta.url)))
const {families}=reference('layouts'),{landscapes}=reference('landscapes')
const key=p=>[p.x,p.z].map(x=>x.toFixed(3)).join(',')

test('regional streets form connected networks with dry building sites and reachable crossings',()=>{
  for(const seed of [1847,31,4294967295]){
    const {p,land,regional:r,parts}=buildPlanet(seed)
    assert.deepEqual(new Set(r.towns.map(t=>t.s.geo)),new Set(Object.keys(landscapes)))
    assert.deepEqual(new Set(r.towns.map(t=>t.s.family)),new Set(Object.keys(families)))
    const gates=new Set([...p.nodes.values()].map(key))
    for(const {nodes,s,ferry,buildings} of r.towns){
      assert.ok(families[s.family].geographies.includes(s.geo))
      assert.ok(buildings.length>100)
      for(const lot of buildings){
        const floor=land.ground(lot.x,lot.z)
        assert.ok(floor>waterLevel&&floor<lot.base&&lot.top>lot.base,[seed,s.name,lot.x,lot.z].join(' '))
      }
      const visited=new Set([nodes.keys().next().value])
      const landings=ferry?.map(key)
      for(const id of visited){
        const n=nodes.get(id)
        assert.ok(n&&n.degree>=2,s.name)
        for(const dest of n.links)visited.add(dest)
        if(landings?.includes(id))for(const pier of landings)visited.add(pier)
        gates.add(id)
      }
      assert.equal(visited.size,nodes.size,s.name)
    }
    assert.ok(parts.every(v=>Number.isFinite(v.x+v.y+v.z+v.w+v.h+v.d+v.a+v.slope)&&Math.min(v.w,v.h,v.d)>0))
    for(const path of r.connections){
      assert.ok(gates.has(key(path[0]))&&gates.has(key(path.at(-1))))
      for(let i=1;i<path.length;i++){
        const a=path[i-1],b=path[i]
        for(const t of [0,.25,.5,.75,1]){
          if(land.ground(a.x+(b.x-a.x)*t,a.z+(b.z-a.z)*t)<waterLevel){
            // The outer mesh is lowered under the separately modelled floodplain.
            if(Math.abs(a.x)<3300&&Math.abs(a.z)<2960)continue
            assert.ok(a.y+(b.y-a.y)*t-1.66-waterLevel>=25,[seed,a.x,a.z].join(' '))
          }
        }
      }
    }
    const island=stops.find(s=>s.geo==='islands')
    const {length,beam}=vessels.ferry
    for(let x=-75-length/2;x<=75+length/2;x+=1)for(const z of [-beam/2,0,beam/2]){
      assert.ok(land.ground(island.x+x,island.z+z)<waterLevel-1.5)
    }
  }
})

test('a closed flight passes every city and remains clear of the actual terrain mesh',()=>{
  const world=buildPlanet()
  const point=t=>passage(world,t).eye
  for(const s of stops){
    const [x,y,z]=point(s.i*legSeconds)
    assert.deepEqual([x,z],[s.x,s.z])
    assert.ok(y>s.y)
    assert.ok(overlook(world,s.i).eye.every(Number.isFinite))
  }
  for(let i=0;i<voyageDuration*5;i++){
    const [x,y,z]=point(i/5)
    assert.ok(y-world.land.ground(x,z)>275)
    const [a,b,c]=point((i+1)/5)
    assert.ok(Math.hypot(x-a,y-b,z-c)<170,'camera jump at '+i/5)
  }
  assert.deepEqual(point(voyageDuration),point(0))
})

test('vehicles follow each bridge deck with no water-level shortcut',()=>{
  const p=plan(1847),traffic=makeTraffic(p)
  for(const span of crossings(p)){
    let cars=0
    for(let i=0;i<20;i++)traffic(i,[span.mid,70,span.z],(mesh,x,y,z)=>{
      if(!['saloon','van','coach'].includes(mesh))return
      if(Math.abs(z-span.z)>5||Math.abs(x-span.mid)>span.opening-8)return
      assert.ok(Math.abs(y-span.deck-.05)<.001)
      cars++
    })
    assert.ok(cars>0)
  }
})

test('the preview prices detours and measures grades on actual road and rail segments',()=>{
  const {regional,parts}=buildPlanet(1847)
  for(const path of regional.connections){
    for(let i=1;i<path.length;i++){
      const a=path[i-1],b=path[i]
      assert.ok(Math.abs(b.y-a.y)<=.07*Math.hypot(b.x-a.x,b.z-a.z)+1e-6)
    }
  }
  for(const p of parts.filter(q=>q.mesh==='surface'&&(q.m===5||q.m===7))){
    assert.ok(Math.abs(p.slope)<=p.d*(p.m===7?.03:.07)+1e-6)
  }
})
