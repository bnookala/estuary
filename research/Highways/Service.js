// Service junctions in the movement explorer. Geometry is in diagram units,
// relative to the crossing. Left-hand traffic, with a single mirror in the UI.
// Each point after the start is a line, quadratic or cubic, determined by arity.
function serviceTypes() {
  const W = [-455, -15], E = [455, -15], N = [15, -285], S = [-15, 285];
  const north = [-15, -285], south = [15, 285];
  const cross = { WE: [W, E], NS: [N, south] };
  const opposite = { W:'E', E:'W', N:'S', S:'N' };
  const end = segment => segment.slice(-2);
  const rotate = path => path.map(segment => segment.map(value => -value));
  const halfTurn = key => opposite[key[0]] + opposite[key[1]];
  function reverse(path) {
    // Reverse controls as well as endpoints. Reflect across the vertical axis
    // to keep the driving side when exchanging entrance and exit loops.
    const inverse = [end(path.at(-1))];
    for (let i=path.length-1; i>0; i--) {
      const segment = path[i], points = [];
      for (let j=segment.length-4; j>=0; j-=2) points.push(segment[j],segment[j+1]);
      inverse.push(points.concat(end(path[i-1])));
    }
    return inverse.map(segment => segment.map((v,i) => i%2 ? v : -v));
  }
  function svg(path) {
    return path.map((segment,i) => {
      const command = i===0 ? 'M' : ['', 'L', 'Q', 'C'][segment.length/2];
      return command+segment.map((value,k) => +(value+(k%2?325:500)).toFixed(2)).join(' ');
    }).join(' ');
  }

  // A half is the two exits from the west and two entrances to the east.
  // A second, independently fitted half supplies the westbound highway.
  function assemble(top, bottom=top, through=cross, allow=null, extra=[]) {
    const segments = { ...top }, paths = {}, roads = [];
    for (const [key,path] of Object.entries(bottom)) segments[halfTurn(key)] = rotate(path);
    for (const [key,path] of Object.entries(segments)) {
      if (allow && !allow.includes(key)) continue;
      paths[key] = svg(path);
      // Keep the shared approach and final departure on their native road.
      const branch = [end(path[1]), ...path.slice(2,-1)];
      roads.push({ d:svg(branch), kind:'ramp', level:0 });
    }
    for (const path of extra) roads.push({d:svg(path), kind:'local', level:0});
    for (const [key,path] of Object.entries(through)) {
      const other = halfTurn(key);
      if (!through[other]) paths[other] = svg(rotate(path));
      paths[key] = svg(path);
    }
    for (const key of ['NS','SN','WE','EW']) {
      const main = key==='WE'||key==='EW';
      roads.push({d:paths[key], kind:main?'main':'local', level:main?1:0});
    }
    return { paths, roads };
  }

  // Both turns at a terminal share the taper between freeway and local street.
  function arms(p,t,anchor=66) {
    const x = 346*p.reach;
    const off = [W,[-x,-15],[-x*.73,-15,-(anchor+x)*.5,-t,-anchor,-t]];
    const on = [[(anchor+x)*.5,-t,x*.73,-15,x,-15],E];
    return {off,on};
  }
  function diamond(p, t, frontage=false) {
    const r = Math.min(t*.55,43*p.loop);
    let {off,on} = arms(p,t);
    if (frontage) {
      const x=365*p.reach;
      off=[W,[-x,-15],[-x*.8,-15,-x*.73,-t,-x*.51,-t],[-66,-t]];
      on=[[x*.51,-t],[x*.73,-t,x*.8,-15,x,-15],E];
    }
    return {
      WN:[...off,[-15,-t,-15,-t-r],north],
      WS:[...off,[15-r,-t],[15,-t,15,-t+r],south],
      NE:[N,[15,-t-r],[15,-t,66,-t],...on],
      SE:[S,[-15,-t+r],[-15,-t,-15+r,-t],[66,-t],...on]
    };
  }
  function ordinary(p, scale, allow=null) {
    const top = diamond(p,scale*p.spread);
    return assemble(top,top,cross,allow);
  }
  function frontage(p) {
    const t=103*p.spread;
    const top=diamond(p,t,true);
    const track=[[-455,-t],[455,-t]];
    return assemble(top,top,cross,null,[track,rotate(track)]);
  }

  // Split diamond. Separate one-way crossings feed opposite directions. The
  // parallel streets carry vehicles between the two signal pairs.
  function split(p) {
    const t=108*p.spread, dx=115*p.loop, join=dx+39;
    const {off,on}=arms(p,t,join);
    const approach=[N,[15,-252],[15,-210,dx,-209,dx,-158]];
    const departure=[[dx,209,15,210,15,252],south];
    const ns=[...approach,[dx,158],...departure];
    const top={
      WN:[...off,[-dx,-t,-dx,-158], ...rotate(departure)],
      WS:[...off,[dx-35,-t],[dx,-t,dx,-t+35],[dx,158],...departure],
      NE:[...approach,[dx,-t,join,-t],...on],
      SE:[...rotate(approach),[-dx,-t+35],[-dx,-t,-dx+35,-t],[join,-t],...on]
    };
    return assemble(top,top,{WE:cross.WE,NS:ns});
  }

  // A single point concentrates the crossing turns at the centre. The other
  // four turns have separate paths outside the central junction.
  function singlePoint(p) {
    const x=334*p.reach, a=x*.62, t=124*p.spread;
    const off=[W,[-x,-15],[-x*.85,-15,-a-45,-t*.45,-a,-t*.45]];
    const on=[[a+45,-t*.45,x*.85,-15,x,-15],E];
    const top={
      WN:[...off,[-a*.52,-t*.45,-15,-t,-15,-t-52],north],
      WS:[...off,[-a*.55,-t*.45,15,-12,15,t*.74],south],
      NE:[N,[15,-t-52],[15,-t,a*.52,-t*.45,a,-t*.45],...on],
      SE:[S,[-15,t*.74],[-15,-12,a*.55,-t*.45,a,-t*.45],...on]
    };
    return assemble(top);
  }

  function diverging(p) {
    const t=146*p.spread, h=42*p.loop, dx=32*p.loop;
    const {off,on}=arms(p,t,151);
    const ns=[N,[15,-t-h],[15,-t+h*.1,-dx,-t-h*.1,-dx,-t+h],[-dx,t-h],
      [-dx,t+h*.1,15,t-h*.1,15,t+h],south];
    const top={
      WN:[...off,[-55,-t,-15,-t-h,-15,-t-h-27],north],
      WS:[...off,[-74,-t,-dx,-t+h,-dx,-t+h+29],...ns.slice(3)],
      NE:[N,[15,-t-h-27],[15,-t-h,55,-t,151,-t],...on],
      SE:[...rotate(ns.slice(0,3)),[dx,-t+h+29],[dx,-t+h,74,-t,151,-t],...on]
    };
    return assemble(top,top,{WE:cross.WE,NS:ns});
  }
  function displaced(p) {
    const t=156*p.spread, dx=56*p.loop;
    const top=diamond(p,t);
    const {on}=arms(p,t,115);
    top.NE=[N,[15,-t-62],[15,-t-23,63,-t,115,-t],...on];
    // Only the crossing turn changes side in advance. Continuing vehicles
    // stay on their usual side, unlike the two full crossovers in a DDI.
    top.SE=[S,[-15,62],[-15,18,dx,21,dx,-26],[dx,-t+51],
      [dx,-t,115,-t],...on];
    return assemble(top);
  }

  // Parclo A uses an entrance loop in advance of the crossing. A two-quadrant
  // half shares the loop at a local tee. An unrestricted half has a separate
  // outer ramp for the near turn. Reversing all flows produces a B half.
  function loops(p, type, open) {
    const r=50*p.loop, h=39*p.spread, d=48*p.spread, k=r*.552285;
    const x=-d-r, y=-h-r, top=y-r;
    const t=-top+48;
    const base=diamond(p,t);
    const arc=[[x-k,top,x-r,y-k,x-r,y],[x-r,y+k,x-k,-h,x,-h],
      [x+53,-h,-56,-15,-7,-15],E];
    base.SE=[S,[-15,-23],[-15,-54,-d,y+33,-d,y],[-d,y-k,x+k,top,x,top],...arc];
    if(!open) base.NE=[N,[15,top-33],[15,top,-23,top],[x,top],...arc];
    if(type==='A') return base;
    return {WN:reverse(base.NE),WS:reverse(base.SE),NE:reverse(base.WN),SE:reverse(base.WS)};
  }
  function threeLoop(p) {
    const a=loops(p,'A',true), b=loops(p,'B',true);
    return assemble({...a,WS:b.WS},a);
  }

  // Positive angles turn clockwise in SVG coordinates. The entry and exit
  // directions use the actual tangent, including at the shared inner throat.
  function circle(p,cy,r,pinch=false,stack=false) {
    const quarter=Math.PI/2, angles={E:0,S:quarter,W:2*quarter,N:3*quarter};
    const offset=leg=>pinch&&leg==='S'?1.16:
      stack&&'NS'.includes(leg) ? .66 : cy===0&&'WE'.includes(leg) ? .63 : .39;
    const position=angle=>[r*Math.cos(angle),cy+r*Math.sin(angle)];
    function tangent(angle,travel) {
      const [x,y]=position(angle);
      return [x-travel*Math.sin(angle),y+travel*Math.cos(angle)];
    }
    function turn(a,b) {
      const from=angles[a]+offset(a);
      let to=angles[b]-offset(b);
      if (to < from) to+=4*quarter;
      const n=Math.ceil((to-from)/quarter), arc=(to-from)/n;
      const k=r*4/3*Math.tan(arc/4);
      const path=[];
      for(let i=0;i<n;i++) {
        const u=from+i*arc,v=u+arc;
        path.push([...tangent(u,k),...tangent(v,-k),...position(v)]);
      }
      return path;
    }
    const x=352*p.reach, j=r+64, roadY=cy===0 ? -r*.39 : cy-15;
    const fromW=angles.W+offset('W'),toE=angles.E-offset('E');
    const west=[W,[-x,-15],[-x*.75,-15,-j-53,roadY,-j,roadY],
      [-j+34,roadY,...tangent(fromW,-r*.3),...position(fromW)]];
    const east=[[...tangent(toE,r*.3),j-34,roadY,j,roadY],
      [j+53,roadY,x*.75,-15,x,-15],E];
    const entry={},exit={};
    for (const leg of ['N','S']) {
      const sign=leg==='N'?-1:1, reverse=leg==='S'&&cy!==0;
      const a=angles[leg]+offset(leg),b=angles[leg]-offset(leg);
      const far=reverse?0:sign*285;
      const near=reverse?cy*.21:cy+sign*(r+43);
      const ctl=reverse?17:27;
      entry[leg]=[[-sign*15,far],[-sign*15,near],
        [-sign*15,near-sign*ctl,...tangent(a,-r*.33),...position(a)]];
      exit[leg]=[[...tangent(b,r*.33),sign*15,near-sign*ctl,sign*15,near],[sign*15,far]];
    }
    if (stack) {
      for (const leg of ['N','S']) {
        const side=leg==='N'?1:-1;
        const a=angles[leg]+offset(leg),b=angles[leg]-offset(leg);
        entry[leg]=[[15*side,-285*side],[15*side,-255*side],
          [15*side,-207*side,...tangent(a,-r*.5),...position(a)]];
        exit[leg]=[[...tangent(b,r*.5),-15*side,-207*side,-15*side,-255*side],[-15*side,-285*side]];
      }
    }
    return {
      WN:[...west,...turn('W','N'),...exit.N],
      WS:[...west,...turn('W','S'),...exit.S],
      NE:[...entry.N,...turn('N','E'),...east],
      SE:[...entry.S,...turn('S','E'),...east],
      NS:[...entry.N,...turn('N','S'),...exit.S],
      SN:[...entry.S,...turn('S','N'),...exit.N]
    };
  }
  function circular(p,pair=false,pinch=false) {
    const radius=pair?54*p.loop:122*p.spread;
    const cy=pair?-141*p.spread:0;
    const {WN,WS,NE,SE,NS,SN}=circle(p,cy,radius,pinch);
    if (!pair) return assemble({WN,WS,NE,SE},undefined,{WE:cross.WE,NS,SN});
    const join=(a,b)=>[...a,...rotate(b.slice(1))];
    const top={WN,WS:join(WS,SN),NE,SE:rotate(join(NS,SE))};
    return assemble(top,top,{WE:cross.WE,NS:join(NS,SN)});
  }

  // Allow a free-flow crossing on a second deck. All terminal movements
  // use the lower level. The highway and arterial through paths stay intact.
  function multiLevel(p,ring=false) {
    let result;
    if (ring) {
      const {WN,WS,NE,SE}=circle(p,0,135*p.spread,false,true);
      result=assemble({WN,WS,NE,SE});
    } else {
      const q=117*p.loop,t=109*p.spread,r=36;
      const {off,on}=arms(p,t,q+r);
      const approach=[N,[15,-253],[15,-208,q,-208,q,-t-r]];
      const departure=[[q,208,15,208,15,253],south];
      const top={
        WN:[...off,[-q,-t,-q,-t-r],...rotate(departure)],
        WS:[...off,[q-r,-t],[q,-t,q,-t+r],[q,t+r],...departure],
        NE:[...approach,[q,-t,q+r,-t],...on],
        SE:[...rotate(approach),[-q,-t+r],[-q,-t,-q+r,-t],[q+r,-t],...on]
      };
      result=assemble(top);
    }
    for(const road of result.roads) if (road.kind==='local') road.level=2;
    return result;
  }

  // An offset signal can keep its intersection outside the bridge. Extend
  // the crossing ramps beneath the highway to the opposite-side terminal.
  function offsetPoint(p) {
    const t=115*p.spread, a=325*p.reach, j=76*p.loop;
    const top=diamond(p,t+16), y=t-16;
    const off=[W,[-a,-15],[-a*.58,-15,-a*.62,y,-j,y]];
    const on=[[a*.62,y,a*.58,-15,a,-15],E];
    // The second half will be rotated onto the southern carriageway.
    const bottom={
      WN:[...off,[-15,y,-15,y-47],north],
      WS:[...off,[15,y,15,y+46],south],
      NE:[N,[15,y-47],[15,y,j,y],...on],
      SE:[S,[-15,y+46],[-15,y,j,y],...on]
    };
    return assemble(top,bottom);
  }

  // One circulating terminal and one ordinary signal. Only the routes
  // traversing the northern terminal should follow part of its ring.
  function mixed(p) {
    const {WN,WS,NE,SE,NS,SN}=circle(p,-141*p.spread,54*p.loop);
    const top={WN,WS:[...WS,south],NE,SE:[S,...SE]};
    const lower=diamond(p,123*p.spread);
    lower.WS=[...lower.WS.slice(0,-1),...rotate(SN)];
    lower.SE=[...rotate(NS),...lower.SE.slice(1)];
    return assemble(top,lower,{WE:cross.WE,NS:[...NS,south],SN:[S,...SN]});
  }

  const types=[];
  let group='Diamond and crossover';
  function add(id,name,detail,build,complete=true) {
    types.push({id,name,detail,group,build,complete,legs:4});
  }
  add('diamond','Conventional diamond','Four ramps meet the cross street at two junctions. Both turns leaving the same highway direction share one exit.',p=>ordinary(p,155));
  add('compressed','Compressed diamond','Shorter ramp approaches and closer terminals consume less land. Check the waiting space between signals.',p=>ordinary({...p,reach:p.reach*.86},103));
  add('tight','Tight urban diamond','Squeeze the terminals close to the bridge. Both signals must release traffic together to keep the short link clear.',p=>ordinary({...p,reach:p.reach*.73},61));
  add('split','Split diamond','A pair of one-way streets carries the arterial in opposite directions. Traffic can pass through several signals to reach the correct ramp.',split);
  add('frontage','Frontage road diamond','Continuous one-way service roads carry the ramp traffic alongside the highway. The matrix covers the highway and cross street only.',frontage);
  add('spui','Single-point urban interchange','Crossing turns meet at one signal below the highway. The outside turns have their own slip roads.',singlePoint);
  add('offset','Offset single point','All four ramps meet the arterial on one side of the highway. Two ramps extend under the deck to reach the common signal.',offsetPoint);
  add('volleyball','Three-level diamond','Each through road has a separate deck. Four signalized corners exchange vehicles between the two roads below.',p=>multiLevel(p));
  add('ddi','Diverging diamond','Two crossovers switch the arterial to the opposite side between ramp terminals. The highway keeps its original driving side.',diverging);
  add('displaced','Displaced turn diamond','The turning lanes cross opposing street traffic early and pass through the bridge area on the outside. Through traffic stays on its normal side.',displaced);
  group='Roundabouts';
  add('roundabout','Single roundabout','All four ramps meet one circulating road beneath the highway. Yield before entering the circle.',p=>circular(p));
  add('dumbbell','Double roundabout','One roundabout on each side of the highway distributes ramp traffic. The cross street links the circles.',p=>circular(p,true));
  add('dogbone','Dogbone','Teardrop islands guide drivers through the central throat. Each terminal omits the inward side of a complete circle.',p=>circular(p,true,true));
  add('stacked-circle','Three-level roundabout','Both through roads bypass the circle. Only transfers yield at the entries into the circulating road.',p=>multiLevel(p,true));
  add('mixed','Roundabout and signal','One terminal circulates around an island. The tighter terminal on the other side has a conventional intersection.',mixed);
  group='Partial cloverleaf';
  for (const family of ['A','B','AB']) {
    for (const count of [2,3,4]) {
      const code=family+count;
      const description=family==='A'?'Entering traffic uses the two loops.':
        family==='B'?'Exiting traffic uses the two loops.':'One loop serves entries and one serves exits on the same side of the arterial.';
      const extent=count===2?'Two quadrants stay clear. Both near turns share the loops.':
        count===3?'One additional direct ramp leaves a single quadrant clear.':'Separate near turns require all four quadrants.';
      add('parclo-'+code.toLowerCase(),'Parclo '+code,description+' '+extent,
        p=>assemble(loops(p,family[0],count>=3),loops(p,family.at(-1),count===4)));
    }
  }
  add('parclo-3loop','Three-loop partial cloverleaf','Three turning streams use loops. Verify the weave on the side where an entry is followed immediately by an exit.',threeLoop);
  for (const [id,name,letter] of [['entry','entrance','A'],['exit','exit','B']]) {
    add('parclo-'+id,'Single '+name+' loop','A loop replaces one crossing turn. Conventional ramp terminals remain on the opposite side.',
      p=>assemble(loops(p,letter,true),diamond(p,127*p.spread)));
  }
  group='Limited access';
  for (const [id,name,keys,description] of [
    ['half','Half diamond','WN WS NW SW','The two ramps face one highway approach. The other end needs a complementary interchange.'],
    ['exit','Single exit','WN WS','A single off-ramp reaches either direction of the surface street. There is no return ramp.'],
    ['entrance','Single entrance','NE SE','Both surface approaches feed one highway direction. A separate interchange must serve returning traffic.'],
    ['paired','One-way ramp pair','WN WS NE SE','One carriageway has both an entrance and an exit. The opposite carriageway passes through.'],
    ['exits','Exit-only pair','WN WS EN ES','Both highway approaches can exit here. Drivers must join the highway elsewhere.'],
    ['entrances','Entrance-only pair','NE SE NW SW','The surface street feeds both highway directions. Neither carriageway has an exit here.'],
    ['three-ramp','Three-ramp diamond','WN WS NE SE EN ES','A missing entrance keeps the constrained quadrant clear. Route the missing movements through another interchange.'],
    ['directional','Near turns only','WN NE ES SW','Each ramp carries a near turn. There are no turns across opposing surface traffic.'],
    ['no-access','Crossing without access','','The roads pass on different levels. There are no ramps or turning movements.']
  ]) add(id,name,description,p=>ordinary(p,132,keys.split(' ')),false);
  return types;
}
globalThis.serviceTypes = serviceTypes;
