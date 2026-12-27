import {crossings} from './crossings.mjs'
import {makeFleet} from './marine.mjs'
import {dice,mix} from './plan.mjs'
// Fixed closed itineraries, sampled directly at flight time. No accumulated physics state.
export function makeTraffic(plan){
  const rng=dice(plan.seed+93), routes=[]
  function line(points,closed){
    let length=0
    const links=[]
    for(let i=0;i<points.length-(closed?0:1);i++){
      const a=points[i],b=points[(i+1)%points.length]
      const yaw=Math.atan2(b.x-a.x,a.z-b.z)
      const len=Math.hypot(b.x-a.x,b.z-a.z)
      links.push({a,b,yaw,len,start:length,span:a.s!==b.s?spans.find(v=>v.j===a.j):null})
      length+=len
    }
    return {length,links}
  }
  function sample(route,d,lane=0){
    const {a,b,start,len,yaw,span}=route.links.find(l=>l.start+l.len>d)||route.links.at(-1)
    const x=mix(a.x,b.x,(d-start)/len),z=mix(a.z,b.z,(d-start)/len)
    return [x+Math.cos(yaw)*lane,z+Math.sin(yaw)*lane,yaw,span]
  }
  // Pick a random walk then use a shortest path home without retracing the last segment.
  const spans=crossings(plan)
  // The express road is grade-separated over local intersections.
  const nodes=[...plan.nodes.values()].map(n=>({...n,links:n.links.filter(id=>plan.nodes.get(id).s===n.s)}))
  const trafficNodes=new Map(nodes.map(n=>[n.id,n]))
  for(const {from,to} of spans){
    trafficNodes.get(from.id).links.push(to.id)
    trafficNodes.get(to.id).links.push(from.id)
  }
  for(let i=0;i<280;i++){
    const start=nodes[Math.floor(rng()*nodes.length)]
    let prev=null,cur=start,path=[cur],seen=new Set([cur.id])
    for(let k=0;k<8;k++){
      const opts=cur.links.filter(id=>!seen.has(id))
      if(!opts.length)break
      prev=cur;cur=trafficNodes.get(opts[Math.floor(rng()*opts.length)])
      path.push(cur);seen.add(cur.id)
    }
    const queue=[cur],parent=new Map([[cur.id,null]])
    for(let n=0;n<queue.length&&!parent.has(start.id);n++){
      const next=queue[n]
      for(const id of next.links)if(!(next===cur&&id===prev.id)&&!parent.has(id)){
        queue.push(trafficNodes.get(id));parent.set(id,next)
      }
    }
    if(!parent.has(start.id))continue
    const back=[]
    for(let a=parent.get(start.id);a!==cur;a=parent.get(a.id))back.push(a)
    const route=line(path.concat(back.reverse()),true)
    for(let j=0;j<3;j++)routes.push({route,offset:rng()*route.length,speed:7+rng()*7,
      mesh:rng()<.035?'coach':rng()<.22?'van':'saloon',c:[0xd4d5ca,0x4d535a,0x24405f,0xd1b680,0x9f432c,0x9b9b95][Math.floor(rng()*6)]})
  }
  // Cross-river loops return over the next crossing. Follow the inland
  // collector on the bank that has the longer of the two approaches.
  for(let j=0;j<spans.length-1;j++){
    const south=spans[j+1],north=spans[j],loop=[]
    for(const s of [1,-1]){
      const a=s===1?north:south,b=s===1?south:north,i=a.shipping||b.shipping?6:3
      const point=(col,row)=>trafficNodes.get([s,col,row].join('/'))
      const start=(s<0?a.from:a.to).i,end=(s<0?b.from:b.to).i
      for(let k=start;k!==i;k+=Math.sign(i-start))if(point(k,a.j))loop.push(point(k,a.j))
      for(let row=a.j;row!==b.j;row+=s)loop.push(point(i,row))
      loop.push(point(i,b.j))
      for(let k=i;k!==end;){
        k+=Math.sign(end-i)
        if(point(k,b.j))loop.push(point(k,b.j))
      }
    }
    for(const path of [loop,[...loop].reverse()]){
      const route=line(path,true)
      for(let i=0;i<route.length/60;i++)routes.push({route,offset:i*60+12*rng(),speed:13.4,
        mesh:i%18===0?'coach':'saloon',c:[0xf6f2e7,0x243338,0x8a3426,0xe4b142,0x577588][i%5]})
    }
  }
  const people=[]
  for(const s of [-1,1]){
    const bank=plan.banks.filter(n=>n.s===s&&n.j>=-7&&n.j<=(s===1?2:8))
    const path=line(bank,false)
    for(let k=0;k<99;k++)people.push({path,dir:k%2?-1:1,t:rng(),s,speed:1.12+rng()*.55,
      c:[0xb7916c,0x334563,0x953926,0x457473,0x6c4645,0x242932,0xd8cfc1][k%7]})
  }
  const track=line(plan.rail,false), fleet=makeFleet(plan)
  return (seconds,eye,emit)=>{
    if(eye[1]<1550)for(const {route,offset,speed,mesh,c} of routes){
      const [x,z,yaw,span]=sample(route,(offset+seconds*speed)%route.length,1.84)
      if((eye[0]-x)**2+(eye[2]-z)**2>1800**2)continue
      const bus=mesh==='coach'
      const len=bus?10.8:4.47,dx=Math.sin(yaw)*len*.5
      const a=span?span.height(x+dx):.169,b=span?span.height(x-dx):.169
      emit(mesh,x,a+.05,z,bus?2.55:1.91,bus?3.1:mesh==='van'?2.08:1.51,len,bus?0xc97542:c,yaw,0,0,0,0,b-a)
    }
    if(eye[1]<230)for(const {path,t,dir,s,speed,c} of people){
      const pos=(seconds*speed+t*path.length)%path.length
      const [x,z,yaw]=sample(path,dir>0?pos:path.length-pos,-s*(dir>0?3.7:2.75))
      if(Math.hypot(eye[0]-x,eye[2]-z)<260)emit('walker',x,.15,z,.52,1.61+t*.24,.43,c,yaw+(dir>0?0:Math.PI),21,t)
    }
    const span=track.length-198
    for(let k=0;k<4;k++){
      const t=(seconds*16+span*(.47+.5*k))%(2*span)
      for(let j=0;j<5;j++){
        const [x,z,a]=sample(track,55+Math.abs(span-t)+j*20.1)
        emit('railcar',x+(k%2?2.52:-2.52),9,z,3.24,3.86,19.5,k%2?0x216882:0xc55b38,a)
      }
    }
    fleet.draw(seconds,eye,emit)
  }
}
