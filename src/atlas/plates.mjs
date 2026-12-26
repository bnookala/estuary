// Original explanatory plates. These illustrate relationships and sequence,
// with screen-space dimensions independent of the world generator's metres.
export function plate(id,era=2,layers=[]){
  let out=''
  const water='#83b7ba',deep='#6da6ac',grass='#e2e3c5',wood='#9eb698',ink='#315456',clay='#bd6042',paper='#fff9e6'
  const dry=id==='desert', snow=id==='snow'||layers.includes('snow'),field=dry?'#e8c48d':snow?'#e8eee7':grass
  const r=(x,y,k=0)=>{const a=Math.sin(x*31.33+y*2.71+k*316)*43758.54;return a-Math.floor(a)}
  const add=t=>out+=t
  const path=(d,col,w=1,fill='none',attrs='')=>add(`<path d="${d}" stroke="${col}" stroke-width="${w}" fill="${fill}" ${attrs}/>`)
  const line=(x,y,X,Y,c,w,attrs='')=>path('M'+x+' '+y+'L'+X+' '+Y,c,w,'none',attrs)
  const box=(x,y,w,h,c,attrs='')=>add(`<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${c}" ${attrs}/>`)
  const circle=(x,y,rad,c,stroke='none',w=1)=>add(`<circle cx="${x}" cy="${y}" r="${rad}" fill="${c}" stroke="${stroke}" stroke-width="${w}"/>`)
  const group=(x,y,a,fn)=>{add(`<g transform="translate(${x} ${y}) rotate(${a})">`);fn();add('</g>')}
  const road=(d,w=6)=>{path(d,'#a5a68c',w+1.6);path(d,paper,w)}
  const old=d=>{path(d,'#945032',7);path(d,'#df8350',4)}
  const river=(d,w)=>{path(d,'#aec6a2',w+21);path(d,'#c5d5b9',w+11);path(d,water,w);path(d,deep,w*.68)}
  const pin=(x,y)=>{circle(x,y,9,paper,ink,1.5);circle(x,y,5,clay)}
  function square(x,y,w,h,c){
    box(x+2.3,y+2.3,w,h,'#364a482c');box(x,y,w,h,c)
    box(x,y,w,Math.min(1.6,h*.3),'#ffffff4e')
  }
  // A run of frontages in local street coordinates. Later eras use the
  // same boundaries and keep earlier buildings in place.
  function row(x,y,angle,n,pitch=12,hue=ink,phase=2){
    group(x,y,angle,()=>{
      for(let j=0;j<n;j++){
        const k=r(x+j,y),u=r(y+j,x)
        if(k>.92||k>[.29,.69,1][phase])continue
        const h=5+u*6,w=pitch*(.53+.39*r(x,y+j))
        square(j*pitch+(pitch-w)*.5,-h,w,h,k<.21?clay:hue)
      }
    })
  }
  const grove=(x,y,w,h,n)=>{for(let j=0;j<n;j++){
    const a=x+w*r(j,x,y),b=y+h*r(j,y,x+37)
    circle(a,b,1+r(j,8)*2.5,j%4?'#749474':'#8baa7c')
  }}
  const contours=(x,y,w,h,n,a=0,colour='#8ca17c')=>group(x,y,a,()=>{
    for(let j=n;j>=1;j--){
      let d=''
      for(let i=0;i<55;i++){
        const t=i*2*Math.PI/55,f=(j/n)*(1+.09*Math.sin(3*t+j*.071)+.065*Math.cos(6*t)+.03*Math.sin(9*t))
        d+=(i?'L':'M')+(w*f*Math.cos(t)).toFixed(1)+' '+(h*f*Math.sin(t)).toFixed(1)
      }
      path(d+'Z',colour,.84,j%3?'none':'#6c946416','opacity=".65"')
    }
  })
  const rail=d=>{path(d,ink,6);path(d,paper,1.5,'none','stroke-dasharray="4 5"')}
  const ferry=d=>path(d,paper,2.6,'none','stroke-dasharray="7 8"')
  function fields(){
    group(-90,-60,-6,()=>{
      for(let j=0;j<11;j++)for(let i=0;i<12;i++){
        const x=i*88,y=j*68
        const col=snow?['#dde7e5','#d0dddb','#e9eeed','#fafffd']:['#bdc99e','#ced4ac','#d7c691','#e2d7ab','#c3c9a3']
        const crop=col[Math.floor(r(i,j)*col.length)]
        box(x,y,86,66,crop)
        if(r(j,i,2)>.64)box(x,y,86,66,'url(#furrows)')
        if(snow||r(i,j,3)>.72){
          line(x,y,x+87,y,snow?'#64847b':'#819b76',2.4)
          line(x,y,x,y+68,snow?'#64847b':'#819b76',1.5)
        }
      }
    })
  }
  function quarter(x,y,n,m,w,h,kind='',a=0){
    group(x,y,a,()=>{
      for(let j=0;j<m;j++)for(let i=0;i<n;i++){
        const u=i*w,v=j*h
        box(u,v,w,h,kind==='garden'?'#b6ce9c':'#dfd9bd')
        if(kind==='court'){
          const d=`M${u+16} ${v+10}h${w-32}l6 6v${h-32}l-6 6h${32-w}l-6 -6v${32-h}Z`
          path(d,(i+j)%5?ink:clay,7,wood)
          box(u+w*.5-3,v+5,6,12,paper)
          grove(u+19,v+19,w-38,h-38,5)
          if(era===2){
            if(r(i,j,6)>.46)square(u+12,v+21,13,19,'#84786d')
            else grove(u+20,v+20,w-39,h-40,6)
          }
        }else if(kind==='garden'){
          grove(u+12,v+9,w-24,h-22,22)
          road('M'+(u+w/2)+' '+v+'v30M'+(u+15)+' '+(v+30)+'h'+(w-30),2)
          for(const k of [12,w-22]){
            if(era===2&&k===12&&(i+j)%2===0){
              square(u+k-2,v+14,16,17,ink)
              square(u+k-2,v+43,16,17,ink)
            }else square(u+k,v+17,9,h-35,ink)
          }
          square(u+w/2-17,v+h-23,34,9,clay)
          circle(u+w/2,v+30,10,'#d3e6c2',paper,2)
        }else{
          row(u+6,v+16,0,Math.floor((w-12)/12),12,ink,era)
          row(u+w-6,v+h-16,180,Math.floor((w-12)/12),12,ink,era)
          if(kind==='lane'){
            road('M'+u+' '+(v+h/2)+'h'+w,3)
            for(let t=u+25;t<u+w-16;t+=22){
              line(t,v+18,t,v+h-18,paper,2.6)
              if(era===2)for(const k of [-1,1])square(t+4,v+h/2+k*10-4,13,8,'#7f8a76')
            }
          }
        }
      }
      for(let j=0;j<=m;j++)road('M0 '+j*h+'h'+n*w,j===0||j===m?7:4)
      for(let i=0;i<=n;i++)road('M'+i*w+' 0v'+m*h,i===0||i===n?7:4)
    })
  }
  add('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 780 382" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><defs><pattern id="furrows" width="5" height="5" patternUnits="userSpaceOnUse"><path d="M1 0v5" stroke="#6b7d4f" opacity=".26"/></pattern></defs>')
  box(0,0,780,382,field)
  const town=(x,y,a=0)=>{group(x,y,a,()=>{
    row(-51,-9,0,9,11,ink,2);row(48,8,180,8,12,ink,2)
    square(-16,-30,24,16,clay);pin(0,0)
  })}
  const mainland='M-30 300C69 291 102 169 193 174S296 291 379 237S485 129 552 161S713 319 828 212'
  const island=(x,y,angle,s)=>group(x,y,angle,()=>{
    add('<g transform="scale('+s+')">')
    path('M-142 -16Q-117 -81 -52 -66Q-10 -82 39 -45Q129 -52 134 -6Q164 45 66 56Q25 116 -42 54Q-159 49 -142 -16Z','#bcdbcd',6,wood)
    contours(0,-4,104,46,8,6);grove(-85,-30,145,47,48)
    old('M-70 34Q-22 13 37 39L66 50');town(25,36,12);square(-78,21,13,15,ink);pin(66,50);add('</g>')
  })
  const shelf=['coast','beach','harbour_fingers','terraced_towers']
  if(shelf.includes(id)){
    const shore=id==='beach'?'M-30 318Q230 216 455 279T830 231':id==='terraced_towers'?'M-30 297Q190 307 336 282T812 287':'M-10 370 Q50 343 111 282 Q174 210 241 221 Q309 229 343 258 Q376 269 399 262 Q465 237 499 282 Q541 300 572 233 Q594 189 634 185 Q670 179 712 224 Q752 255 800 230'
    path(shore+'V440H-30Z',id==='beach'?'#efdb9d':'#b2caa8',id==='beach'?34:10,water)
    for(let k=1;k<5;k++)add('<g transform="translate(0 '+(k*11+10)+')"><path d="'+shore+'" stroke="#d0e6cd" opacity=".65" fill="none"/></g>')
  }
  const spine='M-26 336L155 273L311 243L490 145L652 131L813 52'
  switch(id){
    case 'survey_grid':case 'lane_grid':case 'boulevard_cuts':case 'courtyard_blocks':{
      fields()
      if(era){
        if(id==='lane_grid')quarter(59,49,5,4,132,70,'lane')
        else if(id==='courtyard_blocks')quarter(93,24,8,5,74,68,'court')
        else quarter(72,36,6,7,106,44)
      }
      if(id==='boulevard_cuts'&&era===2){
        road('M-15 11L380 205L814 389M229 386L380 205L475 -8M380 205L802 122',19)
        for(const [x,y] of [[215,124],[380,205],[578,166]])circle(x,y,18,wood,paper,7)
      }
      if(id==='survey_grid'&&era===2){
        box(287,82,100,128,wood);grove(298,90,80,107,47)
        road('M72 168H708',9)
      }
      if(!era&&id==='courtyard_blocks'){
        for(const y of [92,160,228])road('M185 '+y+'H555')
        for(let j=185;j<=555;j+=74)road('M'+j+' 92V228')
      }
      const axis=id==='lane_grid'?'M0 189H780':id==='courtyard_blocks'?'M0 160H780':spine
      old(axis)
      if(!era||id==='survey_grid')town(311,id==='lane_grid'?189:id==='courtyard_blocks'?160:243,id==='courtyard_blocks'||id==='lane_grid'?0:-19)
      else pin(id==='boulevard_cuts'?380:322,id==='boulevard_cuts'?205:id==='lane_grid'?189:160)
      break
    }
    case 'stitched_grids':
      contours(55,330,182,94,10,21)
      river('M-12 240C168 256 219 440 476 332S709 294 802 317',83)
      quarter(35,23,4,era?4:2,87,42)
      if(era)quarter(404,98,4,4,78,39,'',-17)
      if(era===2){
        road('M383 23V191L450 247L718 165M384 105L448 244',10)
        square(404,175,12,24,clay)
        road('M224 191L390 239L451 247',7)
      }
      old('M-12 24H383L409 99L764 -9')
      pin(383,24);pin(409,99);break
    case 'harbour_fingers':case 'coast':{
      contours(370,16,213,97,11,10)
      contours(726,22,126,89,7,-8)
      grove(283,2,161,79,58)
      old('M-5 86L111 118L190 112L262 143L383 174L559 98L633 86L753 131L792 118')
      const stops=[[111,118,276],[384,174,255],[634,86,177]]
      stops.forEach(([x,y,z],i)=>{
        if(!era&&i!==0)return
        road('M'+x+' '+y+'V'+z,7)
        if(id==='harbour_fingers'&&era===2)quarter(x-55,y+2,2,i===0?2:1,55,i===0?49:42)
        town(x,z-33,0);box(x-7,z-7,14,33,ink)
      })
      if(era&&id==='harbour_fingers'){
        ferry('M111 302Q255 417 384 281Q556 443 634 203')
        for(const [x,y,a] of [[247,354,-2],[537,333,-19]])group(x,y,a,()=>{box(-9,-3,18,6,paper);box(-5,-2,9,4,clay)})
      }
      break
    }
    case 'hillside_steps':case 'terraced_towers':{
      contours(340,-72,583,221,19,1)
      grove(47,12,666,74,110)
      const tall=id==='terraced_towers'
      if(!tall)river('M-15 362Q155 306 370 340T823 320',54)
      for(let j=0;j<1+era*2;j++){
        const y=254-j*34
        const d='M-8 '+y+'L162 '+(y-24)+'L372 '+y+'L598 '+(y-14)+'L796 '+y
        if(j===0)old(d);else road(d,5)
        if(tall&&era===2&&j<3){
          for(let k=0;k<7;k++){
            const x=56+97*k,v=y-25-24*Math.max(0,1-Math.abs(x-162)/210)-14*Math.max(0,1-Math.abs(x-598)/226)
            box(x,v,77,22,'#899187')
            for(let n=0;n<3;n++)square(x+n*22+7,v+3,15,15,(j+n)%3?ink:clay)
          }
        }else{
          row(8,y-7,-8,12);row(167,y-29,6.5,16);row(380,y-6,-3.7,17);row(605,y-19,4,13)
        }
      }
      if(era)for(let i=0;i<6;i++){
        const x=83+121*i
        line(x,252,x+35,252-68*era,ink,2,'stroke-dasharray="2 3"')
      }
      pin(372,254);pin(162,230);break
    }
    case 'high_streets':case 'station_chain':case 'basin_corridors':case 'garden_estates':{
      fields()
      const garden=id==='garden_estates',stations=id==='station_chain'
      const centres=[[154,260,-9],[388,173,9],[632,108,-9]]
      for(let i=0;i<3;i++){
        const [x,y,a]=centres[i]
        if(!era&&i===1)continue
        if(era){
          if(garden)quarter(x-108,y-89,2,2,98,86,'garden')
          else quarter(x-91,y-94,3,era===2?4:3,65,45,'',a)
        }
        if(era===2&&!garden){
          const theta=a*Math.PI/180
          const [X,Y]=[x-91+195*Math.cos(theta)-180*Math.sin(theta),y-94+195*Math.sin(theta)+180*Math.cos(theta)]
          road('M'+(x-91)+' '+(y-94)+'L'+x+' '+y+'L'+X+' '+Y)
          if(stations||id==='basin_corridors'){
            for(let m=-2;m<3;m++)square(x+m*15,y-31,11,26,ink)
          }
        }
      }
      old('M-20 274L154 260L265 224L388 173L477 192L632 108L798 95')
      if(era&&id==='basin_corridors')road('M-18 -9L388 173L556 317L796 324M154 260L112 119L260 -6',13)
      if(era&&stations)rail('M-20 372L154 260L388 173L632 108L810 8')
      for(const [x,y,a] of centres)town(x,y,a)
      break
    }
    case 'plains':case 'snow':case 'valley':case 'wetland':case 'estuary':case 'basin':{
      fields()
      if(id==='wetland'||id==='estuary'){
        path('M-20 200Q190 0 400 127T805 158V400H-20Z',wood,9,'#a3be91')
        for(let i=0;i<11;i++){
          const x=76*i-10
          path('M'+x+' 400q118 -70 21 -154t35 -97',water,3+r(i,1)*9)
        }
      }
      if(id==='valley'||id==='basin'){
        contours(196,-7,267,139,11,-6);contours(583,410,249,111,10,-2)
      }
      river(mainland,id==='estuary'?65:id==='wetland'?31:16)
      if(id==='estuary')path('M455 212Q600 168 788 104V360Q635 345 455 212Z',water,6,water)
      if(id==='basin')path('M308 203Q308 124 427 147T570 236T366 286T308 203Z',water,6,deep)
      old('M-9 165L147 94L260 112L397 88L588 54L794 73')
      rail('M-8 53L147 94L260 112L566 87L790 12')
      town(147,94,8);town(589,54,-7)
      if(id==='plains'||id==='snow'||id==='valley'){
        road('M147 94L180 285L490 397',6);town(180,285,15)
        path('M321 325Q367 332 438 224',wood,7)
      }
      break
    }
    case 'mountains':case 'hills':
      for(const [x,y,a] of [[92,28,-35],[315,26,-37],[568,23,-39],[93,375,-29],[452,406,-35],[724,282,-31]]){
        contours(x,y,207,118,id==='hills'?8:16,a)
        if(id==='mountains')group(x,y,a,()=>path('M-110 13L-25 -24L1 -19L59 -35L94 -7L20 18L-12 9Z','#e7eddf',3,'#f5f5e8'))
      }
      river('M-10 309Q164 285 229 222T498 236L803 75',10);old('M-20 270L138 229L272 142L469 178L570 147L733 53L807 29');town(274,142,-16);town(466,178,8);break
    case 'islands':
      box(0,0,780,382,water)
      island(106,97,-19,.99);island(429,214,-8,1.17);island(710,52,-14,.74);island(36,366,27,.81);island(714,357,30,.52)
      ferry('M180 125Q226 363 514 267Q671 284 766 79M42 338Q120 280 180 125M514 267Q604 302 691 335')
      road('M178 122L353 262',7);break
    case 'beach':
      river('M-3 164Q141 77 354 166T814 69',65)
      path('M-10 291Q227 188 450 253T840 181','#c5ae75',9,'none','stroke-dasharray="22 9"')
      old('M-6 266L132 204L245 204L360 220L521 256L727 188L795 171')
      for(const [x,y,v] of [[62,235,286],[133,204,264],[234,204,245],[331,216,250],[415,232,261],[548,247,285],[684,202,274]]){
        line(x,y,x+12,v,paper,2);circle(x+12,v,3,ink)
      }
      town(154,204,-4);town(523,256,-11);break
    case 'desert':
      contours(106,0,186,132,12,19,'#b69160');contours(720,347,190,106,12,-9,'#b69160')
      for(let j=0;j<9;j++)path('M-20 '+(244+j*19)+'q82 -37 134 0t132 0','#d9ae76',6)
      river('M-20 185Q255 126 318 206T790 95',11)
      for(let i=0;i<7;i++)for(let j=0;j<2;j++){
        const x=324+i*44,y=106+j*44
        box(x-20,y-20,41,41,'#cdaf75');circle(x,y,18,r(i,j)>.4?'#7c9f70':'#afba74')
      }
      old('M-10 152L190 128L297 175L426 213L592 204L798 124')
      town(297,175,13);town(594,204,-10);break
    default:throw Error('Missing study '+id)
  }
  if(snow&&id!=='snow'){
    box(0,0,780,382,'#eff8ff50')
    for(let j=0;j<530;j++)circle(r(9,j)*780,r(33,j)*382,1.2,'#ffffff9c')
  }
  add('</svg>')
  return out
}
