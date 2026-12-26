// Six seconds between control points. For the low pass, x is measured from
// the live river centreline, leaving clearance to both bridge pylons.
// [east offset, altitude, south, bearing, down tilt, field of view]
const keys=[
  [1030,3180,2350,-26,48,50],
  [810,1580,1860,-25,36,48],
  [550,754,1350,-27,26,46],
  [295,364,905,-30,19,44],
  [138,178,568,-31,13,44],
  [35,87,341,-28,11,48],
  [-14,45,178,-30,10,52],
  [-43,22,67,-39,4,57],
  [-45,18,-47,-62,-3,61],
  [-30,37,-173,-90,-6,62],
  [30,113,-344,-116,5,58],
  [132,240,-530,-130,20,53],
  [303,535,-825,-140,30,49],
  [805,1040,-900,-129,38,49],
  [1530,1780,-296,-99,43,50],
  [1725,2640,710,-65,50,50],
  [1430,3300,1900,-38,52,50]
]
export const flightDuration=keys.length*6
export function flightCamera(plan,seconds){
  const k=(seconds%flightDuration+flightDuration)%flightDuration/6
  const j=Math.floor(k),t=k-j
  const at=i=>keys[(i+keys.length)%keys.length]
  const [x,y,z,az,tilt,fov]=at(j).map((b,i)=>{
    const a=at(j-1)[i],c=at(j+1)[i],d=at(j+2)[i]
    return b+.5*t*(c-a+t*(2*a-5*b+4*c-d+t*(3*b-a-3*c+d)))
  })
  return {eye:[plan.center(z)+x,y,z],az:az*Math.PI/180,tilt:tilt*Math.PI/180,fov}
}

// Start a clearance inspection when the tug is twelve seconds from the span.
// The tug's first leg is monotonic. Solve against its actual route for this seed.
export function channel(p,fleet){
  const z=p.zOf.get(2),x=p.center(z)
  let lo=0,hi=130
  for(let j=0;j<26;j++){
    const t=(lo+hi)/2
    if(fleet.sample(t)[3].z<z)lo=t
    else hi=t
  }
  return {time:hi,pose:{name:'Channel',eye:[x+63,8.2,z+68],az:-.685,tilt:-.064,fov:48}}
}
