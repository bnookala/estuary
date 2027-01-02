// Plan in 250 m survey cells. No DOM, saved maps, seed catalogues or default sites.
// Input is either raw EstuaryKit terrain or an independently generated test surface.
'use strict';
function planRegion(seed, demand=1, survey=null, seaChange=0) {
  const W=168, H=112, size=W*H, {abs,min,max,round,ceil,floor,hypot,sin,cos,PI}=Math;
  const xy=i=>[i%W,floor(i/W)], index=([x,y])=>x<0||y<0||x>W-1||y>H-1?-1:round(y)*W+round(x);
  const dist=(a,b)=>hypot(a[0]-b[0],a[1]-b[1]), plus=(a,b,k=1)=>[a[0]+b[0]*k,a[1]+b[1]*k];
  const angle=t=>[cos(t),sin(t)], local=(a,u,x,y)=>[a[0]+x*u[0]-y*u[1],a[1]+x*u[1]+y*u[0]];
  const directions=[[1,0],[1,1],[0,1],[-1,1],[-1,0],[-1,-1],[0,-1],[1,-1]];
  const nearest=(a,list)=>list.reduce((best,p)=>min(best,dist(a,p)),Infinity);
  const clamp=(x,lo,hi)=>min(hi,max(lo,x));
  function noise(i,salt) {
    let x=(seed ^ Math.imul(i,0x9137a) ^ Math.imul(salt,0x6ac57))>>>0;
    x=Math.imul(x^(x>>>16),0x7feb352d);
    x=Math.imul(x^(x>>>15),0x846ca68b);
    return ((x^(x>>>16))>>>0)/4294967296;
  }
  function field(x,y,pitch,salt) {
    x/=pitch; y/=pitch;
    const a=floor(x), b=floor(y), t=x-a, u=y-b;
    const row=j=>noise(j*4099+a,salt)*(1-t)+t*noise(j*4099+a+1,salt);
    return row(b)*(1-u)+row(b+1)*u;
  }
  if(!Number.isInteger(seed)||seed<0||seed>4294967295||!Number.isFinite(demand)||demand<0||demand>2||
    !Number.isFinite(seaChange)||abs(seaChange)>100) throw Error('Invalid survey parameters');
  if(survey && (survey.seed!==seed||!['height','appeal','marine'].every(k=>Array.isArray(survey[k])&&
    survey[k].length===size&&survey[k].every(Number.isFinite)))) throw Error('Invalid EstuaryKit survey');
  const height=[], suitable=[], slope=[], marine=new Set(), coast=[];
  const tilt=angle(noise(51,33)*2*PI);
  for(let i=0;i<size;i++) {
    const [x,y]=xy(i);
    const h=survey?survey.height[i] : 15+42*noise(0,2)+(x-W/2)*tilt[0]+(y-H/2)*tilt[1]+
      145*(field(x,y,44,1)-.5)+42*(field(x,y,17,2)-.5)+10*(field(x,y,6,3)-.5);
    height.push(h-seaChange);
    if(height[i]<=0) {
      if(survey?survey.marine[i]:!x||!y||x===W-1||y===H-1) marine.add(i);
    }
  }
  if(!survey) for(const i of marine) {
    for(const j of [i+1,i-1,i-W,i+W]) if(height[j]<=0 && abs(i%W-j%W)<=1) marine.add(j);
  }
  const dry=i=>i>=0 && height[i]>0;
  const candidates=[];
  for(let i=0;i<size;i++) {
    const [x,y]=xy(i);
    const neighbours=[i+1,i-1,i-W,i+W];
    slope[i]=max(...neighbours.map(j=>abs(height[i]-(height[j]??height[i]))));
    suitable[i]=0;
    if(!dry(i)||x<4||x>=W-4||y<4||y>=H-4) continue;
    if(neighbours.some(j=>marine.has(j))) coast.push(i);
    if(height[i]<4||slope[i]>15) continue;
    const potential=survey?survey.appeal[i]:field(x,y,25,6);
    suitable[i]=.32*potential+.32*field(x,y,16,8)+.25/(1+slope[i]*.17)+
      .18/(1+height[i]/45)+.06*noise(i,7);
    if(suitable[i]>.39) candidates.push(i);
  }
  candidates.sort((a,b)=>suitable[b]-suitable[a]||a-b);
  const cities=[], airportSites=[], ports=[], reserved=new Set(), stations=[];
  const budget=demand*candidates.length/(1600+noise(8,12)*950);
  for(const i of candidates) {
    if(cities.length>=min(8,round(budget))) break;
    const p=xy(i), strength=suitable[i]*demand;
    if(nearest(p,cities.map(c=>c.p))<26+10*strength) continue;
    cities.push({p,i,strength,r:clamp(4+10*strength,5,18)});
  }
  const centres=cities.map(c=>c.p);
  const population=cities.reduce((sum,c)=>sum+c.strength,0);
  // A nonempty settlement keeps its access point even when a later yard bids higher.
  const landFree=p=>dry(index(p))&&!reserved.has(index(p));
  function clearLine(a,b,predicate=landFree) {
    const n=max(1,ceil(dist(a,b)*3));
    for(let i=0;i<=n;i++) {
      if(!predicate([a[0]+(b[0]-a[0])*i/n,a[1]+(b[1]-a[1])*i/n])) return false;
    }
    return true;
  }
  function reserveLine(a,b,radius) {
    const n=ceil(dist(a,b)*2);
    for(let i=0;i<=n;i++) {
      const p=plus(a,[b[0]-a[0],b[1]-a[1]],i/max(1,n));
      for(let x=-radius;x<=radius;x++) for(let y=-radius;y<=radius;y++) {
        const j=index(plus(p,[x,y])); if(j>=0) reserved.add(j);
      }
    }
  }
  const hubDistance=new Float32Array(size);
  for(let i=0;i<size;i++) hubDistance[i]=nearest(xy(i),centres);
  const localAccess=[];
  function accessRoad(p) {
    const path=route(index(p),i=>cities.some(c=>c.i===i),'local');
    if(path.length<2) return [];
    const road=[p,...path.map(xy)];
    localAccess.push(road);
    return road;
  }
  const blocksRoad=()=>localAccess.some(path=>path.some(p=>reserved.has(index(p))));
  // Search runway lines against the wind, the usable bench and relief.
  // Fit additional strips, taxiway exits, piers and gates only where space survives.
  const wind=PI*noise(13,81);
  if(population>1.2) {
    const offers=[];
    for(let j=0;j<candidates.length;j+=7) {
      const i=candidates[j], p=xy(i), access=nearest(p,centres);
      if(access<16||access>46) continue;
      for(let turn=-3;turn<=3;turn++) {
        const theta=wind+turn*.19, u=angle(theta);
        const length=clamp(7.5+population*.85,8,15);
        let relief=0;
        for(let t=-length/2;t<=length/2;t+=.45) {
          for(const side of [-1.5,0,1.5]) {
            const k=index(local(p,u,t,side));
            if(!dry(k)) {relief=Infinity;break}
            relief=max(relief,abs(height[k]-height[i]));
          }
          if(relief>14) break;
        }
        if(relief<=14) offers.push({i,p,u,length,score:relief+access*.22+abs(turn)*1.8});
      }
    }
    offers.sort((a,b)=>a.score-b.score);
    for(const offer of offers) {
      if(airportSites.length>=min(3,ceil((population-1.2)/4.6))) break;
      const {p,u,length}=offer;
      if(nearest(p,airportSites.map(f=>f.p))<58) continue;
      const point=(x,y)=>local(p,u,x,y);
      const rank=sign=>nearest(point(0,5*sign),centres);
      for(const sign of [1,-1].sort((a,b)=>rank(a)-rank(b))) {
        const room=(y,len)=>clearLine(point(-len/2,y),point(len/2,y),q=>
          landFree(q)&&abs(height[index(q)]-height[offer.i])<17);
        const len=length*clamp(.43+population*.048,.42,.84);
        if(!room(0,length)||!room(sign,length)||![2,3,4].every(y=>room(y*sign,len))) continue;
        const strips=[],taxi=[],terminals=[],gates=[];
        // Seek the least disruptive point for a road through the landside strip.
        const approaches=[];
        for(let x=-len*.38;x<=len*.38;x+=.5) {
          const a=point(x,sign*3.3), b=point(x,sign*6.6);
          if(clearLine(a,b)) approaches.push({a,b,x,cost:nearest(b,centres)+slope[index(b)]});
        }
        const best=approaches.sort((a,b)=>a.cost-b.cost)[0];
        if(!best) continue;
        const access=best.b, drive=[best.a,access];
        const addStrip=(y,l,offset,side)=>{
          const a=offset-l/2,b=offset+l/2;
          strips.push([point(a,y),point(b,y)]);
          taxi.push([point(a,y+side),point(b,y+side)]);
          const desired=[a,b,best.x];
          for(let x=a+2.5;x<b-1.5;x+=clamp(3.8-population*.19,1.7,3.8)) {
            if(desired.every(other=>abs(other-x)>1.2)) desired.push(x);
          }
          for(const x of desired) if(x>=a&&x<=b) taxi.push([point(x,y),point(x,y+side)]);
        };
        addStrip(0,length,0,sign);
        // Grow piers outward from a feasible hall. The gate target depends
        // on demand. Relief and distance to the driveway decide which piers fit.
        const seats=clamp(round(population*5.4),4,50);
        const choices=[];
        for(let x=-len*.43;x<=len*.43;x+=.42) {
          const y=sign*(3.3+min(.7,abs(x-best.x)*.22));
          const q=point(x,y);
          if(!landFree(q)) continue;
          choices.push({x,y,price:slope[index(q)]+abs(x-best.x)*.48});
        }
        for(const {x,y} of choices.sort((a,b)=>a.price-b.price)) {
          if(gates.length>=seats) break;
          const root=point(x,y);
          if(terminals.some(line=>dist(root,line[0])<1.55)) continue;
          const elbow=point(x,sign*3.3);
          let tip=root, fitted=[];
          for(let step=.36;step<abs(y)-1.32;step+=.42) {
            const a=point(x-.24,y-step*sign), b=point(x+.24,y-step*sign);
            if(!landFree(a)||!landFree(b)||max(slope[index(a)],slope[index(b)])>10) break;
            tip=point(x,y-step*sign);
            fitted.push(a,b);
          }
          if(fitted.length<2||!clearLine(root,elbow)||!clearLine(root,tip)||!clearLine(elbow,best.a)) continue;
          const accessLines=fitted.map(gate=>{
            const along=(gate[0]-p[0])*u[0]+(gate[1]-p[1])*u[1];
            return [gate,point(along,sign)];
          });
          if(accessLines.some(([a,b])=>!clearLine(a,b))) continue;
          terminals.push([root,tip],[root,elbow],[elbow,best.a]);
          taxi.push(...accessLines);
          gates.push(...fitted);
        }
        if(!gates.length) continue;
        for(let m=1;m<min(3,floor(population/2.2));m++) {
          const y=-3.3*sign*m, l=length*(.73+.21*noise(offer.i,m)), offset=(length-l)*.36;
          if(![y,y+sign,y+2*sign].every(z=>room(z,length))) break;
          const x=offset-l/2;
          if(!clearLine(point(x,y+sign),point(x,sign))) break;
          addStrip(y,l,offset,sign);
          taxi.push([point(x,y+sign),point(x,sign)]);
        }
        const footprint=strips.concat(taxi,terminals);
        if(footprint.some(([a,b])=>!clearLine(a,b))) continue;
        const prior=new Set(reserved);
        for(const [a,b] of footprint) reserveLine(a,b,1);
        if(blocksRoad()||!landFree(access)||cities.some(c=>reserved.has(c.i))) {
          for(const k of reserved) if(!prior.has(k)) reserved.delete(k);
          continue;
        }
        const road=accessRoad(access);
        if(!road.length) {
          for(const k of reserved) if(!prior.has(k)) reserved.delete(k);
          continue;
        }
        airportSites.push({p,access,strips,taxi,terminals,gates,drive,road});
        break;
      }
    }
  }
  // Measure the actual shoreline and the reach of open water in front of it.
  const harbourOffers=[];
  for(const i of coast) {
    const p=xy(i), reach=nearest(p,centres);
    if(reach>48||reach<7||height[i]>15||!landFree(p)) continue;
    for(let k=0;k<24;k++) {
      const u=angle(k*PI/12), q=(x,y)=>local(p,u,x,y);
      const sound=x=>[1.2,2.4,4,6].every(y=>marine.has(index(q(x,y))))&&
        height[index(q(x,4))]<-1 && [0,-1,-2,-3].every(y=>landFree(q(x,y))&&height[index(q(x,y))]<26);
      if(!sound(0)) continue;
      let lo=0,hi=0;
      while(lo>-9&&sound(lo-.5)) lo-=.5;
      while(hi<9&&sound(hi+.5)) hi+=.5;
      if(hi-lo>=3) harbourOffers.push({p,u,lo,hi,score:hi-lo-.11*reach-.26*slope[i]});
    }
  }
  harbourOffers.sort((a,b)=>b.score-a.score);
  for(const {p,u,lo,hi} of harbourOffers) {
    if(ports.length>=min(3,round(population/2.6))) break;
    if(nearest(p,ports.map(h=>h.p))<34) continue;
    const q=(x,y)=>local(p,u,x,y);
    const points=[];
    for(let x=lo+.5;x<hi;x+=.5) {
      const gate=q(x,-3.4);
      if(landFree(gate)) points.push({gate,score:nearest(gate,centres)+slope[index(gate)]});
    }
    if(!points.length) continue;
    const access=points.sort((a,b)=>a.score-b.score)[0].gate;
    const quay=[q(lo,0),q(hi,0)],yards=[],berths=[];
    if(!clearLine(...quay)||!clearLine(q(lo,-3),q(hi,-3))) continue;
    for(let t=lo+.55;t<hi-.25;t+=1.1) {
      let inland=-1;
      while(inland> -2.5 && landFree(q(t,inland-.35)) && slope[index(q(t,inland-.35))]<8) inland-=.35;
      if(clearLine(q(t,-.5),q(t,inland))) yards.push([q(t,-.5),q(t,inland)]);
    }
    for(let t=lo;t<hi-1.2;) {
      const depth=-height[index(q(t,4))], end=min(hi,t+clamp(1.2+depth*.12,1.45,3.3));
      const berth=[q(t+.12,1.2),q(end-.12,1.2)];
      if(clearLine(...berth,p=>marine.has(index(p)))) berths.push(berth);
      t=end;
    }
    if(!yards.length||!berths.length) continue;
    const prior=new Set(reserved);
    for(const [a,b] of [quay,...yards]) reserveLine(a,b,0);
    const road=blocksRoad()||cities.some(c=>reserved.has(c.i))?[]:accessRoad(access);
    if(!road.length) {
      for(const k of reserved) if(!prior.has(k)) reserved.delete(k);
      continue;
    }
    const spine=[q(lo,-3),q(hi,-3)];
    const along=v=>(v[0]-p[0])*u[0]+(v[1]-p[1])*u[1];
    const roads=[spine,[access,q(along(access),-3)]];
    for(const row of yards) roads.push([row[1],q(along(row[1]),-3)]);
    if(roads.some(([a,b])=>!clearLine(a,b,v=>dry(index(v))))) {
      localAccess.pop();
      for(const k of reserved) if(!prior.has(k)) reserved.delete(k);
      continue;
    }
    ports.push({p,quay,access,yards,berths,road,roads});
  }
  const hubs=[...cities.map(c=>({...c,type:'city'})),
      ...airportSites.map(a=>({p:a.access,type:'airport',strength:population*.32})),
      ...ports.map(a=>({p:a.access,type:'port',strength:population*.28}))];
  // A bounded cost search. Only surveyed cells and the accepted network
  // can become goals. The previous heading prices sharp turns.
  function route(start,goal,mode,occupied=new Set()) {
    const cost=new Float64Array(size).fill(Infinity), prev=new Int32Array(size).fill(-1);
    const heap=[];
    function push(i,c) {
      let k=heap.length;
      while(k>0 && heap[(k-1)>>1][0]>c) {heap[k]=heap[(k-1)>>1];k=(k-1)>>1}
      heap[k]=[c,i];
    }
    if(!dry(start)||reserved.has(start)) return [];
    cost[start]=0; push(start,0);
    const high=mode==='highway', rail=mode==='rail';
    while(heap.length) {
      const [total,i]=heap[0], last=heap.pop();
      if(heap.length) {
        let k=0;
        while(2*k+1<heap.length) {
          let j=2*k+1;
          if(j+1<heap.length&&heap[j+1][0]<heap[j][0]) j++;
          if(heap[j][0]>=last[0]) break;
          heap[k]=heap[j];k=j;
        }
        heap[k]=last;
      }
      if(cost[i]!==total) continue;
      if(goal(i)) {
        const path=[];
        for(let at=i;at!==-1;at=prev[at]) path.push(at);
        return path.reverse();
      }
      const [x,y]=xy(i);
      for(const [dx,dy] of directions) {
        const j=i+dx+dy*W;
        if(x+dx<1||y+dy<1||x+dx>=W-1||y+dy>=H-1||reserved.has(j)) continue;
        if(dx&&dy&&(reserved.has(i+dx)||reserved.has(i+dy*W))) continue;
        if(!dry(j)&&!high&&!rail) continue;
        const run=dx&&dy?Math.SQRT2:1, rise=abs(height[i]-height[j]);
        const grade=rise/(250*run);
        if(grade>(rail ? .085 : .13)) continue;
        const turn=prev[i]!==-1&&i-prev[i]!==j-i;
        const core=high?max(0,9-hubDistance[j])*.8:0;
        const occupiedCost=occupied.has(j)?(rail?4:2):0;
        const price=total+run*(1+core+(dry(j)?0:11)+grade*grade*(rail?2100:930)+occupiedCost)+
          (turn?(high?2.3:rail?3.4:.35):0);
        if(price<cost[j]) {cost[j]=price;prev[j]=i;push(j,price)}
      }
    }
    return [];
  }

  const highways=[], rails=[], feeders=localAccess, streets=[], buildings=[];
  const graph=new Map(), railSet=new Set(), exits=[], highwayCells=new Set();
  function link(a,b) {
    if(!graph.has(a)) graph.set(a,new Set());
    graph.get(a).add(b);
    highwayCells.add(a);
  }
  function accept(path) {
    // A transfer needs dry room and at most four incident arms. A new
    // terminal must have a real public approach on the same landmass.
    const added=[];
    for(let k=0;k<path.length;k++) {
      const i=path[k], arms=graph.get(i);
      if(!arms) continue;
      const degree=new Set([...arms,...path.slice(max(0,k-1),k),...path.slice(k+1,k+2)]).size;
      if(degree>4||degree>arms.size&&!dry(i)) return false;
      if(degree>arms.size&&degree>2) added.push(i);
    }
    const transfers=[...graph].filter(([i,a])=>a.size>2).map(([i])=>i);
    if(added.some(i=>[...transfers,...added].some(j=>i!==j&&dist(xy(i),xy(j))<6))) return false;
    if([path[0],path.at(-1)].some(i=>!graph.has(i)&&
      !route(i,j=>hubs.some(h=>index(h.p)===j),'local').length)) return false;
    for(let k=1;k<path.length;k++) {link(path[k-1],path[k]);link(path[k],path[k-1])}
    highways.push(path.map(xy));
    return true;
  }
  function gateway(hub,target) {
    let best=Infinity, winner=-1;
    const r=hub.type==='city'?hub.r*.75:5;
    for(let t=0;t<40;t++) {
      const p=plus(hub.p,angle(t*PI/20),r), i=index(p);
      if(!landFree(p)||slope[i]>14||hubDistance[i]<4) continue;
      const score=slope[i]+.34*dist(p,target)+abs(height[i]-height[index(hub.p)])*.12;
      if(score<best) {best=score;winner=i}
    }
    return winner;
  }
  // Choose the strongest city pair first, then attach further markets to
  // their best accessible point. A failed bid never supplies a spare plan.
  const pairs=[];
  for(let i=0;i<cities.length;i++) for(let j=i+1;j<cities.length;j++) {
    const a=hubs[i],b=hubs[j];
    pairs.push({a,b,score:a.strength*b.strength/(20+dist(a.p,b.p))});
  }
  for(const {a,b} of pairs.sort((u,v)=>v.score-u.score)) {
    const x=gateway(a,b.p),y=gateway(b,a.p);
    if(x<0||y<0) continue;
    const path=route(x,i=>i===y,'highway');
    if(path.length<8||path.filter(i=>!dry(i)).length>path.length*.22) continue;
    if(accept(path)) break;
  }
  // If two unserved centres face one another across the trunk, give
  // them a chance to share one four-leg interchange before growing spurs.
  for(const {a,b} of pairs) {
    if(!graph.size||min(a.strength,b.strength)<.56) continue;
    const road=[...graph.keys()].map(xy);
    if(nearest(a.p,road)<a.r+4||nearest(b.p,road)<b.r+4) continue;
    const x=gateway(a,b.p),y=gateway(b,a.p);
    if(x<0||y<0) continue;
    const cross=[...graph].filter(([i,legs])=>legs.size===2&&dry(i)&&slope[i]<9)
      .map(([i])=>({i,run:dist(xy(i),xy(x))+dist(xy(i),xy(y))}))
      .sort((u,v)=>u.run-v.run);
    const direct=dist(xy(x),xy(y));
    for(const {i,run} of cross.slice(0,3)) {
      if(run>direct*1.13) break;
      const left=route(x,j=>j===i,'highway',highwayCells);
      const right=route(y,j=>j===i,'highway',highwayCells);
      if(min(left.length,right.length)<9) continue;
      const path=left.concat(right.slice(0,-1).reverse());
      if(new Set(path).size!==path.length||path.filter(k=>graph.has(k)).length!==1) continue;
      if(path.length>1.36*direct||path.filter(k=>!dry(k)).length>.15*path.length) continue;
      if(accept(path)) break;
    }
  }
  for(const h of hubs.slice().sort((a,b)=>b.strength-a.strength)) {
    if(!graph.size) break;
    const closest=[...graph.keys()].sort((a,b)=>dist(h.p,xy(a))-dist(h.p,xy(b)))[0];
    const access=dist(h.p,xy(closest));
    if(access<(h.type==='city'?h.r+3:13)||h.strength<.5) continue;
    const start=gateway(h,xy(closest));
    const path=route(start,i=>graph.has(i),'highway');
    if(path.length<9||!dry(path.at(-1))||path.filter(i=>!dry(i)).length>path.length*.22) continue;
    accept(path);
  }

  // A long backtrack between two busy approaches can earn a new arc.
  // Reprice on the accepted network. Never close a ring unconditionally.
  const ends=[...graph].filter(([i,a])=>a.size===1).map(([i])=>i);
  const detours=[];
  for(const start of ends) {
    const visits=new Map([[start,0]]);
    for(const [i,length] of visits) for(const j of graph.get(i)) {
      if(!visits.has(j)) visits.set(j,length+dist(xy(i),xy(j)));
    }
    for(const target of ends) {
      if(target<=start||!visits.has(target)) continue;
      const direct=dist(xy(start),xy(target)), existing=visits.get(target);
      const load=min(demandAt(start),demandAt(target));
      if(direct>=14&&existing>direct*1.55&&load>1.45)
        detours.push({start,target,existing,benefit:load*(existing-direct)});
    }
  }
  for(const {start,target,existing} of detours.sort((a,b)=>b.benefit-a.benefit).slice(0,4)) {
    const path=route(start,i=>i===target,'highway',highwayCells);
    const run=path.reduce((n,i,k)=>k?n+dist(xy(i),xy(path[k-1])):0,0);
    if(path.length<10||run>existing*.72||path.filter(i=>!dry(i)).length>.12*path.length) continue;
    if(path.slice(1,-1).some(i=>graph.has(i))) continue;
    if(accept(path)) break;
  }

  // Every highway end transitions to a distributor. Crossings on the
  // intervening trunk need a separate movement decision.
  const terminals=[];
  for(const [i,arms] of graph) if(arms.size===1) {
    const path=route(i,j=>hubs.some(h=>index(h.p)===j),'local',highwayCells);
    if(!path.length) throw Error('A highway lost its public approach');
    feeders.push(path.map(xy));
    terminals.push(xy(i));
  }
  // Rail is priced independently and can grow in any direction. A quay
  // may exist without a railway and a train can serve an inland district.
  const bidders=hubs.filter(h=>h.strength>.53||h.type!=='city')
    .sort((a,b)=>b.strength-a.strength);
  for(const h of bidders) {
    const start=index(h.p);
    if(railSet.has(start)) continue;
    if(!railSet.size) {railSet.add(start);continue}
    const path=route(start,i=>railSet.has(i),'rail',highwayCells);
    if(path.length<4||path.filter(i=>!dry(i)).length>path.length*.12) continue;
    if(rails.length===0) stations.push(xy(path.at(-1)));
    stations.push(xy(start));
    path.forEach(i=>railSet.add(i));
    rails.push(path.map(xy));
  }

  // Fit platform strips and freight sidings to the actual station throat.
  // A side with water or another reservation cannot supply a platform.
  const platforms=[], sidings=[];
  for(const p of stations) {
    const freight=ports.some(h=>index(h.access)===index(p));
    const path=rails.find(line=>index(line[0])===index(p)) ??
      rails.find(line=>index(line.at(-1))===index(p))?.slice().reverse();
    if(!path) continue;
    const axis=angle(Math.atan2(path[1][1]-p[1],path[1][0]-p[0]));
    let len=dist(p,path[1]);
    for(const q of path.slice(2,5)) {
      const along=dist(p,q);
      if(dist(local(p,axis,along,0),q)>.01) break;
      len=along;
    }
    const ok=q=>landFree(q)&&!highwayCells.has(index(q));
    for(const sign of [-1,1]) {
      const a=local(p,axis,0,.44*sign), b=local(p,axis,min(len,freight?3.5:1.4),.44*sign);
      if(!clearLine(a,b,ok)) continue;
      platforms.push([a,b]);
      if(freight&&len>2) {
        const q=local(p,axis,1,.7*sign), t=local(p,axis,len,.7*sign);
        if(clearLine(p,q,ok)&&clearLine(q,t,ok)) sidings.push([p,q,t]);
      }
    }
  }
  // Detect actual branch points and choose their transfer strategy from
  // approach angle, demand and room in each quadrant.
  function junction(i,system,arms,load,role) {
    const p=xy(i), space=[];
    for(let a=0;a<4;a++) {
      let free=0;
      for(let t=0;t<6;t++) for(let r=1;r<6;r++) {
        const q=plus(p,angle((a+(t+.5)/6)*PI/2),r), k=index(q);
        if(landFree(q)&&slope[k]<10&&!railSet.has(k)) free++;
      }
      space.push(free/30);
    }
    const room=space.reduce((a,b)=>a+b)/4;
    const balance=space[0]+space[2]-space[1]-space[3];
    const bearing=[...arms].map(j=>Math.atan2(xy(j)[1]-p[1],xy(j)[0]-p[0]));
    const straight=bearing.some(a=>bearing.some(b=>cos(b-a)<-.97));
    const dense=hubDistance[i]<11;
    const wet=height[i]<15||space.some(v=>v<.58);
    const low=min(...space), high=max(...space), bias=space[0]+space[1]-space[2]-space[3];
    // Compare full-movement designs. Partial movements require a proven
    // replacement path and experimental families need separate lane solvers.
    // Scores favour a match to the room, relief and demand at this junction.
    const bids=[];
    function bid(id,targetRoom,targetLoad,bonus=0) {
      const price=abs(targetRoom-room)*2.2+abs(targetLoad-load)*.53-bonus;
      bids.push({id,price});
    }
    if(system&&arms.size===3) {
      bid('flying-y',.85,2.45,straight?-1.6:1.8);
      bid('semi-t',.78,2.6,wet ? .2 : 0);
      bid('directional-t',.91,3.6,dense ? .2 : 0);
      if(high>.82) {
        bid('trumpet-in',.94,1.9,bias*.4);
        bid('trumpet-out',.94,1.9,-bias*.4);
      }
      if(low>.8) bid('double-loop',1,1.25);
    } else if(system) {
      bid('stack',.6,3.9,dense ? .42 : 0);
      bid('turbine-stack',.81,3.3);
      bid('windmill',.91,3.1);
      bid('turbine',1,3.9);
      if(high>.8) bid('loop-stack',.79,2.92,abs(bias)*.24);
      if(low>.65) bid('clover-flyover',.91,2.25);
      bid('cloverstack',.88,2.6,abs(balance)*.35);
      bid('cloverstack-adjacent',.86,2.65,abs(bias)*.35);
      if(low>.6) bid('clover-turbine',.97,2.65);
      if(low>.8) bid('clover-cd',.98,1.95);
      if(low>.94&&load<1.25) bid('clover',1,1.15);
    } else {
      bid('spui',.52,1.55);
      bid('offset',.62,1,abs(bias)*.15);
      bid('tight',.65,.83,dense ? .13 : 0);
      bid('compressed',.81,.88,dense ? .12 : 0);
      bid('diamond',.98,.86);
      bid('ddi',.94,1.7,role==='airport' ? .16 : 0);
      bid('displaced',.88,1.4);
      bid('volleyball',.98,2.5);
      if(!dense&&room>.8) bid('stacked-circle',.88,2.14);
      if(dense&&room>.68) {
        bid('split',.8,1.16);
        bid('frontage',.93,1.33);
      }
      if(!dense||load<.9) {
        bid('roundabout',.79,.45);
        bid('dumbbell',.95,.54);
        bid('dogbone',.86,.65);
        bid('mixed',.74,.73,abs(bias)*.11);
      }
      if(high>.85&&role!=='airport') {
        if(low<.68) {
          bid('parclo-entry',.78,.96,balance*.18);
          bid('parclo-exit',.78,.96,-balance*.18);
        }
        if(low>.87) bid('parclo-3loop',.97,1.1);
        const n=space.filter(x=>x>.77).length;
        const quadrants=clamp(n,2,4);
        const freight=role==='port' ? .46 : 0;
        bid('parclo-a'+quadrants,.91,1.33,freight+balance*.25);
        bid('parclo-b'+quadrants,.91,1.33,freight-balance*.25);
        bid('parclo-ab'+quadrants,.91,1.38,freight+abs(bias)*.25);
      }
    }
    bids.sort((a,b)=>a.price-b.price);
    const {id}=bids[0];
    return {id,p,system,role,room,load,space,bids,legs:system?arms.size:4,
      profile:wet?'Viaduct':dense?'Open cut':'Overpass',
      params:{spread:.85+room*.3,reach:.85+.3*clamp(load/2,0,1),
        loop:.85+.3*max(...space),skew:clamp(balance*.13,-.15,.15)}};
  }
  function demandAt(i) {
    return hubs.reduce((sum,h)=>sum+h.strength/(1+dist(xy(i),h.p)/18),0);
  }
  for(const [i,arms] of graph) if(arms.size>=3) {
    exits.push(junction(i,true,arms,demandAt(i),'transfer'));
  }
  // Rank all eligible interior nodes, then route the public approaches
  // through available dry ground. Adjacent catchments may share one exit.
  for(const h of hubs.slice().sort((a,b)=>b.strength-a.strength)) {
    const options=[];
    for(const [i,arms] of graph) {
      const p=xy(i);
      if(arms.size!==2||!dry(i)||railSet.has(i)||slope[i]>11) continue;
      if(nearest(p,terminals)<7||nearest(p,exits.map(e=>e.p))<8) continue;
      const reach=dist(p,h.p);
      if(reach>27||reach<2) continue;
      const score=reach+slope[i]*.6-3*demandAt(i);
      options.push({i,score});
    }
    for(const {i} of options.sort((a,b)=>a.score-b.score).slice(0,9)) {
      const path=route(index(h.p),j=>j===i,'local',highwayCells);
      if(path.length<3||path.length>35||path.slice(0,-1).some(k=>graph.has(k))) continue;
      const entry=junction(i,false,graph.get(i),h.strength,h.type);
      // Extend the crossroad across the trunk to an actual dry landing.
      const q=xy(path.at(-2)), p=entry.p;
      const out=plus(p,[p[0]-q[0],p[1]-q[1]],2.5);
      if(!clearLine(p,out,q=>landFree(q)&&(index(q)===i||!graph.has(index(q))))) continue;
      feeders.push([h.p,...path.map(xy),out]);
      exits.push(entry);
      break;
    }
  }
  // Expand a street graph from each core. Vary block lengths, retention
  // and bearing by local demand and terrain. No district outlines are loaded.
  const occupied=new Set();
  for(const city of cities) {
    const {p,i,r,strength}=city;
    const bearing=Math.atan2(height[i+1]-height[i-1],height[i-W]-height[i+W]);
    const u=angle(bearing+(.5-noise(i,907))*.45);
    // Asymmetric growth follows the local terrain and nearby distributors.
    const aspect=.64+noise(i,80)*.84, warp=noise(i,99);
    const reachAt=(x,y)=>hypot(x*aspect,y/aspect);
    const extent=max(aspect,1/aspect)*r;
    const spacing=clamp(1.44-strength*.56,.67,1.36);
    const axes=[0,1].map(axis=>{
      const values=[0];
      for(const sign of [-1,1]) {
        let s=0;
        for(let k=0;abs(s)<extent;k++) {
          s+=sign*spacing*(.7+.72*noise(i+sign*k,201+axis));
          values.push(s);
        }
      }
      return values.sort((a,b)=>a-b);
    });
    const at=(x,y)=>local(p,u,x+warp*1.35*sin(y*.29+x*.08),
        y+(1-warp)*1.4*sin(x*.26));
    const pending=[[axes[0].indexOf(0),axes[1].indexOf(0)]], seen=new Set();
    const clear=q=>landFree(q)&&!graph.has(index(q))&&!railSet.has(index(q));
    while(pending.length) {
      const [a,b]=pending.pop(), key=a*256+b;
      if(seen.has(key)) continue;
      seen.add(key);
      const x=axes[0][a], y=axes[1][b], point=at(x,y);
      for(const [da,db] of [[1,0],[0,1],[-1,0],[0,-1]]) {
        const nx=axes[0][a+da],ny=axes[1][b+db], nextKey=(a+da)*256+b+db;
        if(nx===undefined||ny===undefined||seen.has(nextKey)) continue;
        const to=at(nx,ny), idx=index(to);
        if(!landFree(to)||slope[idx]>14||reachAt(nx,ny)>r*(.15+suitable[idx]+.68*field(to[0],to[1],7,131))) continue;
        if(!clearLine(point,to)||noise(key+i,nextKey)>.98-.09*dist(p,to)/r) continue;
        streets.push([point,to]);
        pending.push([a+da,b+db]);
      }
      if(axes[0][a+1]===undefined||axes[1][b+1]===undefined) continue;
      const lot=at((x+axes[0][a+1])/2,(y+axes[1][b+1])/2), j=index(lot);
      if(!clear(lot)||occupied.has(j)||noise(key,i)>.96-.4*dist(p,lot)/r) continue;
      occupied.add(j);
      buildings.push({p:lot,weight:strength/(1+dist(p,lot)/4)});
    }
  }
  // Call a structure a candidate only. Detailed vertical geometry must
  // use the final street crossings and the true surface and water triangles.
  const residential=new Set(streets.flatMap(line=>line.map(index)));
  const profiles=highways.map(line=>line.map(p=>{
    const i=index(p);
    if(!dry(i)) return 'bridge';
    if(hubDistance[i]>13&&!railSet.has(i)&&!residential.has(i)) return 'ground';
    const wet=directions.some(d=>height[index(plus(p,d,2))]<=0);
    return wet||height[i]<15||slope[i]>8||railSet.has(i)?'viaduct':'cut';
  }));
  return {seed,demand,W,H,height,profiles,centres,cities,airports:airportSites,ports,rails,stations,platforms,sidings,
    highways,streets,feeders,buildings,terminals,exits};
}
globalThis.planRegion=planRegion;
