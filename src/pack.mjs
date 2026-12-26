import {crossings} from './crossings.mjs'
// Window Seat WSB1. Synthetic local origin at river datum, never a real airport key.
// A footprint record carries the CCW outer ring and two roof triangles.
// Each stepped volume starts at the preceding slab's roof.
export function encodeBuildings(plan){
  const records=[]
  for(const b of plan.buildings){
    const layers=b.volumes??[{w:b.w,d:b.d,base:0,top:b.h}]
    for(const layer of layers){
      const cx=Math.round(2*b.x),cn=Math.round(-2*b.z)
      const w=Math.ceil(layer.w*4),d=Math.ceil(layer.d*4)
      const low=Math.round(10*layer.base),top=Math.round(10*layer.top)
      if(![cx,cn,w,d,low,top].every(Number.isFinite)||Math.max(Math.abs(cx),Math.abs(cn))>32767||
        w<1||d<1||Math.max(w,d)>26000||top<=low||low<0||top>8500)throw Error('Invalid volume '+b.id)
      const rec=Buffer.alloc(48)
      rec.writeInt16LE(cx);rec.writeInt16LE(cn,2)
      rec.writeUInt16LE(Math.ceil(2.5*w),4);rec.writeUInt16LE(Math.ceil(2.5*d),6)
      rec.writeUInt16LE(low,8);rec.writeUInt16LE(top,10)
      rec.set([4,2,b.seed&255,layers.length>1?8:0],12)
      ;[-w,-d,w,-d,w,d,-w,d].forEach((value,i)=>rec.writeInt16LE(value,16+i*2))
      rec.set([1,0,1,2,2,0,2,3,3,0,0,0,0,0,0,0],32)
      records.push(rec)
    }
  }
  const header=Buffer.alloc(16)
  header.write('WSB1ESTY')
  header.writeUInt32LE(records.length,8)
  header.writeUInt32LE(4+12*records.length,12)
  const result=Buffer.concat([header,...records])
  if(result.length>16*1024*1024)throw Error('Exceeds Window Seat footprint pack limit')
  return result
}
export function routeData(p){
  const pair=({x,z})=>[Math.round(x*100)/100,Math.round(-z*100)/100]
  const nodes=[...p.nodes.values()],keys=new Map(nodes.map((n,i)=>[n.id,i]))
  const decks=crossings(p)
  const roads=[...p.edges.values()].filter(e=>e.kind!=='bridge').map(r=>[keys.get(r.a.id),keys.get(r.b.id),r.w,r.kind])
  return {
    format:'Estuary-2',seed:p.seed,origin:'fictional local datum',axes:['east_m','north_m'],
    nodes:nodes.map(pair),roadFields:['from','to','width_m','kind'],
    roads:roads.concat(decks.map(s=>[keys.get(s.from.id),keys.get(s.to.id),15,'bridge'])),
    bridgeProfiles:decks.map((s,i)=>({road:roads.length+i,underside_m:s.deck-s.thick,
      centreline_m:[s.from.x,s.left,s.right,s.to.x].map(x=>[x,-s.z,s.height(x)])})),
    rail:p.rail.map(pair),railDeck_m:8.93,
    banks:[-1,1].map(s=>p.banks.filter(n=>n.s===s).map(pair)),water_m:-3.18,
    blocks:p.blocks.map(b=>[b.id,b.zone,b.corners.map(c=>keys.get(c.id))])
  }
}
