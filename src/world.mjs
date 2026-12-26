import {harbour,waterLevel,makeFleet} from './marine.mjs'
import {dice,mix,clamp,plan} from './plan.mjs'

// Materials are dispatched by the fragment shader. Coordinates are physical sizes.
export const M={paint:0,brick:1,curtain:2,slate:3,lawn:4,road:5,concrete:6,
  track:7,field:8,leaf:9,water:10,lights:11,siding:12,shed:13,store:14,
  crossing:15,canopy:16,parking:17,court:18,stone:19,terrain:20,walker:21,clock:22}
export const ranges=[Infinity,2050,720,225]
const pi=Math.PI
const palettes={
  clay:[0x965e47,0xb3795b,0x995947,0xbd8e70,0xb7a188,0x8e4b38,0x925744],
  glass:[0x5e808a,0x768c90,0x467587,0x8fa9b7,0x617583,0x557486,0x8badae],
  plaster:[0xd5cbb4,0xc3ac95,0xcdbaa1,0xe3ddd0,0xb19a89,0xd1c7b9,0xb9b9b1],
  cladding:[0xd4c4a4,0xb7b9ad,0xe4d8be,0xc0cbcf,0x8e9b95,0xd5bcab,0xa16a56,0xdbe0d7,0x838d9a],
  roof:[0x554e4b,0x55585b,0x665b51,0x6d645e,0x4b4e54,0x805545,0x706962,0x574840],
  leafy:[0x435f39,0x55713c,0x728443,0x7d9146,0x547039,0x516d3c,0x8b934a,0x7a8c4c,0x5a783f],
  freight:[0x984933,0x3a627a,0x306b6a,0xa13e2e,0x546572,0xc59750,0xbabbb4,0x80392d],
  cars:[0x8a281d,0x244f6c,0xf3f1e6,0xb6b8b3,0x343639,0xe3ddd5,0x9b9fa4,0x454c54,0xd4a546]
}
const concrete=0xbab5a9, steel=0x525962, cream=0xe7ddc8, asphalt=0x53555a
const pick=(r,list)=>list[Math.floor(r()*list.length)]
const hue=(r,name)=>pick(r,palettes[name])
export function buildWorld(seed=1847) {
  const p=plan(seed), parts=[], random=dice(seed*13)
  const {buildings,blocks,edges,banks,rail}=p
  const {freight,passenger,ferryStops}=harbour(p)
  let group=0
  function make(mesh,x,y,z,w,h,d,c,m=0,level=0,a=0,l=0,r=0,slope=0) {
    parts.push({mesh,x,y,z,w,h,d,c,m,level,a,l,r,slope,q:random(),group})
  }
  function box(x,y,z,w,h,d,c,m=0,level=0,a=0) {make('block',x,y,z,w,h,d,c,m,level,a)}
  function pad(x,y,z,w,d,c,m=6,level=0,a=0) {make('surface',x,y,z,w,1,d,c,m,level,a)}
  // Yaw rotates local +X towards +Z. Longitudinal strip runs along local +Z.
  function strip(a,b,w,y,c,m=0,level=0,h=0,slope=0,extra=0) {
    const dx=b.x-a.x,dz=b.z-a.z
    make(h?'block':'surface',(a.x+b.x)/2,y,(a.z+b.z)/2,w,h||1,Math.hypot(dx,dz)+extra,c,m,level,-Math.atan2(dx,dz),0,0,slope)
  }
  function land(x1,x2,x3,x4,z1,z2,y,c,m=4) {
    make('surface',(x1+x2)/2,y,(z1+z2)/2,x2-x1,1,z2-z1,c,m,0,0,x4-x1,x3-x2)
  }
  function tree(x,z,h,r,pine=false,y=.03,level=1){
    const width=h*(pine?.43:.56+r()*.36), a=r()*pi
    const c=pine?pick(r,[0x385944,0x36573c,0x4a6242]):hue(r,'leafy')
    make(pine?'spruce':'crown',x,y,z,width,h,width,c,9,level,a)
  }
  function car(x,z,a,r,y=.15,level=2) {
    const van=r()<.16
    make(van?'van':'saloon',x,y,z,1.87,van?2.1:1.46,van?4.85:4.4,hue(r,'cars'),0,level,a)
  }
  function structure(zone,x,z,w,d,h,mat,c) {
    buildings.push({id:'facility/'+buildings.length,x,z,w,d,h,zone,seed:Math.floor(dice(seed^Math.round(x*473)^Math.round(z*63))()*99999)})
    box(x,.18,z,w,h,d,c,mat)
  }
  function house(b,r) {
    const {x,z,w,d,h,dir,front,streetZ,form}=b, a=dir>0?0:pi
    const face=z+dir*d*.5
    const roof=hue(r,'roof'), rise=2.35+r()*1.65
    const style=form<.3?'hip':form<.75?'gable':'pyramid'
    box(x,.18,z,w,h,d,hue(r,'cladding'),12)
    make(style,x,h+.17,z,w+.85,rise,d+.85,roof,3,0)
    if(form>.58) {
      const xx=x-w*.22
      box(xx,.18,face,w*.46,h*.96,2.6,hue(r,'cladding'),12,1)
      make('gable',xx,h*.96+.16,face,w*.5,1.7,3.35,roof,3,1)
    }
    const entry=x+w*.16
    const length=Math.abs(streetZ-face)-((Math.abs(front-streetZ)>10)?7:3.5)
    pad(entry,.227,face+dir*length*.5,1.45,length,concrete,6,1)
    make('lobby',entry,.23,face+dir*.11,1.3,2.4,.18,steel,0,2,a)
    make('porch',entry,.24,face+dir*1.03,Math.min(4.1,w*.4),2.86,2.12,roof,0,2,a)
    box(x+w*.23,h+.12,z-d*.13,.94,3.1,.89,0x865744,1,1)
    const side=x-b.lot*.5+1.85
    pad(side,.233,face+dir*length*.5,3.46,length,0xaaa69e,6,1)
    if(length>6&&r()<.77)car(side,face+dir*(length-3.1),a,r,.24)
    if(r()<.74)tree(x-w*.32,face+dir*(length-3.7),5+r()*6,r,false,.2)
    make('bin',side+1.55,.19,face+dir*(length-1.4),.58,.94,.57,steel,0,3)
    if(form<.76)make('planter',entry-dir*2.31,.19,face+dir*.79,1.78,.9,.96,0x73904c,0,3)
    const back=z-dir*(d*.5+5)
    if(r()<.84)tree(x+w*.29,back,7+r()*11,r,r()<.27,.18)
    if(r()<.66)box(x,0,back-dir*2,b.lot-.5,1.56,.28,0x647344,9,2)
    if(r()<.38)box(x-b.lot*.47,0,back,.28,1.39,6.2,0x75654f,0,2)
  }
  function cityBuilding(b,r){
    const {x,z,w,d,h,dir,form,zone,floors}=b, a=dir>0?0:pi
    const tall=floors>12, historic=zone==='mills'||zone==='market'
    const glass=tall&&form>.18, color=hue(r,glass?'glass':historic||form<.38?'clay':'plaster')
    const material=glass?2:historic||form<.38?1:19
    const podium=tall?7.48:3.96
    b.volumes=[{w,d,base:0,top:podium}]
    box(x,.18,z,w,podium,d,glass?0x536167:color,14)
    const roof=pick(r,[0xa7a7a2,0xbab6ac,0x848687,0x8b8a88,0xc9c4bd])
    const stepped=tall&&form>.31&&form<.72
    const tiers=stepped?(floors>30?3:2):1
    let y=podium+.18,tw=w,td=d
    for(let j=0;j<tiers;j++){
      if(tall){tw*=j?.83:.92;td*=j?.84:.93}
      const top=j===tiers-1?h+.18:mix(y,h,j===0?.6:.63)
      b.volumes.push({w:tw,d:td,base:b.volumes.at(-1).top,top:top+.44})
      box(x,y,z,tw,top-y,td,color,material)
      if(tall&&(form<.32||form>.65)){
        // Continuous extruded fins align the sections of a curtain wall.
        for(const side of [-1,1])for(let i=-2;i<=2;i++){
          box(x+i*tw*.232,y,z+side*td*.5,.41,top-y,.58,0xb8c3c1,0,1)
          box(x+side*tw*.5,y,z+i*td*.232,.58,top-y,.41,0xb8c3c1,0,1)
        }
      }
      if(tall&&form>.67){
        for(let k=1;k<=4;k++)box(x,y+(top-y)*k/5,z,tw+.23,.72,td+.23,0xced1c8,0,1)
      }
      box(x,top,z,tw+.44,.62,td+.45,glass?steel:cream)
      pad(x,top+.63,z,tw-.44,td-.44,roof,6)
      y=top+.62
    }
    const face=z+dir*d*.5
    for(const side of [-1,1]){
      make('planter',x+side*w*.285,.15,face+dir*.83,1.93,1.04,.83,0x5d794a,0,3)
      // Window reveal and short cornice over each ground floor.
      box(x+side*w*.43,.15,face+dir*.12,.28,3.78,.34,concrete,0,3)
    }
    box(x,3.84,face,w+.42,.27,1.15,0xb8b1a5,0,3)
    if(historic&&form<.67&&Math.abs(face-b.streetZ)>11){
      for(const side of [-1,1])make('parasol',x+side*w*.26,.19,face+dir*3.39,2.7,2.83,2.7,
        form>.4?0xdba24a:0xb94a38,0,2)
    }
    make('lobby',x,.2,face+dir*.21,Math.min(w*.4,5),3.49,.44,color,0,2,a)
    if(historic||form<.53) {
      const awning=pick(r,[0x7e352c,0x315749,0x365566,0xc28245,0xb5a176])
      for(const u of [-1,1])make('awning',x+u*w*.31,2.62,face+dir*.86,w*.31,.91,1.74,awning,0,2,a)
    }else box(x,3.61,face,w*.57,.29,4.9,0xadb6b5,0,2)
    if(tall||r()<.61)box(x,y,z,tw*.47,tall?4.7:2.1,td*.38,0x868783,6,1)
    if(floors>=60){
      for(let i=0;i<4;i++){
        const size=(1-i*.19)
        box(x,y+6*i,z,tw*.78*size,6,td*.78*size,0x7591a0,2)
      }
      for(const sign of [-1,1])box(x+sign*tw*.2,y+14,z,.38,24,.38,cream)
      make('spire',x,y+24,z,1.64,21,1.64,cream)
    }
    if(h>120&&form<.7){
      box(x,y,z,tw*.49,7,td*.5,steel)
      make('spire',x,y+7,z,1.65,27,1.65,cream)
      box(x,y+33,z,.65,.58,.65,0xf37346,11,1)
    }
    if(historic&&r()<.24)make('cistern',x+tw*.24,y,z,4,7,4,0x62574c,0,1)
    for(let i=0;i<(tall?4:2);i++)make('chiller',x+tw*(i%2?-.28:.28),y+.02,z+td*(i<2?.31:-.31),Math.min(tw*.24,3.7),1.44,2.36,concrete,0,1)
    if(zone==='midrise'&&form>.66){
      for(let k=1;k<floors;k++)for(const s of [-1,1]){
        box(x+s*w*.27,k*3.32+.9,face,w*.27,.24,2.9,cream,0,2)
        box(x+s*w*.27,k*3.32+1.1,face+dir*1.39,w*.27,.86,.15,0x68797b,0,2)
      }
    }
  }
  function park(b,x,z,w,d,r){
    if(w<18){
      const [a,c,d,e]=b.corners
      strip({x:(a.x+c.x)/2,z:a.z+6},{x:(d.x+e.x)/2,z:d.z-6},3,.22,0xbfb292,6)
      for(let i=0;i<16;i++){
        const t=.1+r()*.8
        tree(mix(a.x,e.x,t)+(c.x-a.x)*(.29+(i%2)*.42),mix(a.z,d.z,t),6+9*r(),r,false,.17,0)
      }
      return
    }
    // Entrance paths meet the footways on all four sides.
    pad(x,.22,z,w+16,3.1,0xc3ae8c)
    pad(x,.23,z,3.2,d+16,0xc3ae8c)
    make('drum',x,.23,z,15,.62,15,0xd9d1bc)
    make('drum',x,.85,z,13,.11,13,0x508a90)
    make('drum',x,.9,z,2,2.8,2,0xc1b097,0,1)
    if(w>59&&d>42){
      pad(x+w*.25,.24,z-d*.25,30,15,0x598577,18)
      box(x+w*.25,.26,z-d*.25,.18,1.04,14,steel,0,2)
    }
    for(let i=0;i<Math.min(104,w*d/130);i++){
      const u=(r()-.5)*w,v=(r()-.5)*d
      if(Math.abs(u)<5||Math.abs(v)<4||u>0&&v<0)continue
      tree(x+u,z+v,6+r()*12,r,r()<.2,.21,0)
    }
    for(const k of [-1,1])for(let i=0;i<4;i++)
      make('bench',x+(.27+i*.05)*w*k,.23,z+k*2.45,2,1,.78,cream,0,2,k>0?pi:0)
  }
  function works(b,x,z,w,d,r){
    const port=b.zone==='port', c=hue(r,'freight')
    const fw=w*(port?.42:.64),xh=x+w*.5-fw/2,fh=10+r()*6
    structure(b.zone,xh,z-d*.19,fw,d*.52,fh,13,0xb4b3a5)
    if(!port&&r()<.5)make('sawtooth',xh,fh+.18,z-d*.19,fw,2.9,d*.52,0x999c97,13)
    else box(xh,fh+.18,z-d*.19,fw+.45,.55,d*.52+.48,0xc1c0b7)
    for(let i=0;i<Math.floor(fw/10);i++){
      const dx=xh-fw/2+6+i*10
      box(dx,.24,z+d*.074,4.28,4.74,.56,steel,0,1)
      if(r()<.45)make('container',dx,1.43,z+d*.074+6.6,12,2.6,2.44,hue(r,'freight'),0,1,pi/2)
      make('chiller',dx,fh+.71,z-d*.23,4,1.6,2.4,cream,0,1)
    }
    if(!port){
      for(let k=0;k<(b.seed%3===0?1:3);k++){
        const tx=x-w*.317,tz=z+(k-1)*d*.29
        const diameter=Math.min(w*.22,d*.25)
        make('drum',tx,.21,tz,diameter,12,diameter,0xd2cfc2,6)
        make('drum',tx,11.61,tz,diameter+.19,.65,diameter+.19,c,0,1)
      }
      if(r()<.33){
        for(let k=0;k<2;k++){
          const sx=x-w*.11+k*6
          make('drum',sx,0,z-d*.35,3.7,46,3.7,0xbf7453)
          for(let h=24;h<45;h+=8)make('drum',sx,h,z-d*.35,3.74,3.5,3.74,cream)
        }
      }
    }else {
      for(let i=0;i<5;i++)for(let j=0;j<10;j++)
        for(let k=0;k<1+Math.floor(2.7*r());k++)
          make('container',x-w*.46+i*4,.18+2.65*k,z-29+j*6,5.8,2.61,2.4,hue(r,'freight'),0,1,pi/2)
      const cx=freight.edge(z)+11
      pad((cx+b.corners[0].x)/2,.224,z,b.corners[0].x-cx+5,16,0x717575,6)
      for(let i=-2;i<=2;i++)for(let k=0;k<3;k++){
        const dx=cx+13+i*3.3
        make('container',dx,.16+k*2.63,z-32,11.8,2.59,2.46,hue(r,'freight'),0,1,pi/2)
      }
    }
    pad(x+w*.25,.235,z+d*.39,w*.46,9,asphalt,17,1)
    for(let k=0;k<w*.38;k+=3)if(r()<.64)car(x+w*.06+k,z+d*.391,0,r,.24)
  }
  function civic(x,z,w,d){
    const h=17
    structure('civic',x,z,w*.69,d*.7,h,19,0xccbca2)
    make('hip',x,h+.18,z,w*.72,6,d*.74,0x596662,3)
    box(x,0,z+d*.21,15,37,15,0xe1ceb0,19)
    for(const s of [-1,1])box(x,26,z+d*.21+s*7.55,7,7,.31,cream,22,1)
    make('pyramid',x,37,z+d*.21,17,14,17,0x56716b,3)
    make('spire',x,51,z+d*.21,.78,6,.78,cream)
    for(let i=-5;i<=5;i++)make('drum',x+i*w*.058,.16,z+d*.39,1.27,12,1.27,cream,0,1)
    box(x,12,z+d*.4,w*.65,1.52,4,cream)
  }
  function farm(x,z,w,d,b,r){
    if(r()<.37){
      const [a,c,far,e]=b.corners
      const bz=z-d*.5+21
      const t=(bz-a.z)/(e.z-a.z)
      const bx=mix(a.x,e.x,t)+.40*(c.x-a.x)
      structure('farm',bx,bz,19,15,6,12,0x984c3a)
      make('gable',bx,6.17,bz,20,4,16,0x777c7d,3)
      pad(bx,.215,bz-14,4.8,21,0xbca989)
      make('drum',bx+17,.2,bz,7.3,14,7.3,0xbab7ad,13)
    }
    const orchard=r()<.21
    if(orchard)for(let i=-w*.44;i<w*.45;i+=12)for(let j=-d*.45+40;j<d*.44;j+=12)
      tree(x+i,z+j,4.5+r(),r,false,.17,1)
    for(let i=0;i<w;i+=8+r()*13)tree(x+i-w*.5,z+d*.47,6+r()*11,r,r()<.51,.13,0)
  }
  // Irregular land along shifted lot lines becomes planting strips, service
  // gardens and parking courts. Reuse the parcel dimensions for setbacks.
  function gardens(b,a,c,d,e){
    const r=dice(b.seed^0xa3e5), homes=b.zone==='homes'
    const east=(t)=>mix(c.x,d.x,t),west=(t)=>mix(a.x,e.x,t)
    const depth=d.z-a.z
    for(let i=0;i<2;i++){
      const dir=i?-1:1, t=i?0:1
      const row=b.parcels.filter(h=>h.dir===dir)
      if(!row.length)continue
      const first=row[0],last=row.at(-1)
      if(!homes){
        const z=first.front-dir*.3
        for(let xx=first.x-first.lot*.5+2;xx<last.x+last.lot*.5;xx+=10+r()*7){
          if(r()<.82){
            pad(xx,.21,z,2.45,2.35,0x656049,4,1)
            tree(xx,z,5+r()*7,r,false,.19,0)
          }
        }
      }
      for(let k=0;k<14;k++){
        const t2=clamp(t-dir*(.12+r()*.365),0,1)
        const z=mix(a.z,d.z,t2)
        if(Math.abs(z-a.z)<13||Math.abs(z-d.z)<13)continue
        const left=k%2===0
        const x0=left?west(t2)+12:last.x+last.lot*.5+1
        const x1=left?first.x-first.lot*.5-1:east(t2)-12
        if(x1-x0<3.5)continue
        const x=mix(x0,x1,r())
        if(!homes)pad(x,.115,z,4,4,0x7d8d49,4,1)
        tree(x,z,7+r()*10,r,r()<.14,.1,k<5?0:1)
      }
      for(const lot of row){
        if(!homes)continue
        const {x,z,w,d:len}=lot
        const back=z-dir*(len*.5),span=Math.abs(back-b.z)
        if(span<5)continue
        const zz=(b.z+back)/2
        pad(x,.093,zz,lot.lot-.4,span,pick(r,[0x768945,0x869957,0x819551,0x9caa66]),4,1)
        if(r()<.84)box(x-lot.lot*.5,.1,zz,.18,1.25,span,0x8d775d,0,2)
        if(span>12&&r()<.47){
          const sx=x-lot.lot*.25,sz=b.z+dir*3.3
          box(sx,.095,sz,4,2.42,4.3,0xb49b7c,12,1)
          make('gable',sx,2.51,sz,4.4,1.28,4.75,0x675549,3,1)
        }
        if(r()<.24&&span>14){
          pad(x,.13,back-dir*5,6.5,8,0xd3c8ae,6,1)
          pad(x,.154,back-dir*5,4.6,6.5,0x55939f,0,1)
        }else if(r()<.73)tree(x+r()*6-3,zz,7+r()*8,r,r()<.24,.1,0)
      }
    }
    if(!homes){
      const left=west(.5),right=east(.5)
      pad((left+right)/2,.128,b.z,right-left-6,6.78,0x77746d,6,0)
      for(let x=left+18;x<right-17;x+=8)if(r()<.57)car(x,b.z+1.73,pi/2,r,.14,1)
    }
    for(const edge of [west,east]){
      for(let i=12;i<depth-13;i+=10+6*r())if(r()<.81)
        tree(edge(i/depth)+(edge===west?9.89:-9.89),a.z+i,7+r()*8,r,false,.16,0)
    }
  }
  for(const {node,building:h} of p.villages){
    const r=dice(h.seed)
    box(h.x,.05,h.z,h.w,h.h,h.d,hue(r,'cladding'),12)
    make('hip',h.x,h.h,h.z,h.w+.7,3.9,h.d+.6,0x704f41,3)
    strip(node,h,3.3,.13,0xb9a98a,6)
    for(let n=0;n<7;n++)tree(h.x+15+r()*14,h.z+r()*18,9+r()*9,r,false,0,0)
  }
  for(const b of blocks){
    group++
    const [a,c,d,e]=b.corners,r=dice(b.seed)
    const left=Math.max(a.x,e.x)+14,right=Math.min(c.x,d.x)-14
    const x=(left+right)/2,w=right-left,z=b.z,depth=d.z-a.z-27
    const green=b.zone==='wood'||b.zone==='green'||b.zone==='homes',field=b.zone==='field'
    const color=field?pick(r,[0xa9a467,0x87924f,0xa99763,0xab9356,0x828c54,0x738648]):green?pick(r,[0x788b4a,0x7e924e,0x899c5e,0x859959]):
      b.zone==='works'||b.zone==='port'?0x747572:b.zone==='rail'?0x677248:pick(r,[0x969389,0xa49f96,0x918e84])
    land(a.x,c.x,d.x,e.x,a.z,d.z,.06,color,field?8:green||b.zone==='rail'?4:6)
    if(b.parcels.length)gardens(b,a,c,d,e)
    if(b.zone==='wood'){
      for(let k=0;k<Math.min(230,w*depth/109);k++){
        const t=.095+.81*r(),z=mix(a.z,d.z,t)
        tree(mix(a.x,e.x,t)+14+r()*(c.x-a.x-28),z,7+14*r(),r,r()<.55,.11,k%3?1:0)
      }
      continue
    }
    if(b.zone==='civic')civic(x,z,w,depth)
    if(field)farm(x,z,w,depth,b,r)
    if(b.zone==='green')park(b,x,z,w,depth,r)
    if(['port','works'].includes(b.zone))works(b,x,z,w,depth,r)
    for(const parcel of b.parcels){
      if(parcel.zone==='homes')house(parcel,dice(parcel.seed))
      else cityBuilding(parcel,dice(parcel.seed))
    }
    if(b.zone==='rail'||b.zone==='field')continue
    for(const k of [-1,1]){
      const off=k*((k<0?a.z:d.z)-z)
      const av=p.bridges.includes(k<0?b.j:b.j+1)
      for(let i=6;i<w-2;i+=15+r()*7) {
        if(r()<.76&&b.zone!=='homes')tree(left+i,z+k*(off-(av?9.1:5.4)),6+r()*5,r,false,.2)
        if(r()<.61&&av)car(left+i,z+k*(off-6.2),pi/2*k,r,.18)
      }
    }
  }
  // The river is cut out of a continuous floodplain. Bridges share endpoints with quays.
  for(const s of [-1,1]){
    const line=banks.filter(b=>b.s===s)
    for(let k=0;k<=55;k++){
      const j=k<28?-16-k:16+k-28,z=j*185
      const x=p.center(z)+s*(p.width(z)+Math.max(0,z-2580)*.48)
      line.push({s,z,x,j})
    }
    line.sort((a,b)=>a.z-b.z)
    for(let k=1;k<line.length;k++){
      const a=line[k-1],b=line[k]
      const inCity=a.j>=-15&&b.j<=15
      const boundary=s*12000
      if(s>0)land(a.x,boundary,boundary,b.x,a.z,b.z,-.03,0x738253,20)
      else land(boundary,a.x,b.x,boundary,a.z,b.z,-.03,0x738253,20)
      strip(a,b,inCity?3:11,-4,inCity?0x979188:0x918767,6,0,inCity?4.18:3.98,0,1.3)
      if(!inCity)continue
      const A={x:a.x+s*4,z:a.z},B={x:b.x+s*4,z:b.z}
      strip(A,B,7,.094,0xc3baaa,6,0,0,0,1)
      if(s===1&&a.j>=3&&a.j<7)continue
      const len=b.z-a.z
      for(let i=0;i<len;i+=11.8){
        const x=mix(a.x,b.x,i/len),z=a.z+i
        if(!((p.bridges.includes(a.j)&&i<12)||(p.bridges.includes(b.j)&&len-i<12))){
          tree(x+s*(10+random()*8),z,6.3+random()*7.9,random,false,0,0)
          make('bin',x+s*5,.12,z+1.66,.56,1.02,.56,steel,0,3)
          make('bench',x+s*5,.14,z,2,.92,.76,steel,0,2,s*pi/2)
          if(i%23.6<1)make('lamp',x+s*2,.12,z,.88,5.1,1.1,0x636764,0,2,s*pi/2)
        }
      }
      if(s<0&&[-4,-1,3,4].includes(a.j)){
        for(let j=18;j<len-14;j+=32){
          const x=mix(a.x,b.x,j/len),z=a.z+j
          box(x+18,-2.86,z,39,.68,2.6,0xa68a65,0,1)
          const berthRng=dice(seed+Math.round(z*7))
          for(let n=0;n<4;n++){
            const mesh=pick(berthRng,['skiff','yawl','runabout','yawl','launch'])
            const paint=pick(berthRng,[0x33747e,0xb65d40,0x163b62,0xe5d6bb,0xcca359])
            if(mesh==='launch')make(mesh,x+12+n*6,waterLevel-.32,z+6.25,3.4,2.6,8.5,paint,0,1)
            else make(mesh,x+12+n*6,waterLevel,z+(mesh==='yawl'?8.7:6.36),1,1,1,paint,0,1,pi)
          }
        }
      }
    }
  }
  makeFleet(p).moor(make)
  // Embankments bridge the exact riverbank to the shared mooring line.
  for(const dock of [freight,passenger]){
    for(let j=dock.j0;j<dock.j1;j++){
      const a=banks.find(b=>b.s===1&&b.j===j),b=banks.find(n=>n.s===1&&n.j===j+1)
      const u={x:dock.edge(a.z),z:a.z},v={x:dock.edge(b.z),z:b.z}
      land(u.x,a.x+1,b.x+1,v.x,a.z,b.z,.154,0x9e9e98,6)
      strip(u,v,1.1,-4.28,0x8b8374,6,0,4.55,0,.4)
      for(const [q,n] of [[u,a],[v,b]])strip(q,n,1,-4.23,0x807b6c,6,0,4.4)
      for(let k=0;k<11;k++){
        const z=mix(a.z,b.z,(k+.5)/11)
        make('drum',dock.edge(z)+.45,.28,z,.61,.46,.61,0xc79335,0,2)
      }
    }
  }
  function along(dock,across,fore){
    const c=Math.cos(dock.yaw),s=Math.sin(dock.yaw)
    return [dock.edge(dock.z)+across*c-fore*s,dock.z+across*s+fore*c]
  }
  // The two active gantries reach across the cargo holds, never the bridge
  // or radar mast. The other pair work the adjacent empty berths.
  for(const offset of [-145,-23,16,145]){
    const crane=(u,y,v,w,h,d,c,detail=0)=>{
      const [x,z]=along(freight,u,offset+v)
      box(x,y,z,w,h,d,c,0,detail,freight.yaw)
    }
    for(const u of [3,19])for(const v of [-6,6]){
      crane(u,.16,v,1.8,24,1.8,0xc77738)
      crane(u,.28,v,2.4,1.7,4.2,steel,1)
    }
    for(const u of [3,19])crane(u,22.8,0,1.92,1.32,14,0xd58638)
    crane(1,24,0,56,2.4,5,0xd58638)
    crane(22,26,0,6,7,5,0xc97c32)
    crane(0,24,0,5,3.5,5,0x424d53,1)
    for(const u of [-19,9]){
      const [x,z]=along(freight,21,offset),[x2,z2]=along(freight,u,offset)
      strip({x,z},{x:x2,z:z2},.54,32,cream,0,1,.46,-6)
    }
    for(const v of [-4,4])crane(-15,16,v,.16,8,.16,steel,1)
    crane(-15,16,0,2.6,.79,10,0xdb8a29,1)
  }
  const forecourt=dice(seed^911)
  for(const i of [-1,1]){
    const a=passenger.yaw
    const [x,z]=along(passenger,29,i*43)
    box(x,.155,z,22,9.25,81,0x7294a4,2,0,a)
    box(x,9.41,z,25,.67,84,cream,0,0,a)
    for(const k of [-1,1]){
      const [u,v]=along(passenger,29+k*4.9,i*43)
      box(u,10.08,v,7,.35,71,0x5d8397,2,1,a)
    }
    const [u,v]=along(passenger,7,i*36)
    box(u,7.83,v,23.4,2.88,4.1,0x617980,14,1,a)
    box(u,10.71,v,23.8,.39,4.36,cream,0,1,a)
    for(let k=0;k<3;k++){
      const [bx,bz]=along(passenger,45,i*(20+19*k))
      make('coach',bx,.19,bz,2.6,3.22,12.04,k%2?0xc36741:0x326572,0,1,a)
    }
    const [dx,dz]=along(passenger,22,i*119)
    const j=i<0?12:14
    const b=banks.find(b=>b.j===j&&b.s===1)
    const at=clamp((dz-b.z)/(passenger.z-b.z),0,1)
    const onRoad=mix(b.x,banks.find(b=>b.j===13&&b.s===1).x,at)+34
    pad((dx+onRoad)/2,.187,dz,onRoad-dx,10,asphalt,6)
    // The turnaround is tied to the surveyed road. A service lane follows
    // the quay and reaches the passenger drop-off and long-stay car park.
    const [cx,cz]=along(passenger,45,i*45)
    pad(cx,.18,cz,10,92,asphalt,6,0,a)
    const cap=Math.floor((p.zOf.get(14)-p.zOf.get(12))/2)-26
    const [ux,uz]=along(passenger,22,i*cap)
    strip({x:dx,z:dz},{x:ux,z:uz},7,.19,asphalt,6)
    for(let r=140;r<=cap-6;r+=16){
      const [mx,mz]=along(passenger,35,i*r)
      pad(mx,.186,mz,37,15,asphalt,6,0,a)
      for(const side of [-1,1])for(let n=0;n<9;n++){
        const [bx,bz]=along(passenger,28+2.93*n,i*r+side*5)
        pad(bx,.212,bz,.12,4.8,cream,0,1,a)
        if(n<8&&forecourt()<.66)car(bx+1.46*Math.cos(a),bz+1.46*Math.sin(a),a+(side===1?pi:0),forecourt,.21,1)
      }
    }
    for(let r=10;r<cap;r+=19){
      const [tx,tz]=along(passenger,9,i*r)
      if(r<20||r>55){
        make('planter',tx,.2,tz,3.9,.74,3.8,cream,0,1,a)
        tree(tx,tz,4.5+forecourt()*2,forecourt,false,.84,1)
      }
      const [lx,lz]=along(passenger,4,i*r)
      make('lamp',lx,.18,lz,1.14,7,1.32,steel,0,1,a)
    }
    const [px,pz]=along(passenger,45,i*78)
    strip({x:dx,z:dz},{x:px,z:pz},10,.198,asphalt,6)
  }
  for(const {x,z,s} of ferryStops){
    box(x+12*s,-3.6,z,24,2.82,15,concrete,6)
    box(x+2*s,-.79,z,4,.44,14,0xe6b33f)
    box(x+14*s,-.8,z,12,4.8,10,0x7298aa,14,1)
    box(x+14*s,4,z,15,.32,13,0x2d777d)
    strip({x:x+20*s,z},{x:x+31*s,z},6,-.76,concrete,6,1,.18,.79)
    for(const dz of [-8,8])make('drum',x+s,-3.95,z+dz,.67,5.5,.67,steel,0,1)
  }
  pad(0,waterLevel,0,23000,22000,0x34616c,10)
  for(const e of edges.values()){
    const {a,b,w,kind}=e
    const bridge=kind==='bridge',main=w>10, len=Math.hypot(b.x-a.x,b.z-a.z)
    const ang=-Math.atan2(b.x-a.x,b.z-a.z),nx=Math.cos(ang),nz=Math.sin(ang)
    strip(a,b,w+4.8,bridge?-1.48:.127,0xb5b2a9,6,0,bridge?1.62:0,0,bridge?0:4)
    strip(a,b,w,main?.169:.155,asphalt,5,0,0,0,.1)
    if(bridge) {
      const signature=a.j===2
      for(let i=6;i<len-5;i+=12)for(const k of [-1,1])box(a.x+i,1.08,a.z+k*9,.9,.42,.48,0xffc68c,11)

      for(const k of [-1,1]){
        box((a.x+b.x)/2,.18,a.z+k*9.2,len,.97,.42,cream)
        box((a.x+b.x)/2,-2.29,a.z+k*7.7,len,1.14,.72,steel)
      }
      // Downstream freight crossings depicted with the lift deck lowered.
      // Clearance is restored by a vertical lift between the paired towers.
      if(a.j>=7){
        const mid=(a.x+b.x)/2
        const frame=0x42676d
        for(const side of [-1,1]){
          const u=mid+side*41
          box(u,-4,a.z,8,4.22,25,concrete)
          box(u,45,a.z,8.4,3.2,24,frame)
          box(u,48.2,a.z,6.5,2.6,12,cream,14)
          for(const dir of [-1,1]){
            const z=a.z+10.4*dir
            for(const x of [u-3,u+3])box(x,.16,z,1.4,45,1.48,frame)
            box(u,31,z,3.6,10.4,1.48,steel)
            for(let m=0;m<6;m++){
              const sign=m%2?1:-1
              strip({x:u-3*sign,z},{x:u+3*sign,z},.82,.22+m*7.5,frame,0,1,.82,7.5)
            }
            box(u-side*4.2,3.79,z,.23,42,.32,steel,0,1)
            box(u,48.3,z,.4,.56,.5,0xe34927,11,1)
          }
        }
        for(const d of [-1,1]){
          const z=a.z+9.61*d
          box(mid,5.2,z,74,.76,.76,frame)
          for(let k=0;k<16;k++){
            const x=mid-37+k*4.625
            strip({x,z},{x:x+4.625,z},.57,k%2?5.25:.39,frame,0,1,.61,k%2?-4.86:4.86)
          }
        }
      }
      for(const t of [.22,.78]){
        const x=mix(a.x,b.x,t),z=a.z
        box(x,-4,z,6,4,19,0xa09f97)
        if(signature) {
          for(const v of [-1,1]){
            const sz=z+v*8.36
            box(x,0,sz,3.74,54,2.3,cream)
            for(const dir of [-1,1]) for(let k=1;k<=9;k++){
              const h=24+k*3.19
              strip({x,z:sz},{x:x+dir*k*len*.023,z:sz},.24,h,0xf4f0e5,0,0,.34,1-h)
            }
          }
          box(x,46,z,3.9,2.1,17,cream)
          box(x,17,z,3.4,2.4,17,cream)
        }
      }
    }
    if(main||len>118){
      for(const k of [-1,1])for(let u=17;u<len-10;u+=38){
        make('lamp',mix(a.x,b.x,u/len)+nx*k*(w/2+1),.17,mix(a.z,b.z,u/len)+nz*k*(w/2+1),1.3,8.3,2.2,steel,0,2,ang+k*pi/2)
      }
    }
  }
  for(const n of p.nodes.values()){
    if(n.i===99){make('drum',n.x,.105,n.z,10.7,.033,10.7,0x9d9c8f);make('drum',n.x,.141,n.z,6,.021,6,asphalt);continue}
    const main=p.bridges.includes(n.j),q=[0,3,6,10].includes(n.i)
    const w=q?15:n.i>11?6:7.5,d=main?15:Math.abs(n.j)>11?6:7.5
    pad(n.x,.19,n.z,w+.34,d+.34,asphalt,0)
    if((q||main)&&n.links.length>=3){
      for(const id of n.links){
        const to=p.nodes.get(id),dx=to.x-n.x,dz=to.z-n.z
        const h=dz===0, len=Math.hypot(dx,dz), offset=(h?w:d)/2+2.14
        pad(n.x+dx*offset/len,.205,n.z+dz*offset/len,(h?d:w)-.66,2.75,0xcfcdbf,15,2,-Math.atan2(dx,dz))
      }
      for(const s of [-1,1]){
        const x=n.x+s*(w/2+1),z=n.z+s*(d/2+1)
        box(x,.22,z,.16,5.6,.16,steel,0,2)
        box(x,4.31,z,.45,1.28,.48,0x363538,0,2)
        box(x,4.47,z-s*.25,.21,.21,.06,0x67d589,11,2)
      }
    }
  }
  // Reserved rail easement. Elevated tracks and stops clear all cross streets.
  for(let k=1;k<rail.length;k++){
    const a=rail[k-1],b=rail[k],dx=b.x-a.x,dz=b.z-a.z
    const len=Math.hypot(dx,dz),ang=-Math.atan2(dx,dz)
    const station=[-14,-2,6,13].includes(a.j)
    strip(a,b,11,7.39,0x8d897f,6,0,1.5,0,2)
    if(!station){
      for(let t=.2;t<1;t+=.41)make('gantry',a.x+t*dx,8.96,a.z+t*dz,11.21,6.92,1.29,steel,0,2,ang)
      for(const s of [-1,1])strip({x:a.x+s*2.53,z:a.z},{x:b.x+s*2.53,z:b.z},.066,14.22,steel,0,2,.058)
    }
    for(let i=12;i<len;i+=31){
      box(a.x+dx*i/len,.12,a.z+dz*i/len,3.4,7.42,2.6,0xa29e93,6,0,ang)
    }
    for(const dir of [-1,1]){
      const u=dir*2.52
      strip({x:a.x+u,z:a.z},{x:b.x+u,z:b.z},4.91,8.93,0x72655b,7)
      if(station){
        const x=(a.x+b.x)/2+dir*8.62,z=(a.z+b.z)/2
        box(x,0,z,8,9.63,len-24,0xc0b9a9,14,0,ang)
        box(x,14,z,10,.52,len-29,0x698489,0,0,ang)
        for(let t=.19;t<.86;t+=.12)box(mix(a.x,b.x,t)+dir*8.62,9.61,mix(a.z,b.z,t),.33,4.4,.33,steel,0,1)
        pad(x+dir*24,.16,z,20,len-19,asphalt,17,0,ang)
        const entry={x:x+dir*24,z}
        const endpoint={x:b.x+dir*32,z:b.z}
        strip(entry,endpoint,6.4,.166,asphalt,6)
        box(x+dir*6.8,.12,z,6,5,24,0xc8ae8d,14,0,ang)
        box(x+dir*7.5,5.12,z,9,.57,26,0x536675,0,0,ang)
        for(let i=0;i<7;i++) tree(x+dir*(41+random()*7),z+(i-3)*9.2,9+random()*5,random,false,.1,0)
        for(let n=1;n<(len-20)/6;n++){
          const u=(n+.5)*3
          const side=n%3===0?-1:1
          car(x+dir*24+u*Math.sin(ang)+side*7.1*Math.cos(ang),z-u*Math.cos(ang)+side*7.1*Math.sin(ang),ang+pi/2,dice(k*107+n*17+dir),.18)
        }
      }else{
        for(let t=.08;t<.99;t+=.15)tree(mix(a.x,b.x,t)+dir*(16+random()*15),mix(a.z,b.z,t),7+random()*13,random,true)
      }
    }
  }
  // Each district owns the same objects at every distance. The final tier
  // contains small objects that would fall below a pixel from the air.
  return {p,parts}
}
