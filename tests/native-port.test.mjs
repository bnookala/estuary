import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {plan} from '../src/plan.mjs'
import {crossings,roadGrade} from '../src/crossings.mjs'

test('native port preserves both quays, the order of inland streets and all six graded approaches',()=>{
  for(const seed of [1847,31,46544,2026,4294967295]){
    const p=plan(seed,true)
    for(const b of p.blocks){
      const [a,c,d,e]=b.corners
      assert.ok(c.x>a.x+35 && d.x>e.x+35)
    }
    for(const {s,j,z,x} of p.banks){
      const quay=p.nodes.get([s,0,j].join('/'))
      assert.equal(quay.z,z)
      assert.equal(quay.x,x+s*34)
    }
    const spans=crossings(p)
    assert.equal(spans.length,6)
    for(const {from,to,left,right,deck} of spans){
      assert.ok((deck-.169)/(left-from.x)<=roadGrade)
      assert.ok((deck-.169)/(to.x-right)<=roadGrade)
    }
  }
})

test('port asset carries ordinary street faces and reserves the Exchange',()=>{
  const file=readFileSync('Native/Assets/Port.esk')
  const {development:d,seed}=JSON.parse(file.subarray(8,file.readUInt32LE(4)+8))
  const p=plan(seed,true)
  assert.equal(d.version,1)
  assert.equal(d.seed,seed)
  assert.equal(d.roads.length,p.edges.size)
  assert.equal(d.blocks.length,p.blocks.filter(b=>b.parcels.length && b.id!=='-1/1/-2').length)
  assert.equal(d.hubs.length,6)
  assert.equal(d.roads.filter(e=>e.kind==='bridge').length,6)
  for(const b of d.blocks)assert.ok(b.roads.every(i=>d.roads[i] && d.roads[i].kind!=='bridge'))
})
