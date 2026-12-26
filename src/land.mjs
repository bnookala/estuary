import {mix,clamp} from './plan.mjs'

// The itinerary follows the rain shadow up to the divide, returns on its
// maritime side and follows the coast back to the river. All sites coexist.
export const stops=[
  // Name, terrain profile, district grammar, east, south, elevation,
  // half extents of the serviced bench, southward gradient, viewing bearing
  ['Estuary','valley','river_port',0,0,0,3300,2960,0,-31],
  ['Wheatland','plains','survey_grid',-7600,-2600,68,1220,905,0,-19],
  ['Lake Orra','basin','basin_corridors',-14300,-7600,34,1750,940,0,146],
  ['Azhar','desert','courtyard_blocks',-15800,-14500,205,932,780,0,28],
  ['Northglass','snow','station_chain',-9200,-18200,680,1730,780,0,-25],
  ['Col du Lys','mountains','hillside_steps',-1170,-16700,544,1240,650,-.083,18],
  ['Alder Fell','hills','high_streets',6380,-12900,263,1790,810,-.018,-20],
  ['Belrive','valley','boulevard_cuts',12160,-7100,62,1230,1050,0,25],
  ['Reedbank','wetland','lane_grid',14580,990,5,1230,770,0,-23],
  ['Linden Sound','estuary','garden_estates',13980,7400,9,1380,890,0,151],
  ['Dunehaven','beach','stitched_grids',8820,12400,7,1560,845,0,153],
  ['Far Lanterns','islands','harbour_fingers',1470,15800,8,1370,648,0,-17],
  ['Cape Meridian','coast','terraced_towers',-5520,9590,14,1350,611,-.014,-44]
].map(([name,geo,family,x,z,y,w,d,grade,bearing],i)=>({name,geo,family,x,z,y,w,d,grade,bearing,i}))

const reaches=stops.map(a=>Math.min(3900,...stops.filter(b=>b!==a).map(b=>Math.hypot(b.x-a.x,b.z-a.z)*.5)))
export function fade(a,b,v){
  const t=clamp((v-a)/(b-a),0,1)
  return t*t*(3-2*t)
}
export function closestStop(x,z){
  let distance=Infinity,site
  for(const s of stops){
    const q=(x-s.x)**2+(z-s.z)**2
    if(q<distance){distance=q;site=s}
  }
  return site
}
export function groundField(p){
  const F=p.phase
  // Continuous value noise. All octaves sample world coordinates, including
  // the shared edges between drawing tiles.
  function sample(i,j){
    let a=(p.seed^Math.imul(i,1619)^Math.imul(j,6971))|0
    a=Math.imul(a^(a>>>16),0x7feb352d)
    a=Math.imul(a^(a>>>15),0x846ca68b)
    return ((a^(a>>>16))>>>0)/2147483648-1
  }
  function noise(x,z){
    const i=Math.floor(x),j=Math.floor(z)
    const a=fade(i,i+1,x),b=fade(j,j+1,z)
    return mix(mix(sample(i,j),sample(i+1,j),a),mix(sample(i,j+1),sample(i+1,j+1),a),b)
  }
  function point(x,z){
    const s=closestStop(x,z),u=x-s.x,v=z-s.z
    const m=noise(x*.00047,z*.00047),q=noise(x*.00129,z*.00129)
    const f=noise(x*.0037,z*.0037),fine=noise(x*.0094,z*.0094)
    const n=.56*m+.26*q+.127*f+.053*fine
    const crag=1-Math.abs(m+.51*q+.265*f+.152*fine)
    const d=Math.hypot(u,v)
    const range=fade(8700,16500,-z)*fade(-18000,-10600,x)*fade(11300,4000,x)
    const spine=-16700-1920*Math.sin(.00035*x+F*.1)
    const ridge=range*fade(6500,0,Math.abs(z-spine))
    const parched=fade(9100,3270,Math.hypot(x+16900,z+15400)+n*970)
    const inland=fade(7500,11500,-z)
    const prairie=fade(8200,3150,Math.hypot(x+9360,z+3110))
    const drift=fade(7600,2650,Math.hypot(x+9430,z+19200)+n*1300)
    const hills=(1-prairie)*(.5+.5*noise(x*.000199,z*.000199))
    const rocky=fade(7300,2400,Math.hypot(x+7300,z-9760))
    let y=65+n*75+hills*(255+448*n)+inland*155+range*279+ridge*(640+1020*crag)
    y+=rocky*(340+460*crag+300*n)
    if(parched>0){
      const mesa=fade(.34,.49,crag)*fade(.01,.18,m+.14*f)
      y=mix(y,194+mesa*206+66*n+14*Math.cos(x*.023+5*q+z*.003),parched)
    }
    const east=fade(6000,14100,x)*fade(-8400,-500,z)
    y=mix(y,14+51*n,east)
    const roll=590*Math.sin(x/1230+F)+490*Math.sin(x/593)+n*1040
    const shore=10800+3230*Math.sin(x*.000195)+roll
    y=mix(y,Math.min(y,6+.075*(shore-z)+26*q),fade(shore-3500,shore-300,z))
    // The winding central channel widens into a tidal sound. Its extension
    // agrees with the hand-modelled embankment at the floodplain boundary.
    const channel=p.center(z)+fade(2960,6600,Math.abs(z))*(595*Math.sin(.0011*z+F)+380*m)
    const width=p.width(z)+clamp(z-2580,0,2500)*.48+fade(6300,10500,z)*1260
    const bank=Math.abs(x-channel)-width
    const valley=fade(-16300,-10320,z)
    if(valley)y=mix(y,Math.min(y,Math.max(-42,bank*(.17+.08*n))),valley)
    // At the main town, the detailed city and outer land overlap below the
    // streets. Submerge the central mesh under the actual surveyed river.
    const rim=Math.max(Math.abs(x)-3300,Math.abs(z)-2960)
    if(rim<1600){
      const low=-.28-10*fade(75,-30,bank)+Math.max(0,rim)*.012
      y=mix(low,y,fade(60,1600,rim))
      if(rim<0)y=mix(y,-10,fade(-5,-160,rim))
    }
    if(s.i!==0&&d<3930){
      // Terrain outside a settlement is specific to the site. Fade the outer
      // boundary back to the shared watershed before the next catchment.
      const strength=fade(reaches[s.i],2260,d)
      const wiggle=128*q+74*f+38*fine
      let local=y
      switch(s.geo){
        case 'basin':{
          const lake=Math.hypot(u*.68,(v-2250)*1.23)+wiggle
          local=Math.max(-26,(lake-1240)*.134)+71*n
          break
        }
        case 'mountains':
          local=451+Math.max(0,Math.abs(v+.17*u+wiggle)-412)*(.41+.45*crag)+138*n
          break
        case 'snow':local=639+(Math.abs(v+wiggle)*.18+366*crag)*fade(420,2340,Math.abs(v))+82*n;break
        case 'hills':local=259+221*n+76*Math.cos(.0026*u+.0017*v+q);break
        case 'valley':{
          const river=Math.abs(v-1450-128*Math.sin(u*.003+F)-wiggle*.5)
          local=Math.max(-19,(river-115)*.17)+58*n
          break
        }
        case 'wetland':{
          const creek=Math.abs(v-1320-240*Math.sin(u*.0037+q))
          local=3.5+24*n+5*fine-21*fade(152,35,creek)
          break
        }
        case 'estuary':{
          const mouth=1440+.19*u+Math.sin(.002*u+F)*140
          local=Math.min(27+53*n,(mouth-v+wiggle)*.069)
          if(v>mouth+320)local=Math.max(local,46*n-14+7*Math.sin(u*.008+v*.005))
          break
        }
        case 'beach':
          local=Math.min(28+24*n,(1100-v+55*q+104*Math.sin(u*.00152+F))*.048)
          break
        case 'islands':{
          const oval=Math.hypot(Math.abs(u)-814,v*1.12)
          local=Math.min(Math.max(-48,(746-oval+wiggle*.46)*.24),.14*(Math.abs(u)-165))
          // Outer islets and a navigable tidal lane divide two harbour towns.
          local=Math.max(local,(392-Math.hypot(u-164,v+1760)+wiggle)*.38,
            (400-Math.hypot(u+1910,v-1430)+wiggle)*.27)
          break
        }
        case 'coast':
          local=v>400?Math.max(-56,(709-v+wiggle*.54)*.32):Math.max(36,(-v-540)*(.37+.29*crag)+130*n)
          if(v>1600)local=Math.max(local,(460-Math.hypot(u-1720,v-2160)+wiggle)*.71)
          break
      }
      y=mix(y,local,strength)
      let border=Math.max(Math.abs(u)-s.w,Math.abs(v)-s.d)
      if(s.geo==='islands'){
        const radius=Math.hypot((Math.abs(u)-810)*.88,v)
        border=radius-534
      }
      let buffer=590
      if(s.geo==='coast'||s.geo==='beach'||s.geo==='islands'||s.geo==='wetland')buffer=175
      if(s.geo==='mountains')buffer=810
      if(s.geo==='coast'&&v<0)buffer=512
      y=mix(s.y+s.grade*v,y,fade(0,buffer,border))
      if(s.geo==='islands'){
        // Leave the entire ferry envelope wet, including both landing
        // approaches and the extra 48 m sampled by the shore triangles.
        const channel=-12+20*fade(127,248,Math.abs(u))
        y=mix(y,Math.min(y,channel),fade(305,105,Math.abs(v))*fade(340,245,Math.abs(u)))
      }
    }
    // The outer shelf reaches open sea in every direction.
    y=mix(y,-85,fade(20400,24600,Math.max(Math.abs(x),Math.abs(z))+n*1660))
    const snow=Math.max(drift,fade(1100,1430,y+q*175))
    const reed=east*fade(11400,7500,z)*fade(13,1,y)
    const moisture=clamp(.47+n*.38+reed*.32,0,1)
    const beach=fade(5,-1,y)*(1-reed)
    const rgb=(Math.round(moisture*255)<<16)|(Math.round(clamp(parched+beach*.69,0,1)*255)<<8)|Math.round(snow*255)
    return [y,rgb]
  }
  return point
}

// Shared, indexed terrain. Each 1.536 km patch references the same samples
// as its neighbours. Drawing a subset never requires a transition mesh.
export function landscape(p){
  const field=groundField(p),step=48,N=1152,side=N+1,half=N*step/2
  const data=new Float32Array(side*side*7)
  const id=(i,j)=>i+j*side
  const height=(i,j)=>data[id(clamp(i,0,N),clamp(j,0,N))*7+1]
  for(let j=0;j<=N;j++)for(let i=0;i<=N;i++){
    const x=i*step-half,z=j*step-half,k=id(i,j)*7
    const [y,c]=field(x,z)
    data[k]=x;data[k+1]=y;data[k+2]=z;data[k+6]=c
  }
  for(let j=0;j<=N;j++)for(let i=0;i<=N;i++){
    const k=id(i,j)*7
    const a=height(i-1,j)-height(i+1,j),b=height(i,j-1)-height(i,j+1)
    const l=Math.hypot(a,step*2,b)
    data[k+3]=a/l;data[k+4]=step*2/l;data[k+5]=b/l
  }
  const indices=new Uint32Array(N*N*6),patches=[]
  let k=0
  for(let j=0;j<N;j+=32)for(let i=0;i<N;i+=32){
    const start=k
    for(let row=j;row<j+32;row++)for(let col=i;col<i+32;col++){
      if(Math.max(height(col,row),height(col+1,row),height(col,row+1),height(col+1,row+1))<-3.5)continue
      const a=id(col,row)
      indices[k++]=a;indices[k++]=a+side;indices[k++]=a+1
      indices[k++]=a+1;indices[k++]=a+side;indices[k++]=a+side+1
    }
    if(k>start)patches.push({x:(i+16)*step-half,z:(j+16)*step-half,start,len:k-start})
  }
  // Use the exact diagonal used by the GPU. Road beds, tree roots and the
  // free-flight floor all agree even in passes and on coastlines.
  function ground(x,z){
    const a=(x+half)/step,b=(z+half)/step,i=Math.floor(a),j=Math.floor(b),u=a-i,v=b-j
    const q=height(i+1,j),r=height(i,j+1)
    return u+v<=1?height(i,j)*(1-u-v)+q*u+r*v:height(i+1,j+1)*(u+v-1)+q*(1-v)+r*(1-u)
  }
  return {data,indices:indices.subarray(0,k),patches,ground}
}
