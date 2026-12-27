import {crossings} from '../src/crossings.mjs'
import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {plan} from '../src/plan.mjs'
import {harbour, makeFleet, vessels} from '../src/marine.mjs'

test('maritime kit uses metres, waterline origins and consistent clearance envelopes',()=>{
  const kit=JSON.parse(readFileSync(new URL('../art/parts.json',import.meta.url)))
  for(const [type,{length,beam}] of Object.entries(vessels)){
    const data=kit[type]
    assert.ok(data.length>100)
    const bounds=[0,1,2].map(j=>data.filter((_,k)=>k%7===j))
    assert.ok(Math.min(...bounds[1])<0&&Math.max(...bounds[1])>0)
    assert.ok(Math.max(...bounds[2].map(Math.abs))<=length/2+.4,type)
    assert.ok(Math.max(...bounds[0].map(Math.abs))<=beam/2+.02,type)
  }
})
test('a two-ended ferry pauses at both ramps and the cargo load is stable per seed',()=>{
  const p=plan(1847), f=makeFleet(p), ferry=t=>f.sample(t)[2]
  const {ferryStops:[west,east]}=harbour(p)
  assert.equal(ferry(46).speed,0)
  assert.equal(ferry(99).speed,0)
  assert.ok(Math.abs(east.x-ferry(46).x-19.4)<.001)
  assert.ok(Math.abs(ferry(99).x-west.x-19.4)<.001)
  assert.deepEqual(f.load,makeFleet(plan(1847)).load)
  assert.notDeepEqual(f.load,makeFleet(plan(23)).load)
  assert.deepEqual(f.sample(95.5),makeFleet(p).sample(95.5))
})
// Project rotated rectangles onto the cross-ship and fore-aft axes of both
// vessels. Length includes a small tolerance for the outboard and fittings.
function envelope(v){
  const {length,beam}=vessels[v.type],c=Math.cos(v.yaw),s=Math.sin(v.yaw)
  return {...v,c,s,w:beam/2+.03,d:length/2+.4}
}
function separate(a,b){
  const dx=b.x-a.x,dz=b.z-a.z,cos=Math.abs(a.c*b.c+a.s*b.s),sin=Math.abs(a.s*b.c-a.c*b.s)
  return Math.abs(dx*a.c+dz*a.s)>a.w+b.w*cos+b.d*sin ||
    Math.abs(dz*a.c-dx*a.s)>a.d+b.d*cos+b.w*sin
}
test('sampled hulls clear one another, banks, marina piers, quays and bridges in 50 worlds',()=>{
  const kit=JSON.parse(readFileSync(new URL('../art/parts.json',import.meta.url)))
  const heights=Object.fromEntries(Object.keys(vessels).map(k=>[k,Math.max(...kit[k].filter((_,i)=>i%7===1))]))
  for(const seed of [1847,4294967295,...Array.from({length:48},(_,j)=>943*(j+1))]){
    const p=plan(seed), f=makeFleet(p),{freight,passenger}=harbour(p)
    const spans=crossings(p),passed=new Set()
    const banks=[-1,1].map(s=>p.banks.filter(n=>n.s===s))
    for(const line of banks){
      const z=16*185,s=line[0].s
      line.push({x:p.center(z)+s*(p.width(z)+.48*(z-2580)),z,s,j:16})
    }
    for(let t=0;t<480;t+=2){
      const ships=f.sample(t).map(envelope)
      for(let n=0;n<ships.length;n++){
        const v=ships[n]
        for(let i=0;i<n;i++){
          if(!separate(v,ships[i])&&!separate(ships[i],v))assert.fail([seed,t,v.type,ships[i].type].join(' '))
        }
        for(const s of spans)if(Math.abs(v.z-s.z)<v.d+13){
          assert.ok(s.deck-s.thick+3.18>heights[v.type]+.12+2)
          assert.ok(Math.abs(v.x-s.mid)+Math.abs(v.c)*v.w+Math.abs(v.s)*v.d<s.opening-5,[seed,v.type,s.j,t].join(' '))
          if(Math.abs(v.z-s.z)<10)passed.add(s.j)
        }
        for(const a of [-v.w,v.w])for(const b of [-v.d,v.d]){
          const x=v.x+a*v.c-b*v.s,z=v.z+a*v.s+b*v.c
          for(const line of banks){
            const k=line.findIndex(q=>q.z>z)
            const u=line[k-1],r=line[k]
            let edge=u.x+(r.x-u.x)*(z-u.z)/(r.z-u.z)
            if(u.s<0&&[-4,-1,3,4].includes(u.j))edge+=38
            if(u.s>0)for(const dock of [freight,passenger]){
              if(u.j>=dock.j0&&u.j<dock.j1)edge=dock.edge(z)
            }
            if(u.s*(edge-x)<.61)assert.fail([seed,t,v.type,'bank',u.j].join(' '))
          }
        }
      }
    }
    assert.equal(passed.size,6)
    for(const span of spans){
      assert.equal(span.height(span.from.x),.169)
      assert.equal(span.height(span.to.x),.169)
      assert.ok(span.deck-span.thick+3.18>(span.shipping?heights.liner:heights.sloop)+3)
    }
  }
})

test('port approaches gain blocks where required without lowering the shipping deck',()=>{
  let extensions=0
  for(let seed=0;seed<100;seed++){
    for(const s of crossings(plan(seed))){
      assert.ok(s.deck-.169<=(s.left-s.from.x)*.07)
      assert.ok(s.deck-.169<=(s.to.x-s.right)*.07)
      assert.equal(s.height(s.mid),s.deck)
      if(s.shipping&&(s.from.i>6||s.to.i>6))extensions++
    }
  }
  assert.ok(extensions>0)
})
