import {makeFleet,vessels} from './marine.mjs'
import {flightCamera,channel} from './flight.mjs'
import {buildPlanet,overlook,passage,voyageDuration,legSeconds} from './planet.mjs'
import {stops,closestStop} from './land.mjs'
import districtData from '../research/layouts.json' with {type:'json'}
import {camera} from './math.mjs'
import {clamp,mix} from './plan.mjs'
import {renderer} from './render.mjs'
const $=id=>document.getElementById(id)
const canvas=$('world'),rad=Math.PI/180,params=new URLSearchParams(location.search)
const lights=[
  {name:'Day',dir:[.95,.71,-.32],day:1,amber:0,path:'M16 12a4 4 0 1 1-8 0 4 4 0 0 1 8 0M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19m0-14-1.5 1.5m-11 11L5 19'},
  {name:'Dusk',dir:[-.8,.36,.49],day:.84,amber:1,path:'M3 17h18M6 21h12M6 14a6 6 0 1 1 12 0M12 2v2M3 6l2 2m16-2-2 2'},
  {name:'Night',dir:[.4,.81,.2],day:.012,amber:0,path:'M20 15a9 9 0 0 1-11-11 9 9 0 1 0 11 11Z'}
]
const icon=path=>'<svg viewBox="0 0 24 24" aria-hidden="true"><path d="'+path+'"/></svg>'
const fail=e=>{$('load').hidden=false;$('load').textContent=e.message||String(e);$('hud').hidden=true}
window.addEventListener('error',e=>fail(e.error||e))
async function start(){
  const img=new Image()
  img.src=textureUrl
  await img.decode()
  const gpu=renderer(canvas,kit,img)
  let world,views,pose,goal,transition,viewIndex=-1,lightIndex=0,airborne=false,flyStart=0,photo=false,heldTime=0
  let fleet,sim=21,boatIndex=clamp(parseInt(params.get('boat'))||0,0,7)
  let touring=false,tourTime=0,placeIndex=0,rate=1,selectedPlace=-1
  const geoLabels={valley:'River valley',plains:'Prairie',basin:'Lake basin',snow:'Snow country',mountains:'Mountains',desert:'Desert',hills:'Uplands',coast:'Rocky coast',beach:'Beach',wetland:'Wetland',islands:'Islands',estuary:'Estuary'}
  for(const s of stops)$('destination').add(new Option(s.name,s.i))
  $('position').max=voyageDuration
  function label(s){
    if(selectedPlace===s.i)return
    selectedPlace=s.i
    $('loc').textContent=s.name
    $('traits').textContent=geoLabels[s.geo]+' · '+(districtData.families[s.family]?.name||'Market and port')
    $('destination').value=s.i
  }
  function endTour(){
    touring=false
    $('tour').textContent='World flight'
    $('itinerary').hidden=true
  }
  function visit(i,instant=false){
    setFlight(false,true)
    endTour()
    $('fleet').hidden=true
    viewIndex=-1
    selected('views',-1)
    placeIndex=(i+stops.length)%stops.length
    tourTime=placeIndex*legSeconds
    const target=overlook(world,placeIndex)
    if(instant)pose=goal=target
    else travel(target,2350)
    label(stops[placeIndex])
    $('itinerary').hidden=false
    $('position').value=tourTime
  }
  function toggleTour(){
    if(touring){
      touring=false
      $('tour').textContent='Resume flight'
      transition=null;goal=pose
    }else{
      if($('itinerary').hidden)tourTime=closestStop(pose.eye[0],pose.eye[2]).i*legSeconds
      setFlight(false,true)
      viewIndex=-1;selected('views',-1);$('fleet').hidden=true
      $('itinerary').hidden=false
      $('tour').textContent='Pause flight'
      touring=true
      const target=passage(world,tourTime)
      if(Math.hypot(...target.eye.map((v,i)=>v-pose.eye[i]))>1)travel(target,1800)
      else {pose=goal=target;transition=null}
    }
  }
  $('tour').onclick=toggleTour
  $('destination').onchange=e=>{visit(Number(e.target.value));e.target.blur()}
  $('position').oninput=e=>{
    tourTime=Number(e.target.value)
    transition=null
    pose=goal=passage(world,tourTime)
    label(stops[Math.round(tourTime/legSeconds)%stops.length])
  }
  $('position').onchange=e=>e.target.blur()
  $('rate').onclick=()=>{rate=rate===1?2:rate===2?4:rate===4?.5:1;$('rate').textContent=rate+'×'}
  const pressed=new Set(),pointers=new Map()
  const buttons=(id,items,action)=>items.forEach(({name,path},i)=>{
    const b=document.createElement('button')
    b.title=name;b.setAttribute('aria-label',name)
    b.innerHTML=path?icon(path)+'<span>'+name+'</span>':name
    b.onclick=()=>action(i)
    $(id).append(b)
  })
  const selected=(id,i)=>Array.from($(id).children).forEach((b,k)=>b.setAttribute('aria-pressed',String(i===k)))
  const setLight=i=>{lightIndex=i;selected('lighting',i)}
  function travel(target,ms=1700){
    transition={from:pose,to:target,at:performance.now(),ms}
    goal=target
  }
  function boatCamera(t,arc=0,aspect=innerWidth/innerHeight){
    const ship=fleet.sample(t)[boatIndex],heading=ship.yaw
    const [degrees,range,h,focus]=[
      [49,230,114,16],[63,128,64,6],[-27,41,14,1.5],[14,31,10,1.8],
      [-53,31,8.4,4.25],[64,22,6.2,-.7],[-49,13,3,-2],[47,10,2.1,-2.2]
    ][boatIndex]
    const az=degrees*rad+arc+(boatIndex<2?heading:0)
    const scale=Math.max(1,1.38/aspect)
    const r=scale*range, height=focus+scale*(h-focus)
    return {name:'Fleet',eye:[ship.x-Math.sin(az)*r,height,ship.z+Math.cos(az)*r],
      az,tilt:Math.atan2(height-focus,r),fov:46}
  }
  function jump(i,instant=false){
    setFlight(false,true)
    endTour();viewIndex=i
    if(i===8)sim=channel(world.p,fleet).time-12
    $('fleet').hidden=i!==7
    if(i===7){
      views[i]=boatCamera(sim)
      $('boat').value=boatIndex
    }
    selected('views',i)
    $('views').children[i]?.scrollIntoView({block:'nearest',inline:'nearest'})
    if(instant){pose=goal=views[i];transition=null}
    else travel(views[i])
  }
  function setFlight(value,reset=false){
    const now=performance.now()
    if(reset)heldTime=0
    else if(airborne&&!value)heldTime=Math.max(0,(now-flyStart-2200)*.001)
    airborne=value;flyStart=now-heldTime*1000
    $('flight').innerHTML=icon(value?'M7 5h3v14H7zM14 5h3v14h-3z':'M6 4l13 8L6 20z')+(value?'Pause':'Flyover')
    if(value){
      endTour()
      $('fleet').hidden=true;viewIndex=-1;selected('views',-1)
      if(!heldTime)travel(flightPose(0),2200)
      else flyStart-=2200
    }else if(transition){goal=pose;transition=null}
  }
  function flightPose(t){
    return flightCamera(world.p,t)
  }
  function generate(seed,index=1){
    world=buildPlanet(seed)
    gpu.setWorld(world)
    fleet=makeFleet(world.p)
    $('boat').replaceChildren(...fleet.sample(0).slice(0,8).map(({type},i)=>{
      const {label,length}=vessels[type]
      return new Option(label+'  ·  '+length+' m',i)
    }))
    const {p}=world,shore=(s,j)=>p.banks.find(b=>b.s===s&&b.j===j)
    const station=p.rail.find(b=>b.j===-2)
    const house=p.buildings.filter(b=>b.zone==='homes').sort((a,b)=>Math.hypot(a.x+850,a.z-590)-Math.hypot(b.x+850,b.z-590))[0]
    const west=shore(-1,1),dock=shore(1,5)
    const poseAt=(name,x,h,z,az,tilt,fov=49)=>({name,eye:[x,h,z],az:az*rad,tilt:tilt*rad,fov})
    views=[
      poseAt('Region',590,5950,1240,-20,79,49),
      poseAt('Skyline',p.center(0)+228,224,658,-31,14.4,43),
      poseAt('Quays',west.x+92,44,west.z+51,-29,13,52),
      poseAt('Railway',station.x+76,52,station.z+156,-32,22,52),
      poseAt('Freight',dock.x-131,97,dock.z+140,44,27),
      poseAt('Gardens',house.x+50,55,house.streetZ+69,-31,31,54),
      poseAt('Street',west.x-34,2.4,west.z,-8,0,65),boatCamera(sim),channel(p,fleet).pose
    ]
    $('number').value=seed;$('seed').textContent=seed
    if(!$('views').children.length)buttons('views',views,i=>jump(i))
    jump(index,true)
  }
  buttons('lighting',lights,setLight)
  setLight(clamp(parseInt(params.get('light'))||0,0,2))
  generate(Number(params.get('seed'))>>>0||1847,clamp(parseInt(params.get('view')??'1')||0,0,8))
  if(params.has('stop'))visit(clamp(parseInt(params.get('stop'))||0,0,stops.length-1),true)
  if(params.has('tour')){
    visit(0,true)
    tourTime=Math.max(0,Number(params.get('tour'))||0)%voyageDuration
    pose=goal=passage(world,tourTime)
    toggleTour()
  }
  function board(i){boatIndex=(i+8)%8;jump(7)}
  $('boat').onchange=e=>{board(Number(e.target.value));e.target.blur()}
  $('previous').onclick=()=>board(boatIndex-1)
  $('next').onclick=()=>board(boatIndex+1)
  function manual(){
    endTour()
    heldTime=0
    if(airborne||transition)setFlight(false,true)
    if(viewIndex!==-1){$('fleet').hidden=true;viewIndex=-1;selected('views',-1)}
    goal={...goal,eye:[...goal.eye]}
  }
  function zoom(f){
    manual()
    const floor=Math.max(0,world.land.ground(goal.eye[0],goal.eye[2])),h=goal.eye[1],next=clamp(floor+(h-floor)*f,floor+1.8,11000)
    goal.eye[1]=next
    const shift=(h-next)*Math.min(1.72,1/Math.tan(Math.max(.04,goal.tilt)))
    goal.eye[0]+=Math.sin(goal.az)*shift;goal.eye[2]-=Math.cos(goal.az)*shift
  }
  function pan(x,z){
    manual()
    const a=goal.az
    goal.eye[0]+=Math.cos(a)*x+Math.sin(a)*z
    goal.eye[2]+=Math.sin(a)*x-Math.cos(a)*z
  }
  function menus(id){
    for(const k of ['guide','options'])$(k).hidden=k===id?!$(k).hidden:true
  }
  $('photo').onclick=()=>{photo=true}
  $('seed').onclick=()=>menus('options')
  $('help').onclick=()=>menus('guide')
  $('options').querySelector('form').onsubmit=e=>{e.preventDefault();generate(Number($('number').value));menus()}
  $('random').onclick=()=>{generate(1000+Math.floor(Math.random()*8999));menus()}
  $('flight').onclick=()=>setFlight(!airborne)
  $('up').onclick=()=>zoom(1.6);$('down').onclick=()=>zoom(1/1.6)
  $('compass').onclick=()=>{manual();goal.az=0}
  const hide=()=>{$('hud').hidden=!$('hud').hidden;$('show').hidden=!$('hud').hidden}
  $('hide').onclick=$('show').onclick=hide
  if(params.has('clean'))hide()
  canvas.onwheel=e=>{e.preventDefault();zoom(Math.exp(clamp(e.deltaY*(e.deltaMode?30:1)*.0025,-.7,.7)))}
  canvas.oncontextmenu=e=>e.preventDefault()
  canvas.onpointerdown=e=>{
    menus();canvas.setPointerCapture(e.pointerId);pointers.set(e.pointerId,e)
    document.activeElement?.blur()
  }
  canvas.onpointerup=canvas.onpointercancel=e=>pointers.delete(e.pointerId)
  canvas.onpointermove=e=>{
    const old=pointers.get(e.pointerId)
    if(!old)return
    pointers.set(e.pointerId,e)
    if(pointers.size===2){
      const other=[...pointers.values()].find(v=>v!==e)
      const distance=v=>Math.hypot(v.clientX-other.clientX,v.clientY-other.clientY)
      zoom((distance(old)+.1)/(distance(e)+.1));return
    }
    const dx=e.clientX-old.clientX,dy=e.clientY-old.clientY
    if(e.buttons===2||e.shiftKey)pan(-dx*goal.eye[1]/innerHeight,dy*goal.eye[1]/innerHeight)
    else{manual();goal.az-=dx*.004;goal.tilt=clamp(goal.tilt-dy*.003,-.83,1.562)}
  }
  canvas.ondblclick=e=>{
    manual()
    const cam=camera(pose.eye,pose.az,pose.tilt,innerWidth/innerHeight,pose.fov)
    const direction=cam.forward.map((v,i)=>v+((e.clientX*2-innerWidth)/innerHeight*cam.right[i]+(1-e.clientY*2/innerHeight)*cam.up[i])/cam.f)
    const d=pose.eye[1]*.58/Math.max(.18,-direction[1])
    travel({...pose,eye:pose.eye.map((v,i)=>i===1?Math.max(2,v*.42):v+direction[i]*d)},850)
  }
  window.onkeydown=e=>{
    if(e.key==='Escape'){menus();if($('hud').hidden)hide();return}
    if(['SELECT','INPUT'].includes(e.target.tagName)||e.metaKey||e.ctrlKey||e.altKey)return
    const k=e.key.toLowerCase()
    if(e.code==='Space'){e.preventDefault();if(!e.repeat){if(!$('itinerary').hidden)toggleTour();else setFlight(!airborne)}}
    else if(k==='t'&&!e.repeat)toggleTour()
    else if(k==='['||k===']')visit(selectedPlace+(k===']'?1:-1))
    else if(k==='p')photo=true
    else if(k==='h')hide()
    else if(k==='?')menus('guide')
    else if(viewIndex===7&&(k==='arrowleft'||k==='arrowright'))board(boatIndex+(k==='arrowright'?1:-1))
    else if(/^[1-9]$/.test(k))jump(Number(k)-1)
    else if(['w','a','s','d','q','e','shift'].includes(k))pressed.add(k)
  }
  window.onkeyup=e=>pressed.delete(e.key.toLowerCase())
  window.onblur=()=>{pressed.clear();pointers.clear()}
  let lastTime=performance.now()
  function tick(now){
    const dt=Math.min(.1,(now-lastTime)/1000)
    lastTime=now
    sim+=dt
    const axis=(a,b)=>Number(pressed.has(a))-Number(pressed.has(b))
    const speed=(7+pose.eye[1]*.68)*dt*(pressed.has('shift')?3:1)
    if(pressed.size>Number(pressed.has('shift'))){
      pan(axis('d','a')*speed,axis('w','s')*speed)
      goal.eye[1]=clamp(goal.eye[1]+axis('e','q')*speed,1.8,11000)
    }
    if(viewIndex===7)goal=boatCamera(sim)
    if(touring&&!transition){
      tourTime=(tourTime+dt*rate)%voyageDuration
      pose=goal=passage(world,tourTime)
      $('position').value=tourTime
      label(stops[Math.round(tourTime/legSeconds)%stops.length])
    }else if(viewIndex===7&&!transition)pose=goal
    else if(airborne&&!transition)pose=goal=flightPose(Math.max(0,(now-flyStart-2200)/1000))
    else{
      const from=transition?.from??pose,to=goal
      let t=transition?clamp((now-transition.at)/transition.ms,0,1):1-Math.exp(-dt*13)
      if(transition)t=t*t*(3-2*t)
      const lerp=(a,b)=>mix(a,b,t)
      const eye=from.eye.map((v,i)=>lerp(v,to.eye[i]))
      if(transition)eye[1]+=Math.min(2600,Math.hypot(from.eye[0]-to.eye[0],from.eye[2]-to.eye[2])*.34)*Math.sin(t*Math.PI)
      eye[0]=clamp(eye[0],-24400,24400);eye[2]=clamp(eye[2],-24400,24400)
      const delta=to.az-from.az
      pose={eye,az:from.az+t*Math.atan2(Math.sin(delta),Math.cos(delta)),tilt:lerp(from.tilt,to.tilt),fov:lerp(from.fov,to.fov)}
      if(t===1)transition=null
    }
    const dpr=Math.min(devicePixelRatio,1.65,Math.sqrt(3600000/(innerWidth*innerHeight)))
    const w=Math.round(innerWidth*dpr),h=Math.round(innerHeight*dpr)
    if(canvas.width!==w||canvas.height!==h){canvas.width=w;canvas.height=h}
    // A free camera can approach a rooftop from any direction. Keep its lens
    // above occupied parcels, even when a double-click targets a building.
    const [camX,camY,camZ]=pose.eye
    const local=closestStop(camX,camZ)
    if($('itinerary').hidden)label(local)
    let floor=Math.max(1.8,world.land.ground(camX,camZ)+2.05)
    if(local.i&&camY<local.y+375)for(const lot of world.regional.towns[local.i-1].buildings){
      if(camY>lot.top+3)continue
      const dx=camX-lot.x,dz=camZ-lot.z,c=Math.cos(lot.a),s=Math.sin(lot.a)
      if(Math.abs(dx*c+dz*s)<lot.w*.5+1&&Math.abs(dz*c-dx*s)<lot.d*.5+1)floor=Math.max(floor,lot.top+3)
    }
    if(pose.eye[1]<310)for(const lot of world.p.buildings){
      if(Math.abs(pose.eye[0]-lot.x)<lot.w*.5+1&&Math.abs(pose.eye[2]-lot.z)<lot.d*.5+1)
        floor=Math.max(floor,lot.h+(lot.floors>=60?47:lot.zone==='civic'?43:lot.floors>12?9:6))
    }
    if(floor>pose.eye[1])pose={...pose,eye:[pose.eye[0],floor,pose.eye[2]]}
    const counts=gpu.draw(pose,lights[lightIndex],sim)
    if(photo){
      photo=false
      const link=document.createElement('a')
      link.download='Estuary-'+world.p.seed+'-'+(views[viewIndex]?.name||'Flight')+'.png'
      link.href=canvas.toDataURL()
      link.click()
    }
    const height=pose.eye[1]-Math.max(0,world.land.ground(pose.eye[0],pose.eye[2]))
    $('height').textContent=height<1000?Math.round(height)+' m':(height/1000).toFixed(2)+' km'
    $('detail').textContent=height>2050?'Regional':height>720?'City':height>225?'District':height>15?'Local':'Street'
    $('compass').firstElementChild.style.transform='rotate('+(-pose.az)+'rad)'
    $('stats').textContent=(world.p.buildings.length+world.regional.buildings.length).toLocaleString()+' buildings · '+(world.p.edges.size+world.regional.towns.reduce((sum,s)=>sum+s.roads.length,0)).toLocaleString()+' streets · '+counts.reduce((a,b)=>a+b,0).toLocaleString()+' static parts'
    $('load').hidden=true
    requestAnimationFrame(tick)
  }
  requestAnimationFrame(tick)
}
start().catch(fail)
