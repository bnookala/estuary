import {mix,dice,clamp} from './plan.mjs'

// The workshop exports boat coordinates in metres. Length and beam are also
// used for camera stand-off, wakes and conservative clearance checks.
export const vessels={
  liner:    {label:'Cruise ship',length:238,beam:36,paint:0xb13e27},
  coaster:  {label:'Container ship',length:129,beam:22.1,paint:0xe77c31},
  ferry:    {label:'Passenger ferry',length:37,beam:11.8,paint:0x1a8899},
  tug:      {label:'Harbour tug',length:23.8,beam:9.8,paint:0xb84320},
  sloop:    {label:'Sailing yacht',length:13.5,beam:4,paint:0x207399},
  yacht:    {label:'Motor yacht',length:21,beam:5.82,paint:0xefe8d8},
  runabout: {label:'Runabout',length:8.6,beam:2.9,paint:0x9a3c26},
  skiff:    {label:'Skiff',length:6.4,beam:2.45,paint:0x387473},
  yawl:     {label:'Moored sailboat',length:13.5,beam:4,paint:0x526e76}
}
export const waterLevel=-3.18
const roundTrip=(v)=>((v%1)+1)%1

export function harbour(p){
  const bank=(s,j)=>p.banks.find(b=>b.s===s&&b.j===j)
  const station=j=>p.zOf.get(j)
  // A straight berth follows the overall shoreline. Step it into the water
  // until the entire apron lies outside the innermost point of every block.
  function berth(j0,j1,apron,gap){
    const a=bank(1,j0),b=bank(1,j1),z=(a.z+b.z)/2
    const slope=(b.x-a.x)/(b.z-a.z), yaw=-Math.atan(slope)
    const offset=Math.min(...p.banks.filter(n=>n.s===1&&n.j>=j0&&n.j<=j1)
      .map(n=>n.x-(n.z-z)*slope))-apron
    return {j0,j1,z,yaw,x:offset-gap*Math.hypot(1,slope),edge:t=>offset+(t-z)*slope}
  }
  const freight=berth(3,7,37,13.7),passenger=berth(12,14,56,19.1)
  const z=station(1)*.47, ferryStops=[-1,1].map(s=>({
    x:mix(bank(s,0).x,bank(s,1).x,.47)-s*26,z,s
  }))
  return {freight,passenger,ferryStops}
}

// Reserve the ferry line between two through routes. Together the tug and
// motor yacht traverse all six channels, each on a return circuit.
export function makeFleet(p){
  const {freight,passenger,ferryStops}=harbour(p),z=j=>p.zOf.get(j)
  const cargo=dice(p.seed^1483)
  const freightColors=[0xb24a32,0x3e7481,0xd49c45,0x41617e,0x923e32,0xddd8cd,0x347764]
  const load=[]
  for(let hold=0;hold<6;hold++)for(let row=-3;row<=3;row++){
    const count=1+Math.floor(cargo()*3)
    for(let tier=0;tier<count;tier++)load.push({
      x:row*2.58,y:8.02+tier*2.61,z:27-hold*12.78,c:freightColors[Math.floor(cargo()*freightColors.length)]})
  }
  const periods=[106]
  const loop=(type,low,high,lane,radius,period,phase,paint)=>{
    periods.push(period)
    const length=(high-low)/2
    return seconds=>{
      const t=2*Math.PI*roundTrip(seconds/period+phase)
      const z=low+length+length*Math.sin(t)
      const x=p.center(z)+lane+radius*Math.cos(t)
      const dz=length*Math.cos(t)
      const dx=dz*(p.center(z+.5)-p.center(z-.5))-radius*Math.sin(t)
      return {type,x,z,yaw:Math.atan2(dx,-dz),speed:Math.hypot(dx,dz)*2*Math.PI/period,paint}
    }
  }
  const moving=[
    loop('tug',z(1)+12,z(12)+58,3,13,536,.75),
    loop('sloop',z(7)+45,z(11)-43,66,22,218,.02),
    loop('yacht',z(-12)-8,-44,-7,14,406,.12),
    loop('runabout',z(2)+39,z(7)-43,-43,24,105,.83),
    loop('skiff',z(-2)+33,-45,56,12,144,.12),
    loop('sloop',z(-11)+53,z(-6)-41,45,16,250,.42,0xb04332),
    loop('sloop',z(7)+46,z(11)-42,66,22,218,.52,0xd98a31),
    loop('runabout',z(7)+39,z(11)-41,-89,24,107,.69,0x2c6a99),
    loop('yacht',z(11)+88,z(15)+190,-83,31,339,.51),
    loop('tug',z(11)+70,z(12)-43,88,20,134,.87,0x154755)
  ]
  function sample(seconds){
    // The catamaran has a bridge and ramp at either end. Pause at each slip.
    const cycle=roundTrip(seconds/106),f=cycle<.5?1:-1
    const u=clamp((cycle%0.5)*106/43,0,1)
    const from=ferryStops[0].x+19.4,to=ferryStops[1].x-19.4
    const x=mix(from,to,f===1?u*u*(3-2*u):1-u*u*(3-2*u))
    return [
      {type:'liner',x:passenger.x,z:passenger.z,yaw:passenger.yaw,speed:0},
      {type:'coaster',x:freight.x,z:freight.z,yaw:freight.yaw,speed:0},
      {type:'ferry',x,z:ferryStops[0].z,yaw:Math.PI*.5,speed:6*u*(1-u)*(to-from)/43,direction:f},
      ...moving.map(fn=>fn(seconds))
    ]
  }
  function moor(emit){
    for(const {type,x,z,yaw} of sample(0).slice(0,2)){
      emit(type,x,waterLevel,z,1,1,1,vessels[type].paint,0,0,yaw)
      if(type==='coaster'){
        const c=Math.cos(yaw),s=Math.sin(yaw)
        for(const k of load)emit('container',x+c*k.x-s*k.z,waterLevel+k.y,z+s*k.x+c*k.z,
          11.92,2.59,2.46,k.c,0,1,yaw+Math.PI/2)
      }
    }
  }
  function draw(seconds,eye,emit){
    for(const v of sample(seconds).slice(2)){
      const {x,z,type,yaw,speed}=v
      const {beam,length,paint}=vessels[type]
      const dist=Math.hypot(eye[0]-x,eye[1],eye[2]-z)
      if(dist>Math.max(1550,135*length))continue
      const bob=speed?Math.min(.11,1/beam)*Math.sin(seconds*1.56+length):0
      emit(type,x,waterLevel+bob,z,1,1,1,v.paint||paint,yaw)
      if(speed>.12&&dist<2200){
        const a=yaw+(v.direction===-1?Math.PI:0)
        const d=Math.min(length*2.54,speed*6.2),offset=length*.44+d/2
        emit('foam',x-Math.sin(a)*offset,waterLevel+.047,z+Math.cos(a)*offset,
          beam+d*.68,1,d,0xd1ebeb,a,26,Math.min(1,speed/4.5))
      }
    }
  }
  return {sample,draw,load,moor,periods}
}
