import districtData from '../research/layouts.json' with {type:'json'}
import {mix,dice,clamp} from './plan.mjs'
import {stops} from './land.mjs'
import {roadGrade,railGrade} from './crossings.mjs'
import {waterLevel} from './marine.mjs'

export function districts(p,land,parts){
  const towns=[],buildings=[],paths=[],connections=[],crossWater=[]
  const {ground}=land
  const linen=0xe1dbc6,iron=0x45545a,pave=0x555960,light=0xd4c7ad
  const pi=Math.PI
  const lerp=(a,b,t)=>({x:mix(a.x,b.x,t),z:mix(a.z,b.z,t)})
  const delta=(a,b)=>Math.hypot(b.x-a.x,b.z-a.z)
  const offset=(a,theta,x,z)=>({x:a.x+Math.cos(theta)*x-Math.sin(theta)*z,z:a.z+Math.sin(theta)*x+Math.cos(theta)*z})
  let rnd=dice(p.seed)
  const choose=arr=>arr[Math.floor(rnd()*arr.length)]
  function part(mesh,at,y,w,h,d,c,m=0,level=0,a=0,slope=0){
    parts.push({mesh,x:at.x,y,z:at.z,w,h,d,c,m,level,a,l:0,r:0,slope,q:rnd(),group:0})
  }
  function line(a,b,w,y,end,c,m=0,h=0,detail=0,extra=0){
    if((m===5||m===7)&&Math.abs(end-y)>delta(a,b)*(m===7?railGrade:roadGrade)+1e-6)
      throw Error("Regional alignment exceeds grade limit")
    part(h?'block':'surface',lerp(a,b,.5),y,w,h||1,delta(a,b)+extra,c,m,detail,-Math.atan2(b.x-a.x,b.z-a.z),end-y)
  }
  function tree(at,y,size,s,level=1){
    let type='crown',color=choose([0x77914f,0x53763f,0x466338,0x36543b,0x657d47])
    if(s.geo==='desert'||s.geo==='beach'&&rnd()<.55){type='fanpalm';color=0x638144}
    if(s.geo==='snow'||s.geo==='mountains'||s.geo==='hills'&&rnd()<.54){
      type='spruce';color=choose(s.geo==='snow'?[0x8a9c96,0xc7d8d3,0x537169]:[0x2f5443,0x3a5941,0x234d40])
    }
    const w=size*(type==='spruce'?.42:.72)
    part(type,at,y,w,size,w,color,9,level,rnd()*pi)
  }
  const bricks=[0xa05c42,0xbc7961,0x945d4c,0xc78d6f,0xa6725c]
  const lime=[0xe7d6bd,0xcdbda3,0xc2c1b4,0xe5e0d3,0xb5b5ae,0xaba394]
  const terra=[0xb76544,0x894536,0xbb6245,0xce7950,0x975043]
  const slate=[0x535d63,0x616162,0x4c4f52,0x777577]
  const honey=[0xf0d5ac,0xd6ac7c,0xc78655,0xe5b47d,0xc7956c]
  const glaze=[0x63959a,0x6d8792,0x48727c,0x6e8eaf,0x456e86]
  function town(s){
    rnd=dice(p.seed^Math.imul(s.i,21859))
    const id=s.family
    const snow=s.geo==='snow',sand=s.geo==='desert',steep=s.geo==='mountains'
    const sunny=s.geo==='beach'||s.geo==='islands'||steep
    const city={s,roads:[],nodes:new Map(),buildings:[],blocks:[],attractions:[],trees:0}
    towns.push(city)
    const at=(u,v)=>({x:s.x+u,z:s.z+v})
    const elev=a=>s.y+s.grade*(a.z-s.z)
    const vegetation=(a,h)=>{tree(a,elev(a),h,s);city.trees++}
    function road(a,b,w=8,mode='street'){
      const y=elev(a),end=elev(b)
      for(const n of [a,b]){
        const key=n.x.toFixed(3)+','+n.z.toFixed(3)
        if(!city.nodes.has(key))city.nodes.set(key,{...n,degree:0,links:[]})
        n.key=key
        city.nodes.get(key).degree++
      }
      city.nodes.get(a.key).links.push(b.key);city.nodes.get(b.key).links.push(a.key)
      const edge={a,b,w,mode,y:y+.25,end:end+.25}
      city.roads.push(edge)
      const lane=w<6,arterial=w>12
      const shoulder=snow?0xd6dbd9:sand?0xdab78a:0xb2aea2
      line(a,b,w+(lane?1.1:4.5),y+.128,end+.128,shoulder,6,0,0,w)
      const rise=arterial?.24:lane?.174:.205
      line(a,b,w,y+rise,end+rise,lane?0x9d9081:pave,lane?6:5,0,0,w*.95)
      if(!lane)paths.push({...edge,kind:'car',site:s.i,t:rnd(),speed:7+rnd()*6,len:delta(a,b),paint:choose([0xddd6c8,0x305674,0xa44429,0xeac581,0x657273])})
      if(!lane&&rnd()<.75){
        const angle=Math.atan2(b.z-a.z,b.x-a.x)
        for(let k=16;k<delta(a,b)-10;k+=37){
          const q=offset(lerp(a,b,k/delta(a,b)),angle,0,w*.5+1.3)
          part('lamp',q,elev(q)+.12,1.2,7,1.17,iron,0,2,angle)
        }
      }
    }
    function block(a,angle,w,d,floors,style='flat',color=null,step=0){
      const h=floors*(style==='tower'?3.5:3.19),rise=Math.abs(s.grade)*(Math.abs(w*Math.sin(angle))+Math.abs(d*Math.cos(angle)))
      const base=elev(a)+.17+.5*rise+step
      const plinth=rise+.19
      const tower=style==='tower',house=style==='gable'||style==='hip'
      const facade=color??choose(sand?honey:tower?glaze:id==='lane_grid'?bricks:lime)
      const roof=snow?0xe9edf1:choose(sunny||sand?terra:slate)
      const lot={x:a.x,z:a.z,w,d,a:angle,h,base,top:base+h+(house?4:2),style,site:s.i}
      buildings.push(lot);city.buildings.push(lot)
      if(!step)part('block',a,base-plinth,w+.26,plinth,d+.26,0x968e82,6,0,angle)
      part('block',a,base,w,h,d,facade,tower?2:house?12:style==='arcade'?19:id==='lane_grid'?1:19,0,angle)
      if(house){
        part(style,a,base+h,w+.86,snow?4:3.19,d+1,roof,3,0,angle)
        if(rnd()<.61)part('block',offset(a,angle,.25*w,.17*d),base+h,1,3.8,1.26,0x965f4e,1,1,angle)
      }else{
        part('block',a,base+h,w+.44,.51,d+.44,snow?0xedf0ee:sand?0xdfbd93:linen,6,0,angle)
        if(w>9&&d>9)part('roofplant',a,base+h+.51,w-.4,1.5,d-.4,facade,0,1,angle)
        if(tower&&floors>24){
          part('block',a,base+h+.5,w*.64,4.9,d*.67,iron,2,0,angle)
          if(rnd()<.38)part('spire',a,base+h+5.4,1.7,15,1.7,linen,0,0,angle)
          lot.top+=19
        }
      }
      if(style==='arcade'){
        const q=offset(a,angle,0,d*.5+1.4)
        part('arcade',q,base,w,4.3,2.6,facade,0,1,angle)
      }else if(style==='shop'||style==='podium'){
        part('block',offset(a,angle,0,d*.5+.12),base,w-.23,3.2,.36,0x4d6a71,14,1,angle)
        part('awning',offset(a,angle,0,d*.5+1.2),base+2.9,w*.85,.76,2.2,choose([0x28746f,0xb45232,0xd99f46]),0,2,angle)
      }else if(!step&&w>5){
        part(house?'porch':'lobby',offset(a,angle,0,d*.5+.75),base,Math.min(4.2,w*.55),2.98,1.55,linen,0,2,angle)
      }
      if((style==='slab'||tower&&id==='terraced_towers'||steep)&&floors>=3){
        for(let j=2;j<floors;j+=tower?3:2)part('balustrade',offset(a,angle,0,d*.5+.83),base+j*3.19,w*.82,1.8,1.7,linen,0,1,angle)
      }
      return lot
    }
    function green(c,x,z,amount,plaza=false){
      const y=elev(c)
      if(!s.grade){
        part('surface',c,y+.089,x,1,z,snow?0xe1ebea:plaza?0xc9bda9:sand?0xb69d61:0x859c61,plaza?6:4)
        for(const sign of [-1,1]){
          line(offset(c,0,-x*.5,-z*.4*sign),offset(c,0,x*.5,z*.4*sign),2.76,y+.105,y+.105,light,6)
        }
        if(plaza){
          part('drum',c,y+.117,11,1.17,11,0xe6dac0)
          part('drum',c,y+1.29,9,.12,9,0x4c9b9c)
          part('spire',c,y+1.4,1.4,5,1.4,linen)
          city.attractions.push({type:'market square',...c})
        }
      }
      for(let i=0;i<amount;i++){
        const a=offset(c,0,(rnd()-.5)*x*.88,(rnd()-.5)*z*.88)
        if(Math.hypot(c.x-a.x,c.z-a.z)>7)vegetation(a,6+rnd()*9)
      }
    }
    // Street-front parcels are tested against every edge of the convex
    // block, including diagonal cut-throughs. A pinched remnant stays open.
    function fits(poly,a,angle,w,d,margin){
      for(let i=0;i<poly.length;i++){
        const u=poly[i],v=poly[(i+1)%poly.length],len=delta(u,v)
        const nx=(u.z-v.z)/len,nz=(v.x-u.x)/len
        const ux=nx*Math.cos(angle)+nz*Math.sin(angle)
        const uz=nz*Math.cos(angle)-nx*Math.sin(angle)
        if(nx*(a.x-u.x)+nz*(a.z-u.z)-Math.abs(ux)*w*.5-Math.abs(uz)*d*.5<margin)return false
      }
      return true
    }
    function frontage(poly,k,density,commercial=false,depth=17,margin=10){
      const a=poly[k],b=poly[(k+1)%poly.length]
      const theta=Math.atan2(b.z-a.z,b.x-a.x),len=delta(a,b)
      const pitch=steep?12:id==='lane_grid'?10:commercial?15:density>.59?26:21
      const n=Math.max(1,Math.floor((len-18)/pitch))
      const lot=(len-18)/n
      for(let l=0;l<n;l++){
        if(!commercial&&rnd()>.85+.14*density)continue
        const detached=!commercial&&density<.54&&id!=='lane_grid'
        const w=Math.min(42,lot*(detached?.68:steep?.98:.94)),d=depth*(.72+.27*rnd())
        const pos=offset(a,theta,9+(l+.5)*lot,margin+2+d*.5+(detached?2:0))
        if(!fits(poly,pos,theta,w,d,margin-.2))continue
        const high=density>.81&&['station_chain','survey_grid','basin_corridors','stitched_grids'].includes(id)&&rnd()<.36
        const floors=high?Math.floor(7+density*(5+rnd()*(id==='stitched_grids'?13:25))):detached?1+Math.floor(rnd()*2):Math.floor(2+density*4+rnd()*3)
        const style=high?'tower':commercial?'shop':detached||snow?choose(['gable','hip']):steep?'slab':'flat'
        block(pos,theta+pi,w,d,floors,style)
        if(detached||rnd()<.55)vegetation(offset(pos,theta,w*.32,d*.5+3.4),6+7*rnd())
        if(detached&&w>=11){
          const drive=offset(pos,theta,w*.27,-d*.5-3.5)
          part('saloon',drive,elev(drive)+.1,1.9,1.5,4.3,choose([iron,linen,0xb46e44]),0,2,theta)
        }
      }
    }
    function regular(c,w,d,density,col,row){
      if(id==='courtyard_blocks'){
        if(rnd()<.093){green(c,w-22,d-22,20,true);return}
        const x=w*.5-19,z=d*.5-19,f=3+Math.floor(rnd()*4)
        for(const k of [-1,1]){
          const a=offset(c,0,0,k*z)
          if(k===1){
            for(const l of [-1,1])block(offset(a,0,l*(x*.5+5),0),0,x-1,14,f,'arcade')
          }else block(a,pi,2*x+12,14,f,'arcade')
          block(offset(c,0,k*x,0),-k*pi*.5,2*z-15,14,f-1,'flat')
        }
        green(c,2*x-20,2*z-20,7,rnd()<.23)
        if(rnd()<.42)block(offset(c,0,0,-z+15),0,18,12,2,'flat')
      }else if(id==='garden_estates'){
        green(c,w-26,d-26,31)
        if((col===0&&row===0)||rnd()<.2){
          block(c,0,w*.69,34,3,'arcade')
          city.attractions.push({type:'school',...c})
        }else{
          const tone=choose([0xe5e2d5,0xe9dabb,0xc7d6cc,0xe6c7b4])
          for(const k of [-1,1]){
            block(offset(c,0,k*(w*.5-28),0),k*pi/2,d*.52,24,8+Math.floor(19*rnd()),'slab',tone)
            const count=rnd()<.5?2:1
            for(let j=0;j<count;j++)block(offset(c,0,(j-(count-1)*.5)*43,k*(d*.5-30)),k>0?pi:0,29,27,9+Math.floor(rnd()*17),'slab',tone)
          }
        }
      }else if(id==='terraced_towers'){
        if(rnd()<.18){green(c,w*.72,d*.69,19);return}
        const weight=Math.exp(-((col*.23)**2+(row*.41)**2))
        if(rnd()>weight+.39){
          for(let k=-1;k<=1;k++)block(offset(c,0,k*39,0),0,28,46,3+Math.floor(rnd()*7),'slab')
          return
        }
        const floors=2+Math.floor(rnd()*4),base=block(c,0,w-27,d-26,floors,'podium')
        const n=w>140&&rnd()<.63?3:2
        const tint=choose([...glaze,...lime])
        for(let i=0;i<n;i++){
          const a=offset(c,0,(i-(n-1)*.5)*(w-35)/n,0)
          const towerHeight=12+Math.floor(rnd()*23+weight*27)
          const width=Math.min(21+12*rnd(),(w-49)/n)
          const mass=block(a,0,width,d*.46,towerHeight,rnd()<.48?'tower':'slab',tint,base.h+.56+Math.abs(s.grade)*(d*.54-26)*.5)
          if(towerHeight>35&&rnd()>.45)part('block',a,mass.top-1,width*.79,9,d*.37,tint,2)
        }
        city.attractions.push({type:'shared podium',...c})
      }
    }
    // Each plan uses one set of corners for buildings, routes and road
    // intersections. A survey can bend at a seam or track a contour.
    const opts=districtData.families[id].parameters
    function layout(n,m,pitch,depth,warp=(u,v)=>[u,v]){
      const grid=[]
      const coord=(i,j)=>grid[j][i]
      const shift=rnd()*pi
      const phase=dice(p.seed+s.i*934)()
      const occupied=(i,j)=>{
        if(i<0||j<0||i>=n||j>=m)return false
        const x=(i+.5)*2/n-1,z=(j+.5)*2/m-1
        if((i===n/2||i===n/2-1||j===m/2||j===m/2-1))return true
        const rim=.09*Math.cos(i*1.23+shift)+.084*Math.sin(j*2.09+phase*6)
        if(id==='high_streets'||id==='station_chain'||id==='basin_corridors'){
          const hub=Math.min(1,Math.abs(Math.cos(x*4.59)))
          return Math.abs(z)<.37+.56*hub+rim-.18*x*x
        }
        if(id==='terraced_towers')return z>.26*Math.sin(x*6+shift)-.68&&z<.84+rim
        return x*x+z*z<.94+rim+.12*Math.cos(shift+x*4+z*2)
      }
      for(let j=0;j<=m;j++){
        grid.push([])
        for(let i=0;i<=n;i++){
          const x=(i-n/2)*pitch,z=(j-m/2)*depth
          const [u,v]=warp(x,z,i,j,shift)
          const a=at(u,v)
          grid[j].push(a)
          const main=i===n/2||i%5===0
          let width=j===m/2||j%6===0?16:8
          if(id==='lane_grid'&&j%2)width=opts.mainLaneM[0]+1
          if(id==='station_chain'&&j===m/2)width=17
          if(i&&(occupied(i-1,j)||occupied(i-1,j-1)))road(coord(i-1,j),a,width,width<6?'lane':'street')
          if(j&&(occupied(i,j-1)||occupied(i-1,j-1)))road(coord(i,j-1),a,main?15:8)
        }
      }
      for(let j=0;j<m;j++)for(let i=0;i<n;i++){
        if(!occupied(i,j))continue
        const col=i-n/2,row=j-m/2
        const poly=[coord(i,j),coord(i+1,j),coord(i+1,j+1),coord(i,j+1)]
        const [a,b,c,d]=poly,centre=lerp(a,c,.5)
        const x=centre.x-s.x,z=centre.z-s.z
        const spacing=id==='basin_corridors'?1470:id==='high_streets'?1120:990
        const hubs=['station_chain','high_streets','basin_corridors'].includes(id)?[-spacing,0,spacing]:[0]
        const distance=Math.min(...hubs.map(k=>Math.hypot(x-k,z*(hubs.length===3?1.65:1))))
        const density=clamp(1.09-distance/(hubs.length===3?608:850)+(rnd()-.5)*.16,.12,1)
        city.blocks.push({poly,density})
        // Gardens, civic paving and industrial yards replace the older field
        // cover only within the occupied patch. The survey remains outside.
        const ink=snow?choose([0xd4dee6,0xebece8]):sand?choose([0xc7a779,0xccb287]):
          density>.52||id==='lane_grid'||id==='terraced_towers'?choose([0xa49f94,0xa09d94,0x9d998f]):choose([0x78875b,0x81905b,0x8c9b67])
        if(a.z===b.z&&d.z===c.z){
          const base=lerp(a,b,.5)
          part('surface',{x:base.x,z:(a.z+d.z)/2},elev(a)+.055,b.x-a.x,1,d.z-a.z,ink,6,0,0,elev(d)-elev(a))
          const bed=parts.at(-1)
          bed.l=d.x-a.x;bed.r=c.x-b.x
        }
        if(rnd()<.18&&id!=='garden_estates'&&id!=='courtyard_blocks'&&id!=='lane_grid'){
          for(let k=1;k<7;k++){
            const spot=lerp(a,b,k/7)
            vegetation(offset(spot,0,0,9.6),6+4*rnd())
          }
        }
        if(['garden_estates','terraced_towers','courtyard_blocks'].includes(id)){
          regular(centre,pitch,depth,density,col,row)
          continue
        }
        const boulevard=id==='boulevard_cuts',survey=id==='survey_grid'
        const diag=(boulevard||survey)&&col===row
        const rev=(!diag&&boulevard&&col===-row-1)
        if(diag||rev){
          const [u,v,w,t]=rev?[b,c,d,a]:poly
          road(u,w,boulevard?opts.avenueWidthM[0]+4:16,'avenue')
          for(const wedge of [[w,u,v],[u,w,t]]){
            const angle=Math.atan2(wedge[1].z-wedge[0].z,wedge[1].x-wedge[0].x)
            const place=offset(lerp(wedge[0],wedge[1],.5),angle,0,25)
            block(place,angle+pi,boulevard?53:31,14,4+Math.floor(4*rnd()),'arcade')
            for(const r of [-1,1])vegetation(offset(place,angle,12*r,14),9)
          }
          continue
        }
        if((id==='survey_grid'&&col===-2&&Math.abs(row)<3)||rnd()<.057||id==='high_streets'&&distance>762&&rnd()<.75){
          green(centre,pitch*.69,depth*.63,18,density>.63)
          continue
        }
        if(id==='station_chain'&&Math.abs(row+.5)<1&&Math.abs(x-Math.round(x/spacing)*spacing)<95){
          green(centre,pitch*.76,depth*.75,10,true)
          continue
        }
        if(id==='basin_corridors'&&Math.abs(row)>3&&rnd()<.42){
          const plant=offset(centre,0,0,-9)
          const warehouse=block(plant,0,pitch*.69,depth*.41,2,'flat',0xaab1bc)
          part('sawtooth',plant,warehouse.base+warehouse.h+.4,pitch*.69,3.1,depth*.41,0x889192,13)
          for(let k=-3;k<=3;k++)part('container',offset(centre,0,k*6,depth*.25),s.y+.2,12,2.6,2.48,choose(bricks),0,1,pi/2)
          continue
        }
        if(id==='lane_grid'){
          frontage(poly,0,density,j%2===0,13,8)
          frontage(poly,2,density,j%2===1,13,8)
          // A narrow mid-block service passage links both cross streets.
          const u=lerp(a,d,.5),v=lerp(b,c,.5)
          line(u,v,3.2,elev(u)+.18,elev(v)+.18,0x968b7f,6)
          for(let k=1;k<8;k++){
            const b=lerp(u,v,k/8)
            if(rnd()<.55)block(offset(b,0,0,6),pi,14,7,1+Math.floor(rnd()*2),'flat',choose(bricks))
          }
        }else{
          const highStreet=id==='high_streets'&&Math.abs(row+.5)<1
          const retail=highStreet||density>.68||id==='harbour_fingers'&&Math.abs(row+.5)<1
          frontage(poly,0,density,retail,steep?14:21)
          frontage(poly,2,density,retail,steep?14:21)
          if(steep){
            const stairs=lerp(a,b,.5),end=lerp(d,c,.5)
            for(let k=0;k<35;k++){
              const pos=lerp(stairs,end,.17+.66*k/34)
              if(k>11&&k<23)part('block',pos,elev(pos)-.23,3.4,.52,3.2,0xbdb5a4,6,1)
            }
          }
          for(let k=0;k<4;k++)vegetation(lerp(lerp(a,d,.5),lerp(b,c,.5),.16+rnd()*.68),6+rnd()*9)
        }
      }
      return grid
    }
    let g
    const between=key=>mix(...opts[key],rnd())
    switch(id){
      case 'survey_grid':
        g=layout(14,18,Math.min(159,between('longPitchM')),Math.min(93,between('shortPitchM')))
        break
      case 'lane_grid':
        g=layout(12,16,clamp(between('longPitchM'),164,191),85)
        break
      case 'stitched_grids':{
        // The east-side survey rotates into the old beach road. Its first
        // row of parcels absorbs the bearing mismatch.
        const skew=mix(.21,.36,rnd())
        g=layout(18,10,132,101,(x,z)=>[x+Math.max(0,x/1190)*z*skew,z-Math.max(0,x)*skew*.56])
        for(let i=1;i<18;i+=3){
          const a=g.slice().reverse().map(row=>row[i]).find(q=>q.key)
          if(!a)continue
          const b=at(a.x-s.x,1001+52*Math.sin(i))
          // The beach walk ends at a real raised viewing platform.
          const h=12
          for(let k=0;k<h;k++){
            const u=lerp(a,b,k/h),v=lerp(a,b,(k+1)/h)
            line(u,v,3.5,ground(u.x,u.z)+.7,ground(v.x,v.z)+.7,0x99795d,6,.3,1)
          }
          part('block',b,ground(b.x,b.z)+.3,11,1,9,0xb59265)
          part('parasol',b,ground(b.x,b.z)+1.3,4,3.3,4,0xc86635,0,1)
        }
        break
      }
      case 'harbour_fingers':{
        const west=layout(8,8,110,93,(u,v)=>[u-810,v])
        const east=layout(8,8,110,93,(u,v)=>[u+810,v])
        const l=west[4][8],r=east[4][0]
        for(const [a,dir] of [[l,-1],[r,1]]){
          const dock=at(dir*95,0),h=at(dir*128,0)
          const access=at(dir*266,0)
          line(a,access,12,8.21,8.21,pave,5,1)
          line(access,h,12,8.21,waterLevel+2.4,pave,5,1)
          line(h,dock,17,waterLevel+.5,waterLevel+.5,light,6,1.9)
          part('block',h,waterLevel+2.41,24,5,15,0x588292,14)
          part('trainhall',h,waterLevel+7.4,29,3,21,linen)
          city.attractions.push({type:'ferry landing',...h})
        }
        city.ferry=[l,r]
        paths.push({kind:'ferry',a:at(-75,0),b:at(75,0),site:s.i})
        g=west
        break
      }
      case 'hillside_steps':
        g=layout(18,10,117,94,(x,z,i,j,r)=>[x+z*.115,z+55*Math.sin(x*.0028+r)])
        break
      case 'terraced_towers':
        g=layout(16,10,151,96)
        break
      case 'high_streets':
        g=layout(26,10,123,102,(x,z,i,j,r)=>[x+z*.09,z+152*Math.sin(x*.0027+r)+34*Math.sin(x*.0069+r)])
        break
      case 'boulevard_cuts':
        g=layout(14,14,143,132)
        for(const k of [3,7,11]){
          const q=g[k][k]
          part('drum',q,s.y+.28,27,.42,27,light)
          part('drum',q,s.y+.72,16,.48,16,0x5c894b)
          part('spire',q,s.y+1.2,3.5,22,3.5,linen)
        }
        break
      case 'courtyard_blocks':
        g=layout(14,12,120,116)
        break
      case 'station_chain':{
        g=layout(24,12,123,107,(x,z,i,j,r)=>[x+Math.sin(z*.007)*46,z+Math.sin(x*.006+r)*38*Math.min(1,Math.abs(z)/115)])
        const a=g[6][0],b=g[6].at(-1)
        line(a,b,10.6,s.y+7.32,s.y+7.32,iron,6,1.4)
        for(const dir of [-1,1]){
          line(offset(a,0,0,dir*2.4),offset(b,0,0,dir*2.4),4.71,s.y+8.77,s.y+8.77,0x63605c,7)
        }
        for(let i=0;i<24;i++)for(const t of [.25,.75]){
          part('block',lerp(g[6][i],g[6][i+1],t),s.y,3,7.46,3,light)
        }
        for(const i of [4,12,20]){
          const c=g[6][i]
          for(const k of [-1,1]){
            part('block',offset(c,0,0,k*11),s.y,98,9.2,11,0x727676,14)
            part('block',offset(c,0,0,k*23),s.y,49,12,13,0x5c858b,2)
          }
          part('trainhall',c,s.y+9.2,127,13,35,0xadc9ca)
          city.attractions.push({type:'rail station',...c})
        }
        paths.push({kind:'train',a,b,site:s.i})
        break
      }
      case 'basin_corridors':
        g=layout(22,12,147,126,(x,z,i,j,r)=>[x+55*Math.sin(z*.005+r),z])
        break
      case 'garden_estates':
        g=layout(12,8,208,196)
        break
      default:throw Error('Missing family '+id)
    }
    const mid=g.length>>1
    city.gates={west:g[mid][0],east:g[mid].at(-1),north:g[0][g[0].length>>1],south:g.at(-1)[g[0].length>>1]}
    // Habitat extends up to the settled margin. A long shore promenade,
    // an orchard and the remnants of a windbreak make useful landmarks.
    if(id==='stitched_grids'||id==='terraced_towers'){
      const shore=id==='terraced_towers'?561:820,step=17
      const promenade=(u)=>at(u,shore+14*Math.sin(u*.004))
      for(let k=-70;k<70;k++){
        const a=promenade(k*step),b=promenade((k+1)*step)
        line(a,b,6,elev(a)+.3,elev(b)+.3,light,6,0,0,.47)
        vegetation(offset(a,0,0,-6),8+rnd()*8)
        if(k%3===0)part('bench',a,elev(a)+.34,1.97,.93,.72,linen,0,1)
        if(k%14===0){
          const address=[...city.nodes.values()].filter(q=>Math.abs(q.x-a.x)<115&&q.z<a.z).sort((a,b)=>b.z-a.z)[0]
          if(address)line(address,a,4,elev(address)+.21,elev(a)+.31,0xbaa482,6)
        }
      }
    }
    if(id==='courtyard_blocks'){
      for(const k of [-1,1])for(let j=0;j<5;j++){
        const c=at(k*1020,j*170-370)
        for(let a=-3;a<=3;a++)for(let b=-3;b<=3;b++){
          const v=offset(c,0,a*17,b*19)
          tree(v,ground(v.x,v.z),9+rnd()*4,s)
        }
      }
    }
    if(id==='survey_grid'||snow)for(let j=0;j<4;j++)for(let k=-94;k<95;k++){
      const a=at(k*15,(j%2?-1:1)*(s.d+140+Math.floor(j/2)*306))
      const y=ground(a.x,a.z)
      if(y>1&&rnd()>.1)tree(a,y,8+7*rnd(),s)
    }
    // Wood lines, windbreaks, reed beds and occasional isolated farm groves.
    for(let i=0;i<950;i++){
      const x=(rnd()-.5)*5570,z=(rnd()-.5)*5290
      if(Math.abs(x)<s.w+50&&Math.abs(z)<s.d+60)continue
      const a=at(x,z),y=ground(a.x,a.z)
      if(y<-2.95)continue
      if(s.geo==='wetland'||s.geo==='estuary'){
        if(y<3)part('reeds',a,y-.47,9,3.3,8,0x939849,9,1,rnd()*pi)
      }
      if(y<.1||y>1230||sand&&i%13||s.geo==='plains'&&i%4)continue
      for(let j=0;j<4;j++){
        const b=offset(a,0,rnd()*48,rnd()*43),h=ground(b.x,b.z)
        if(h>1)tree(b,h-.83,8+12*rnd(),s,j?1:0)
      }
    }
  }
  for(const s of stops.slice(1))town(s)
  // County roads meet actual perimeter junctions. The islands are served
  // by water. Elevate viaducts above inlets before smoothing the approaches.
  rnd=dice(p.seed^91242)
  // The optional browser preview has a separate terrain mesh. Search
  // transverse offsets on that mesh, then fit each candidate to the two
  // junctions using actual segment lengths, including bends.
  function connect(a,b){
    const distance=delta(a,b),bearing=Math.atan2(b.z-a.z,b.x-a.x)
    const groundAt=q=>Math.abs(q.x)<3300&&Math.abs(q.z)<2960?-.03:ground(q.x,q.z)
    const count=Math.ceil(distance/145),step=distance/count
    const at=(i,k)=>offset(a,bearing,step*i,step*k*.71)
    const cap=roadGrade-.0001
    let grade,best=Infinity
    function consider(points){
      for(let j=0;j<2;j++){
        const next=[a]
        for(let i=1;i<points.length;i++){
          const u=points[i-1],v=points[i]
          next.push(lerp(u,v,.25),lerp(u,v,.75))
        }
        points=next.concat(b)
      }
      const list=[{...a,landY:groundAt(a),min:-Infinity}]
      for(let j=1;j<points.length;j++){
        const u=points[j-1],v=points[j],n=Math.ceil(delta(u,v)/22)
        for(let k=1;k<=n;k++){
          const q=k===n?v:lerp(u,v,k/n),prev=list.at(-1)
          const landY=groundAt(q),rise=cap*delta(prev,q)
          const wet=[0,.25,.5,.75,1].some(t=>groundAt(lerp(prev,q,t))<waterLevel+1)
          if(wet)prev.min=24
          list.push({...q,landY,rise,wet,min:wet?24:-Infinity})
        }
      }
      const n=list.length-1,first=list[0],last=list[n]
      for(const q of [first,last])q.min=Math.max(q.min,q.landY+.24)
      for(let i=1;i<=n;i++)list[i].min=Math.max(list[i].min,list[i-1].min-list[i].rise)
      for(let i=n-1;i>=0;i--)list[i].min=Math.max(list[i].min,list[i+1].min-list[i+1].rise)
      if(first.min>first.landY+.24001||last.min>last.landY+.24001)return
      first.y=first.min
      for(let i=1;i<=n;i++){
        const q=list[i]
        q.y=Math.min(list[i-1].y+q.rise,Math.max(q.min,q.landY+.62))
      }
      last.y=last.min
      let cost=0
      for(let i=n;i>0;i--){
        const q=list[i],prev=list[i-1]
        prev.y=Math.min(prev.y,q.y+q.rise)
        const gap=(q.y+prev.y)/2-groundAt(lerp(prev,q,.5))
        cost+=delta(q,prev)*(q.wet||gap< -4?10:gap>5?2+.16*(gap-5):1)
      }
      if(cost<best){best=cost;grade=list}
    }
    consider([a,b])
    for(const contour of [true,false]){
      let row=new Map([[0,{price:0,q:a,y:groundAt(a),turn:0}]])
      for(let i=1;i<=count;i++){
        const next=new Map(),width=Math.min(i*2,(count-i)*2,38)
        for(let k=-width;k<=width;k++){
          const q=i===count?b:at(i,k),y=groundAt(q)
          let winner
          for(let j=k-2;j<=k+2;j++){
            const last=row.get(j)
            if(!last)continue
            const run=delta(last.q,q),turn=Math.atan((k-j)*.71)
            const slope=Math.abs(y-last.y)/run
            const wet=Math.min(y,groundAt(lerp(last.q,q,.5)))<waterLevel+1
            const rate=wet?10:1+(contour?Math.min(9,Math.max(0,slope-cap)*38):0)
            const price=last.price+run*rate+120*(turn-last.turn)**2
            if(!winner||price<winner.price)winner={q,y,turn,price,last}
          }
          next.set(k,winner)
        }
        row=next
      }
      let points=[]
      for(let node=row.get(0);node;node=node.last)points.push(node.q)
      consider(points.reverse())
    }
    if(!grade||best>distance*2)for(const shift of [-.25,.25,-.5,.5,-.8,.8]){
      const route=Array.from({length:count+1},(_,i)=>offset(a,bearing,step*i,shift*distance*Math.sin(pi*i/count)))
      route[0]=a
      route[count]=b
      consider(route)
    }
    if(!grade)throw Error("Insufficient approach length")
    const n=grade.length-1
    for(let i=1;i<=n;i++){
      const from=grade[i-1],to=grade[i],angle=Math.atan2(to.z-from.z,to.x-from.x)
      if(from.landY>from.y+4&&to.landY>to.y+4)continue
      if((from.landY>from.y+4)!==(to.landY>to.y+4)){
        const mouth=lerp(from,to,.5),h=(from.y+to.y)/2
        part('block',mouth,h,14,7.8,3.6,0x85847c,6,0,angle+pi/2)
        part('block',mouth,h,10.4,6.1,3.9,0x27282b,0,0,angle+pi/2)
      }
      line(from,to,11.9,from.y-1.66,to.y-1.66,0x8e8e80,6,1.64,0,.55)
      line(from,to,9.3,from.y,to.y,pave,5,0,0,.24)
      if(from.y-from.landY>5&&i%3===1)part('block',from,Math.max(-5,from.landY-2),3.1,from.y-Math.max(-5,from.landY-2)-.7,5,light,6,0,angle)
      if(Math.min(from.landY,to.landY)<-3.18)crossWater.push({from,to})
    }
    connections.push(grade)
  }
  const edge=(s,j)=>[...p.nodes.values()].filter(q=>q.s===s&&q.j===j).sort((a,b)=>b.i-a.i)[0]
  const gate=(i,k)=>towns[i-1].gates[k]
  connect(edge(-1,-6),gate(1,'east'))
  for(const [i,a,b] of [[1,'west','south'],[2,'north','south'],[3,'east','west'],[4,'east','west'],[5,'east','west'],[6,'east','north'],[7,'south','north'],[8,'south','north'],[9,'west','east']]){
    connect(gate(i,a),gate(i+1,b))
  }
  connect(edge(-1,14),gate(12,'north'))
  connect(edge(1,-7),gate(7,'west'))
  const expanded=paths.filter(v=>v.kind!=='car'||v.t<.36)
  const frequency={ferry:.071,train:.021}
  const periods={ferry:2*pi/frequency.ferry,train:2*pi/frequency.train}
  function move(t,eye,emit,only=null){
    if(eye[1]>2600)return
    for(const path of expanded){
      if(only && only!==path.kind)continue
      const {a,b,kind}=path
      if((eye[0]-a.x)**2+(eye[2]-a.z)**2>3200**2)continue
      if(kind==='train'){
        const pos=.5-.46*Math.cos(t*frequency.train)
        for(let i=-3;i<=3;i++){
          const q=lerp(a,b,pos)
          emit('railcar',q.x+20*i,stops[path.site].y+8.82,q.z+2.4,3.17,3.8,19.74,0x276471,pi/2)
        }
      }else if(kind==='ferry'){
        const q=lerp(a,b,.5-.5*Math.cos(t*frequency.ferry))
        emit('ferry',q.x,waterLevel,q.z,1,1,1,0xd58023,pi/2)
      }else{
        const phase=(path.t*19+t*path.speed/(path.len*2))%1
        const u=phase<.5?2*phase:2-2*phase
        const q=lerp(a,b,u),yaw=Math.atan2(b.x-a.x,a.z-b.z)+(phase<.5?0:pi)
        const x=q.x+Math.cos(yaw)*1.73,z=q.z+Math.sin(yaw)*1.73
        const grade=stops[path.site].grade
        const rise=grade*Math.cos(yaw)*4.49
        emit('saloon',x,mix(path.y,path.end,u)+grade*(z-q.z)-rise*.5,z,1.9,1.54,4.49,path.paint,yaw,0,0,0,0,rise)
      }
    }
  }
  return {towns,buildings,move,connections,crossWater,periods}
}
