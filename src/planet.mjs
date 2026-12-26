import {buildWorld} from './world.mjs'
import {landscape,stops} from './land.mjs'
import {districts} from './districts.mjs'
import {clamp,mix} from './plan.mjs'

export function buildPlanet(seed=1847){
  const world=buildWorld(seed)
  world.land=landscape(world.p)
  world.regional=districts(world.p,world.land,world.parts)
  return world
}

export const legSeconds=28
export const voyageDuration=legSeconds*stops.length
const legAt=i=>stops[((i%stops.length)+stops.length)%stops.length]
// The route is closed in both position and tangent. Equal path time per
// district keeps small towns legible. Slow down over each centre.
function trackAt(leg){
  const index=Math.floor(leg),u=leg-index
  const t=u-.68*Math.sin(2*Math.PI*u)/(2*Math.PI)
  return ['x','z'].map(key=>{
    const [a,b,c,d]=[-1,0,1,2].map(j=>legAt(index+j)[key])
    return b+.5*t*(c-a+t*(2*a-5*b+4*c-d+t*(3*b-a-3*c+d)))
  })
}
export function passage(world,seconds){
  const leg=(seconds%voyageDuration+voyageDuration)%voyageDuration/legSeconds
  const nearest=legAt(Math.round(leg)),[x,z]=trackAt(leg)
  const [ax,az]=trackAt(leg-.006),[bx,bz]=trackAt(leg+.006)
  const heading=Math.atan2(bx-ax,az-bz)
  const crest=Math.sin(Math.PI*leg)**2
  const i=Math.floor(leg),t=leg-i
  const level=s=>s.y+(s.i===0?510:s.geo==='coast'?675:s.geo==='mountains'?840:455)
  let y=mix(level(legAt(i)),level(legAt(i+1)),t*t*(3-2*t))+1470*crest
  // Sample ahead and behind, allowing climb before the terrain reaches us.
  for(let j=-20;j<=20;j++){
    const [a,b]=trackAt(leg+j*.009)
    y=Math.max(y,world.land.ground(a,b)+305-.52*Math.hypot(a-x,b-z))
  }
  return {name:nearest.name,eye:[x,y,z],az:heading,tilt:.54+.26*crest+.035*Math.sin(leg*2*Math.PI),fov:55}
}
export function overlook(world,i){
  const s=stops[i],a=s.bearing*Math.PI/180
  const range=[705,1470,1800,1540,1780,1220,1560,1500,1550,1890,1840,2110,1360][i]
  const h=[298,850,850,970,676,610,683,1080,762,845,790,857,510][i]
  const x=s.x-Math.sin(a)*range,z=s.z+Math.cos(a)*range
  const y=Math.max(s.y+h,world.land.ground(x,z)+230)
  return {name:s.name,eye:[x,y,z],az:a,tilt:Math.atan2(y-s.y-42,range),fov:49}
}
