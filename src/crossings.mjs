// Heights are measured from the city datum. The shipping reach leads to the
// freight berths. Approach traffic joins the street network at inland nodes.
export const roadGrade=.07, railGrade=.03
export function crossings(p){
  return p.bridges.map(j=>{
    const west=p.nodes.get('-1/0/'+j),east=p.nodes.get('1/0/'+j)
    const shipping=j>=7, deck=shipping?62:21, thick=shipping?3.16:2.04
    const mid=(west.x+east.x)/2,z=west.z
    const half=(east.x-west.x)*(shipping?.39:.35)
    const left=mid-half,right=mid+half
    // Narrow blocks may need an extra approach block on just one bank.
    // Retain the level deck throughout the navigation opening.
    const end=s=>{
      const head=s<0?left:right
      for(let i=shipping?6:3;i<=15;i++){
        const n=p.nodes.get([s,i,j].join('/'))
        if(n && (n.x-head)*s*roadGrade>=deck-.169)return n
      }
      throw Error("Insufficient approach run at "+j)
    }
    const from=end(-1),to=end(1)
    const height=x=>.169+(deck-.169)*Math.max(0,Math.min(1,(x-from.x)/(left-from.x),(to.x-x)/(to.x-right)))
    const opening=shipping?65:48
    return {j,z,from,to,deck,thick,mid,half,left,right,opening,height,shipping}
  })
}

export function spanParts(p,{strip,box,make}){
  const cream=0xe3dfcb,foot=0x939793,edge=0xb6b6a7
  for(const span of crossings(p)){
    const {j,z,from,to,deck,thick,mid,left,right,opening,height,shipping}=span
    const cable=j===2||shipping
    const frame=shipping?0x446d76:j===2?cream:0x607573
    const line=(x1,x2,offset,w,y,h,col,dy=0,level=0)=>
      strip({x:x1,z:z+offset},{x:x2,z:z+offset},w,y,col,0,level,h,dy)
    const stops=[from.x,left,right,to.x]
    for(let i=1;i<4;i++){
      const x1=stops[i-1],x2=stops[i],a=height(x1),rise=height(x2)-a
      // Taper the abutments into the terrain. Maintain one profile for the
      // wearing course, edge beams, parapets, lighting and vehicle samples.
      strip({x:x1,z},{x:x2,z},18.4,a-thick,edge,6,0,thick-.02,rise)
      strip({x:x1,z},{x:x2,z},15,a,0x51565b,5,0,0,rise)
      for(const side of [-1,1]){
        line(x1,x2,side*8.55,1.15,a-thick,thick-.05,frame,rise)
        line(x1,x2,side*8.16,1.5,a,.21,cream,rise)
        line(x1,x2,side*8.94,.42,a,.97,cream,rise)
        line(x1,x2,side*8.94,.27,a+1.06,.17,frame,rise,1)
        for(let x=x1+10;x<x2-8;x+=28){
          box(x,height(x)+.95,z+side*8.93,.78,.32,.39,0xffc68c,11,1)
          make('lamp',x,height(x)+.19,z+side*8.08,1.17,7.44,1.22,frame,0,2,side*Math.PI/2)
        }
      }
    }
    for(const side of [-1,1]){
      const land=side<0?from.x:to.x
      const head=side<0?left:right
      const tower=mid+side*opening
      // Locate each land pier inside a block, clear of the cross streets
      // and railway. No intermediate support enters the navigable channel.
      const nodes=[...p.nodes.values()].filter(n=>n.j===j&&n.s===side&&n.i<=(side<0?from:to).i).sort((a,b)=>a.i-b.i)
      for(let i=1;i<nodes.length;i++){
        const a=nodes[i-1],b=nodes[i]
        for(const t of [.21,.5,.79]){
          const x=a.x+t*(b.x-a.x),y=height(x)-thick
          if(y<2||p.rail.some(r=>r.j===j&&Math.abs(r.x-x)<15))continue
          for(const k of [-1,1])box(x,0,z+k*5.8,2.85,y-.58,2.4,foot,6)
          box(x,y-.76,z,3.4,.84,16.9,edge)
        }
      }
      const abut=land-side*32
      box(abut,-.1,z,3.4,Math.max(.24,height(abut)-thick+.1),17,edge)
      for(const x of [tower,head]){
        if(x!==tower&&Math.abs(head-tower)<26)continue
        box(x,-5,z,8,4.2,21,foot,6)
        for(const d of [-1,1])box(x,-.9,z+d*7,4.1,deck-thick+.38,3.3,foot,6)
        box(x,deck-thick-.84,z,5,.92,19.8,cream)
      }
      if(cable){
        const h=shipping?72:56
        for(const d of [-1,1]){
          box(tower,deck-thick,z+d*9.5,3.7,h+thick,2.25,frame)
          box(tower,deck+h,z+d*9.5,1,.81,1,0xff5e35,11)
          for(const sign of [-1,1])for(let k=1;k<=10;k++){
            const x=tower+sign*k*(sign===side?(shipping?10.9:7.6):opening*.092)
            const y=deck+h*(.45+.05*k)
            line(tower,x,d*9.04,.23,y,.32,cream,height(x)+1-y)
          }
        }
        for(const v of [.3,.87])box(tower,deck+h*v,z,3.8,2.5,19,frame)
      }
    }
    if(!cable)for(const d of [-1,1]){
      for(let k=-12;k<12;k++){
        const y=t=>deck+1+15*(1-(t/12)**2)
        const x=mid+opening*k/12
        line(x,x+opening/12,d*8.81,1,y(k),1.05,frame,y(k+1)-y(k))
        if(k>-12)box(x,deck+.7,z+d*8.81,.24,y(k)-deck,.25,frame)
      }
    }
  }
}
