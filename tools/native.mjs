// Export the port, workshop meshes and motion references. Swift grows the
// rest of the world at runtime. All data offsets
// are relative to the first 256-byte boundary after the UTF-8 directory.
import {readFileSync,mkdirSync,openSync,writeSync,closeSync} from 'node:fs'
import {resolve,dirname} from 'node:path'
import {buildWorld} from '../src/world.mjs'
import {overlook} from '../src/planet.mjs'
import {stops,groundField} from '../src/land.mjs'
import {makeFleet,waterLevel,vessels} from '../src/marine.mjs'
import {channel,flightCamera,flightDuration} from '../src/flight.mjs'
import {crossings} from '../src/crossings.mjs'
const seed=Number(process.argv[2]||1847)
if(!Number.isInteger(seed)||seed<1||seed>4294967295)throw Error('Expected positive 32-bit seed')
const file=resolve(process.argv[3]||'Native/Assets/Port.esk')
const {parts,p}=buildWorld(seed,true)
const field=groundField(p)
const world={land:{ground:(x,z)=>field(x,z)[0]}}
const fleet=makeFleet(p),span=channel(p,fleet)
const kit=JSON.parse(readFileSync(new URL('../art/parts.json',import.meta.url)))
const dir={version:1,seed,phase:p.phase,meshes:{},draws:[],tracks:[]}
// A block owns its split boundary streets. Swift recovers the bounded
// face from the same graph used for walking, including bridge approaches.
const roads=[...p.edges.values()]
const index=new Map(roads.map((r,i)=>[r,i]))
dir.development={
  version:1, seed, hubs:p.centres.map(([x,z])=>[x,z]),
  roads:roads.map(({a,b,kind})=>({a:[a.x,a.z],b:[b.x,b.z],kind})),
  blocks:p.blocks.filter(b=>b.replan).map(b=>({
    roads:b.roads.map(r=>index.get(r)),zone:b.zone,period:b.period,power:b.power
  }))
}
dir.gates=[[-1,-6],[-1,14],[1,-7]].map(([s,j])=>{
  const q=[...p.nodes.values()].filter(n=>n.s===s&&n.j===j).sort((a,b)=>b.i-a.i)[0]
  return [q.x,q.z]
})
let size=0
const payload=[]
function put(values){
  const bytes=Buffer.from(values.buffer,values.byteOffset,values.byteLength)
  const offset=size
  const padding=(256-bytes.length%256)%256
  size+=bytes.length+padding
  payload.push(bytes,Buffer.alloc(padding))
  return offset
}
const pack=(x,y,z,a,w,h,d,m,c,q=0,l=0,r=0,slope=0)=>[
  x,y,z,a,w,h,d,m,(c>>16)/255,((c>>8)&255)/255,(c&255)/255,q,l,r,slope,0
]
dir.land=put(Float32Array.from(pack(0,0,0,0,1,1,1,27,0)))
for(const [name,data] of Object.entries(kit))dir.meshes[name]={offset:put(Float32Array.from(data)),count:data.length/7}
const groups=new Map()
for(const v of parts){
  const x=1024*(Math.floor(v.x/1024)+.5),z=1024*(Math.floor(v.z/1024)+.5)
  const global=v.m===10
  const key=[v.mesh,v.level,x,z,global].join('.')
  if(!groups.has(key))groups.set(key,{x,z,global,mesh:v.mesh,level:v.level,instances:[]})
  groups.get(key).instances.push(...pack(v.x,v.y,v.z,v.a,v.w,v.h,v.d,v.m,v.c,v.q,v.l,v.r,v.slope))
}
for(const group of groups.values()){
  const {instances,...fields}=group
  dir.draws.push({...fields,offset:put(Float32Array.from(instances)),count:instances.length/16})
}
const cameraArray=({eye,az,tilt,fov})=>[...eye,az,tilt,fov]
dir.stops=stops.map(s=>({...s,camera:cameraArray(overlook(world,s.i))}))
dir.channel=cameraArray(span.pose)
dir.crossingTime=span.time
function route(duration,sample){
  const n=duration*10
  const values=new Float32Array(n*6)
  for(let i=0;i<n;i++)values.set(cameraArray(sample(i*.1)),6*i)
  return {count:n,offset:put(values)}
}
dir.city=route(flightDuration,t=>flightCamera(p,t))
function track(mesh,period,tint,w,h,d,position){
  const count=Math.ceil(period*4),values=new Float32Array(count*4)
  for(let j=0;j<count;j++)values.set(position(j*period/count),4*j)
  dir.tracks.push({mesh,period,tint,w,h,d,count,offset:put(values)})
}
const periods=fleet.periods
for(const [i,v] of fleet.sample(0).slice(2).entries()){
  track(v.type,periods[i],v.paint||vessels[v.type].paint,1,1,1,t=>{
    const {x,z,yaw}=fleet.sample(t)[i+2]
    return [x,waterLevel,z,yaw]
  })
}
for(const bridge of crossings(p))for(const side of [-1,1])for(let i=0;i<8;i++){
  const {from,to,height,z}=bridge
  track(i?'saloon':'coach',150,i%3===0?0xb64b32:0xf5e5cc,i?1.9:2.56,i?1.51:3.17,i?4.5:10.8,t=>{
    const u=(t/150+i/8)%1
    const x=from.x+(side>0?u:1-u)*(to.x-from.x)
    return [x,height(x)+.05,z+side*1.85,side*Math.PI/2]
  })
}
dir.bytes=size
const data=Buffer.from(JSON.stringify(dir))
const header=Buffer.alloc(256*Math.ceil((data.length+8)/256))
header.write('ESK1');header.writeUInt32LE(data.length,4);data.copy(header,8)
mkdirSync(dirname(file),{recursive:true})
const fd=openSync(file,'w')
for(const bytes of [header,...payload]){
  for(let i=0;i<bytes.length;)i+=writeSync(fd,bytes,i,bytes.length-i)
}
closeSync(fd)
console.log(file,header.length+size,'bytes',dir.draws.length,'batches',dir.tracks.length,'motion tracks')
