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
      links.push({a,b,yaw,len,start:length})
      length+=len
    }
    return {length,links}
  }
  function sample(route,d,lane=0){
    const {a,b,start,len,yaw}=route.links.find(l=>l.start+l.len>d)||route.links.at(-1)
    const x=mix(a.x,b.x,(d-start)/len),z=mix(a.z,b.z,(d-start)/len)
    return [x+Math.cos(yaw)*lane,z+Math.sin(yaw)*lane,yaw]
  }
  // Pick a random walk then use a shortest path home without retracing the last segment.
  const nodes=[...plan.nodes.values()]
  for(let i=0;i<280;i++){
    const start=nodes[Math.floor(rng()*nodes.length)]
    let prev=null,cur=start,path=[cur],seen=new Set([cur.id])
    for(let k=0;k<8;k++){
      const opts=cur.links.filter(id=>!seen.has(id))
      if(!opts.length)break
      prev=cur;cur=plan.nodes.get(opts[Math.floor(rng()*opts.length)])
      path.push(cur);seen.add(cur.id)
    }
    const queue=[cur],parent=new Map([[cur.id,null]])
    for(let n=0;n<queue.length&&!parent.has(start.id);n++){
      const next=queue[n]
      for(const id of next.links)if(!(next===cur&&id===prev.id)&&!parent.has(id)){
        queue.push(plan.nodes.get(id));parent.set(id,next)
      }
    }
    if(!parent.has(start.id))continue
    const back=[]
    for(let a=parent.get(start.id);a!==cur;a=parent.get(a.id))back.push(a)
    const route=line(path.concat(back.reverse()),true)
    for(let j=0;j<3;j++)routes.push({route,offset:rng()*route.length,speed:7+rng()*7,
      mesh:rng()<.035?'coach':rng()<.22?'van':'saloon',c:[0xd4d5ca,0x4d535a,0x24405f,0xd1b680,0x9f432c,0x9b9b95][Math.floor(rng()*6)]})
  }
  // Commuter loop around the old market, crossing the river twice.
  for(let j=0;j<plan.bridges.length-1;j++){
    const south=plan.bridges[j+1],north=plan.bridges[j]
    const loop=[]
    for(const s of [1,-1])for(let i=0;i<=south-north;i++)loop.push(plan.nodes.get([s,0,s===1?north+i:south-i].join('/')))
    for(const path of [loop,[...loop].reverse()]){
      const route=line(path,true)
      for(let i=0;i<route.length/36;i++)routes.push({route,offset:i*36+12*rng(),speed:10.4,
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
  const track=line(plan.rail,false)
  return (seconds,eye,emit)=>{
    if(eye[1]<1550)for(const {route,offset,speed,mesh,c} of routes){
      const [x,z,yaw]=sample(route,(offset+seconds*speed)%route.length,1.84)
      if((eye[0]-x)**2+(eye[2]-z)**2>1800**2)continue
      const bus=mesh==='coach'
      emit(mesh,x,.219,z,bus?2.55:1.91,bus?3.1:mesh==='van'?2.08:1.51,bus?10.8:4.47,bus?0xc97542:c,yaw)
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
    for(let k=0;k<7;k++){
      const dir=k%2===0?1:-1,z=dir*((seconds*5+k*490)%3560-1780)
      const x=plan.center(z)-dir*37
      emit('launch',x,-3.51,z,4.9,3.61,14,0x2b5c70,Math.atan2(dir*(plan.center(z+1)-plan.center(z)),-dir))
    }
  }
}
