// Research subset. Work in metres. Only simple strictly convex, single-ring
// ground faces whose curb edges all survive are eligible for this experiment.
import assert from 'node:assert/strict'
export const area=p=>p.reduce((s,[x,y],i)=>s+(x*p[(i+1)%p.length][1]-y*p[(i+1)%p.length][0])/2,0)
const dot=([x,y],[a,b])=>x*a+y*b, sub=([a,b],[x,y])=>[a-x,b-y]
const size=v=>Math.hypot(...v)
function clip(p,f) { // f >= 0
  const result=[]
  for(let i=0;i<p.length;i++) {
    const a=p[i], b=p[(i+1)%p.length],u=f(a),v=f(b)
    if(u>=0) result.push(a)
    if(u*v<0)result.push(a.map((x,k)=>x+(b[k]-x)*u/(u-v)))
  }
  return result.filter((a,i)=>size(sub(a,result[(i+1)%result.length]))>1e-7)
}
function sides(p){
  return p.map((a,i)=>{
    const b=p[(i+1)%p.length],l=size(sub(b,a)), [u,v]=sub(b,a).map(x=>x/l)
    return {a,b,d:q=>dot([-v,u],sub(q,a)),t:q=>dot([u,v],sub(q,a)),l}
  })
}
function inset(p,w){
  return sides(p).reduce((q,s)=>clip(q,x=>s.d(x)-w),p)
}
// Walk the face on the left of each directed segment in numerical x,z.
export function faces(streets){
  const graph=new Map(),darts=[]
  function insert(a,b,w,tier) {
    const e={a,b,w,tier,theta:Math.atan2(b[1]-a[1],b[0]-a[0])}
    if(!graph.has(a.join())) graph.set(a.join(),[])
    graph.get(a.join()).push(e)
    darts.push(e)
    return e
  }
  for(const [x,z,u,v,w,t] of streets) {
    const a=[x,z],b=[u,v],f=insert(a,b,w,t),r=insert(b,a,w,t)
    f.rev=r;r.rev=f
  }
  for(const list of graph.values())list.sort((a,b)=>a.theta-b.theta)
  const result=[]
  for(const start of darts) {
    if(start.used)continue
    const face=[]
    let f=start
    do {
      assert(!f.used)
      f.used=true
      face.push(f)
      const out=graph.get(f.b.join())
      f=out[(out.indexOf(f.rev)+out.length-1)%out.length]
    }while(f!==start)
    if(area(face.map(e=>e.a))>1)result.push(face)
  }
  return result
}
// A distance partition on supporting lines. This intentionally does not
// approximate a general straight skeleton for nonconvex blocks.
export function split(face) {
  const points=face.map(e=>e.a),edges=sides(points)
  if(edges.some((e,i)=>points.some((p,j)=>j!==i && j!==(i+1)%points.length && e.d(p)<.05)))return
  const setback=i=>face[i].w/2+(face[i].tier<2?2:9)
  const curb=edges.reduce((p,e,i)=>clip(p,q=>e.d(q)-setback(i)),points)
  if(area(curb)<600)return
  const front=edges.map((e,i)=>({...e,dist:q=>e.d(q)-setback(i),k:i,tier:face[i].tier})).filter(e=>e.tier<2)
  if(!front.length)return
  const court=front.reduce((p,e)=>clip(p,q=>e.dist(q)-28),curb)
  const lots=[]
  for(const e of front) {
    let strip=clip(curb,q=>28-e.dist(q))
    for(const g of front)if(g!==e)strip=clip(strip,q=>g.dist(q)-e.dist(q))
    const edge=strip.filter(q=>Math.abs(e.dist(q))<1e-6).map(e.t)
    const from=Math.min(...edge),to=Math.max(...edge)
    if(to-from<10)return
    const n=Math.max(1,Math.floor((to-from-20)/(e.tier?11:14)))
    const widths=Array.from({length:n},(_,i)=>1+.36*(.5+.5*Math.cos(e.a[0]+i*14.2)))
    const reserved=n<2?0:10
    const extra=(to-from-10*n-2*reserved)/widths.reduce((a,b)=>a+b,0)
    const span=i=>10+extra*widths[i]+(i===0||i===n-1?reserved:0)
    let lo=from
    for(let i=0;i<n;i++){
      const hi=i===n-1?to:lo+span(i)
      let poly=strip
      if(i>0)poly=clip(poly,q=>e.t(q)-lo)
      if(i<n-1)poly=clip(poly,q=>hi-e.t(q))
      const frontage=poly.filter(q=>Math.abs(e.dist(q))<1e-6).sort((a,b)=>e.t(a)-e.t(b))
      if(area(poly)<60||frontage.length<2)return
      assert(Math.abs(e.t(frontage.at(-1))-e.t(frontage[0])-(hi-lo))<1e-5 && hi-lo>=9.99999)
      // A narrowing corner can make a needle-shaped building. Keep the
      // plot but stop its roof short of the narrow end.
      const building=(p,d)=>{
        const pad=inset(p,1.25)
        const limit=Math.min(d, .66*Math.max(...pad.map(e.dist)))
        return clip(pad,q=>limit-e.dist(q))
      }
      const roof=building(poly,14+(i*7+e.k)%8)
      const lot={id:e.k+'-'+i,edge:e.k,order:i,tier:e.tier,width:hi-lo,poly,roof,door:[frontage[0],frontage.at(-1)]}
      if(i===1&&n>=4&&e.tier===1) {
        const next=hi+span(i+1)
        lot.merged=building(clip(clip(strip,q=>e.t(q)-lo),q=>next-e.t(q)),23)
      }
      lots.push(lot)
      lo=hi
    }
  }
  const total=lots.reduce((s,l)=>s+area(l.poly),area(court))
  assert(Math.abs(total-area(curb))<.001)
  // Independent pairwise convex intersections, allowing common boundaries.
  for(let i=0;i<lots.length;i++) {
    const bounds=sides(lots[i].poly)
    for(const l of lots.slice(i+1))assert(Math.abs(area(bounds.reduce((p,b)=>clip(p,b.d),l.poly)))<.001)
  }
  return {points,curb,court,lots,area:area(curb),roads:face.map(e=>[...e.a,...e.b,e.w,e.tier])}
}
