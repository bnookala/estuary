// Metres. X east, Z south. A street belongs to one or both adjoining blocks.
// Keep plan generation independent of the camera, the renderer and simulation time.
export function dice(seed) {
  let state = seed >>> 0
  return () => {
    let t = state = (state + 0x6d2b79f5) | 0
    t = Math.imul(t ^ t >>> 15, t | 1)
    t ^= t + Math.imul(t ^ t >>> 7, t | 61)
    return ((t ^ t >>> 14) >>> 0) / 4294967296
  }
}
export const clamp = (x,a,b) => Math.max(a,Math.min(b,x))
export const mix = (a,b,t) => a+(b-a)*t
export function plan(seed=1847,native=false) {
  const random=dice(seed), phase=random()*6.28
  const nodes=new Map(), edges=new Map(), blocks=[], buildings=[], banks=[], rail=[]
  const center=z=>118*Math.sin(z/505+phase*.31)+64*Math.sin(z/293+phase)
  const width=z=>124+28*Math.sin(z/335+phase)+120*clamp(z/1300,0,1)
  const rows=[0], zOf=new Map([[0,0]])
  for(const s of [-1,1]) {
    let z=0
    for(let j=1;j<=15;j++) {
      z+=s*(j>11 ? 188+random()*96 : 94+random()*30)
      zOf.set(j*s,Math.round(z))
      rows.push(j*s)
    }
  }
  rows.sort((a,b)=>a-b)
  const bridges=[-11,-6,-2,2,7,11]
  // Old ferry markets, railway villages and a later employment district.
  // Their different bearings survive incorporation into the river city.
  const centres=[
    [-330,-214,530,446,'exchange'],[-990,511,342,405,'market'],
    [-1520,-837,366,271,'village'],[681,-641,406,365,'depot'],
    [1230,443,287,380,'market'],[440,-1480,306,240,'village']
  ]
  function quarter(x,z) {
    let power=0, origin
    for(const [u,v,w,d,name] of centres){
      const q=Math.exp(-(((x-u)/w)**2+((z-v)/d)**2))
      if(q>power){power=q;origin=name}
    }
    return {origin,power}
  }
  const key=(s,i,j)=>[s,i,j].join('/')
  function link(a,b,kind) {
    const id=[a.id,b.id].sort().join(':')
    if(edges.has(id))return edges.get(id)
    const w={local:7.5,avenue:15,bridge:15,county:6}[kind]
    const street={id,a,b,kind,w,blocks:[]}
    edges.set(id,street)
    a.links.push(b.id); b.links.push(a.id)
    return street
  }
  for(const s of [-1,1]){
    const pitches=[0]
    for(let i=1;i<=15;i++)pitches.push(pitches[i-1]+(i>11 ? 175+random()*125 : 123+random()*50))
    const lattice=new Map()
    for(const j of rows){
      const z=zOf.get(j), bank=center(z)+s*width(z)
      banks.push({s,j,z,x:bank})
      for(let i=0;i<=15;i++){
        const f=i/15
        // Keep the quay and rail reservation. Outlying grants follow two
        // different rotations and swing around the older village sites.
        const bend=clamp((i-4)/8,0,1)*(92*Math.sin(z/463+phase+2*s)+
          66*Math.sin(z/830+s*2)+s*z*.027)
        // Only the quay and first inland street inherit the river bend.
        // Keep a minimum reserve on unusually pinched reaches.
        const datum=s<0?-202-.048*z:228+.032*z
        const correction=native?clamp(datum-bank,-118,118)*[0,.55,1][Math.min(i,2)]:0
        const x=bank+correction+s*(34+pitches[i]) + f*(132*Math.sin(z/390+phase+s)+s*z*.054)+bend
        const id=key(s,i,j)
        lattice.set(id,{id,s,i,j,x,z,links:[]})
      }
    }
    const point=(i,j)=>lattice.get(key(s,i,j))
    const cuts=Array.from({length:30},(_,n)=>{
      let j=n-15
      const reach=15.3-Math.abs(j+.5)*.39 + 1.35*Math.cos(j*.55+phase+s)
      const max=Math.min(15,Math.floor(reach+random()*1.3))
      // Different land grants on each shore. A few double blocks interrupt the through streets.
      let a=[0]
      for(let i=1;i<max;i++)if(i===3 || (s===1&&i===4) || (s===-1&&i===2&&j===-2) || i===6 || i===10 || i===max-1 || i===1 ||
          i-a.at(-1)>=(i<6?2:3) || random()>(i<5?.14:.53)) a.push(i)
      a.push(max)
      return a
    })
    for(let n=0;n<30;n++){
      const j=n-15, cutsHere=cuts[n]
      for(let b=1;b<cutsHere.length;b++){
        const i=cutsHere[b-1],end=cutsHere[b]
        const corners=[point(i,j),point(end,j),point(end,j+1),point(i,j+1)]
        if(s<0){[corners[0],corners[1]]=[corners[1],corners[0]];[corners[2],corners[3]]=[corners[3],corners[2]]}
        const [a,c,d,e]=corners
        const midX=(a.x+c.x+d.x+e.x)/4,midZ=(a.z+e.z)/2
        const distance=Math.hypot(pitches[i]+60,midZ+220)
        const railBlock=s===1 && i===3
        const core=s===-1 ? 1 : .68
        const score=distance/core + random()*188-94
        const industrial=s>0&&j>=2&&j<10&&i<6
        let zone=score<404?'centre':score<794?'midrise':distance<1490+random()*240?'homes':'field'
        const {origin,power}=quarter(midX,midZ)
        const grant=dice(seed^Math.imul(i+29,7343)^Math.imul(j+31,69061)^s)
        const grain=Math.sin(midX/308+phase)+Math.cos(midZ/196+midX/410+phase)
        if(zone==='homes' && (distance>1370+grain*124 && power<.26 && grant()<.57))zone='field'
        if(power>.19&&origin!=='exchange'){
          if(origin==='depot'&&power>.7) zone='centre'
          else if(power>.53) zone=origin==='market'||origin==='village'?'market':'midrise'
          else zone=grant()<power*.85?'midrise':'homes'
        }
        if(s===1&&Math.abs(j+2)<3&&i<=4)zone='mills'
        if(s===-1&&i===0&&j>=-4&&j<=0) zone='market'
        if(industrial)zone='works'
        if(random()<.083&&zone!=='field'&&!industrial)zone='green'
        if(s<0&&i===1&&j===0)zone='green'
        if(s<0&&i===1&&j===-2)zone='centre'
        if(s<0&&i===0&&j===1)zone='market'
        if(zone==='field'&&random()<.28)zone='wood'
        if(s<0&&i===2&&j===-2)zone='civic'
        if(s>0&&i===0&&j>=3&&j<7)zone='port'
        if(railBlock)zone='rail'
        const period=zone==='market'||zone==='mills'?'founding':
          power>.5 && zone==='centre'?'renewal':
          distance<1130+grain*157?'expansion':'outskirts'
        const block={id:key(s,i,j),s,i,j,end,corners,zone,period,origin,power,x:midX,z:midZ,distance,parcels:[],roads:[],seed:(random()*4294967296)>>>0}
        const add=(p,q,kind)=>{
          nodes.set(p.id,p);nodes.set(q.id,q)
          const road=link(p,q,kind)
          road.blocks.push(block.id);block.roads.push(road)
        }
        for(const k of [i,end])add(point(k,j),point(k,j+1),[0,3,6,10].includes(k)?'avenue':k>11?'county':'local')
        // Split only where a cross street really meets the boundary.
        for(const [r,other] of [[j,cuts[n-1]],[j+1,cuts[n+1]]]){
          const splits=[i,...(other||[]).filter(k=>k>i&&k<end),end]
          for(let k=1;k<splits.length;k++)add(point(splits[k-1],r),point(splits[k],r),
            bridges.includes(r)?'avenue':Math.abs(r)>11?'county':'local')
        }
        blocks.push(block)
        if(railBlock) {
          if(n===0)rail.push({x:(a.x+c.x)/2,z:a.z,j})
          rail.push({x:(d.x+e.x)/2,z:e.z,j:j+1})
        }
        if(['rail','green','field','wood','civic','port','works'].includes(zone))continue
        const homes=zone==='homes', high=zone==='centre'
        for(const dir of [-1,1]){
          const streetZ=dir<0?a.z:e.z
          const front=streetZ-dir*(bridges.includes(dir<0?j:j+1)?12.6:8.8)
          const midLeft=(a.x+e.x)/2,midRight=(c.x+d.x)/2
          const minX=Math.max(dir<0?a.x:e.x,midLeft)+13
          const maxX=Math.min(dir<0?c.x:d.x,midRight)-13
          const span=maxX-minX
          const pitch=homes?(period==='outskirts'?23:16):high?33:period==='founding'?13:21
          const count=Math.max(1,Math.floor(span/(pitch*(.81+grant()*.37))))
          // Later infill combines pairs of lots. Original street widths and
          // old shop fronts remain among the larger replacement buildings.
          const widths=Array.from({length:count},()=>.77+.46*grant())
          const scale=span/widths.reduce((a,b)=>a+b,0)
          let cursor=minX
          for(let k=0;k<count;k++){
            const renewal=grant()<(period==='founding'?.055:power*.21+.063)
            let units=widths[k]
            if(renewal && k+1<count && !high) units+=widths[++k]
            const lot=units*scale, x=cursor+lot/2
            cursor+=lot
            const landmark=high&&s<0&&i===1&&j===-2&&k===0&&dir===-1
            if(!landmark && grant()<(homes?.055+.31*clamp((distance-1010)/830,0,1):.035))continue
            const setback=homes?3.5+random()*(period==='outskirts'?10:5):1+random()*3
            const w=Math.min(lot*(homes?.58+random()*.19:.82+random()*.17),high?49:homes?17:36)
            const depth=Math.min(Math.abs(midZ-front)-setback-(homes?2:4.7),homes?10+random()*7:high?29+random()*11:15+random()*14)
            if(w<6||depth<6) continue
            const z=front-dir*(setback+depth/2)
            const form=random()
            let floors=homes?(form<.22?1:form>.95?3:2):Math.floor(3+random()*(zone==='midrise'?9:4))
            if(high)floors=Math.floor(6+Math.pow(random(),1.6)*43*clamp(1.5-distance/435,.44,1))
            if(high && origin==='depot')floors=5+Math.floor(grant()*17)
            if(renewal && !homes && !high && zone!=='mills')floors+=Math.floor(2+6*power)
            if(landmark)floors=64
            const h=floors*(high?3.72:homes?3.05:3.32)
            const building={id:block.id+'/'+dir+'/'+k,zone,period:renewal?'renewal':period,x,z,w,d:depth,h,dir,front,streetZ,lot,form,floors,seed:Math.floor(random()*1e9)}
            block.parcels.push(building)
            buildings.push(building)
          }
        }
      }
    }
  }
  for(const j of bridges)link(nodes.get(key(-1,0,j)),nodes.get(key(1,0,j)),'bridge')
  // Earlier county lanes curve beyond the survey grid and rejoin the city at two
  // farm gates. The north and south sides each have a short string of hamlets.
  const villages=[]
  for(const s of [-1,1])for(const sign of [-1,1]){
    const rim=[...nodes.values()].filter(n=>n.s===s&&n.j===sign*15)
    const a=rim.find(n=>n.i===1), b=rim.find(n=>n.i===6)
    let previous=a
    for(let i=1;i<=32;i++){
      const t=i/32,theta=Math.PI*t
      const z=a.z+sign*(385+45*Math.cos(5*theta+phase))*Math.sin(theta)
      const x=mix(a.x,b.x,.5-.5*Math.cos(theta))
      const node=i===32?b:{id:'lane/'+s+'/'+sign+'/'+i,x,z,s,i:99,j:sign*16,links:[]}
      nodes.set(node.id,node)
      const road=link(previous,node,'county')
      road.village=s+'/'+sign
      if(i>9&&i<23&&i%3===1){
        const zHome=z+sign*46
        const building={id:node.id+'/cottage',zone:'hamlet',x,z:zHome,w:16,d:12,h:6.1,seed:Math.floor(random()*1e8)}
        villages.push({node,building});buildings.push(building)
      }
      previous=node
    }
  }
  return {centres,villages,seed,phase,center,width,nodes,edges,blocks,buildings,banks,rail,bridges,zOf}
}
