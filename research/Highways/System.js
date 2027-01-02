// System interchange topology studies. Coordinates are diagram units, not
// survey stations. Levels order the ink only. A physical fit still needs
// vertical profiles, transition lengths, structure depth and clearances.
function systemTypes() {
  'use strict';

  // Work looking east from the west arm, with left-hand traffic. A turn
  // rotates both the departure and receiving lane to the next compass arm.
  const arms = 'WNES';
  const lane = 15;
  const span = i => i % 2 ? 285 : 455;
  const key = (i, turn) => arms[i] + arms[(i + turn) % 4];

  function draw(i, segments) {
    const station = (x,y) => {
      const [u,v] = [[x,y],[-y,x],[-x,-y],[y,-x]][i];
      return Math.round((500+u)*100)/100+' '+Math.round((325+v)*100)/100;
    };
    return segments.map((s,k) => s.length === 2
      ? (k ? 'L' : 'M') + station(...s)
      : 'C'+station(s[0],s[1])+' '+station(s[2],s[3])+' '+station(s[4],s[5])).join(' ');
  }

  function survey(p, rule) {
    const paths = {}, roads = [];
    const {spread,reach,loop} = p;
    const length = i => Math.min(span(i)-22, i%2 ? 225*spread : 326*reach);
    const axis = i => i%2 ? spread : reach;
    // Each route begins and ends at the portal on the correct carriageway.
    // Background ramps stop at the split and join, avoiding false overdraw.
    function route(i, turn, shape, level) {
      const through = turn === 2;
      const start = [-span(i),-lane];
      const end = through ? [span(i),-lane] : turn === 1
        ? [-lane,-span(i+1)] : [lane,span(i+1)];
      const d = draw(i,[start,...shape,end]);
      paths[key(i,turn)] = d;
      const road = through ? d : draw(i,[
        ...(rule.legs===3 && i===1 ? [start] : []),
        ...shape,
        ...(rule.legs===3 && (i+turn)%4===1 ? [end] : [])
      ]);
      roads.push({d:road,kind:through?'main':'ramp',level});
    }

    function trunk(i) {
      const u=length(i), a=axis(i), q=rule.through;
      let shape=[];
      if (q === 'arc') {
        const r=121*loop;
        shape=[[-u,-lane],[-u*.64,-lane,-r*a,-r,0,-r],[r*a,-r,u*.64,-lane,u,-lane]];
      } else if (q === 'open') {
        const r=102*loop;
        shape=[[-u,-lane],[-u*.55,-lane,-u*.56,-r,0,-r],[u*.56,-r,u*.55,-lane,u,-lane]];
      } else if (q === 'braid') {
        const r=59*loop;
        shape=[[-u,-lane],[-u*.61,-lane,-u*.38,-r,0,-r],[u*.38,-r,u*.61,-lane,u,-lane]];
      } else if (q === 'swap') {
        const b=u*.22;
        shape=[[-u,-lane],[-u*.63,-lane,-u*.64,lane,b-u*.67,lane],
          [u*.67-b,lane],[u*.64,lane,u*.63,-lane,u,-lane]];
      } else if (q === 'crossing') {
        // An isolated overpass can offset the crossing point while
        // holding opposite lanes on the same underlying alignment.
        const y=(i<2?1:-1)*(axis(i+1)-1)*260-lane;
        shape=[[-u,-lane],[-u*.7,-lane,-u*.35,y,0,y],[u*.35,y,u*.7,-lane,u,-lane]];
      } else if (q === 'bow') {
        const y=(i===0?1:-1)*92*loop-lane;
        shape=[[-u,-lane],[-.57*u,-lane,-.38*u,y,0,y],[.38*u,y,.57*u,-lane,u,-lane]];
      }
      route(i,2,shape,i%2);
    }

    // A direct slip avoids the central reservation. Keep the tangent
    // lengths long enough to go around the adjacent loop, if present.
    function near(i) {
      const u=length(i), v=length(i+1);
      const curvature=rule.through==='arc' || rule.through==='open' ? .81 :
        rule.turns.includes('L') ? .74 : .58;
      route(i,1,[[-u,-lane],[-u*curvature,-lane,-lane,-v*curvature,-lane,-v]],0);
    }

    // Three quarter-arcs. The centre is offset from both receiving lanes,
    // so that changing loop radius never moves a merge off the lane.
    function leaf(i) {
      const cd=rule.cd, a=cd?42:lane;
      const r=(cd?27:37)*loop, c=a+r, o=c+r, k=.55228475*r;
      const u=length(i),v=length(i+1);
      const shape=cd ? [[-u,-lane],[-u*.63,-lane,-u*.68,-a,-u*.43,-a],[c,-a]] : [[c,-a]];
      shape.push([c+k,-a,o,-c+k,o,-c],[o,-c-k,c+k,-o,c,-o],[c-k,-o,a,-c-k,a,-c]);
      if (cd) shape.push([a,v*.43],[a,v*.68,lane,v*.63,lane,v]);
      route(i,3,shape,cd?i%2:0);
    }

    function across(i, type) {
      if(type==='L') { leaf(i); return; }
      const u=length(i)*.86, v=length(i+1)*.86;
      const layer=2+i%2;
      const shape=[];
      if(type==='I') {
        // Inside split, direct turn across the primary road.
        if (rule.through==='swap') {
          // Split and rejoin on the exchanged side of each highway.
          const a=length(i), b=length(i+1);
          shape.push([-a,-lane],[-a*.63,-lane,-a*.64,lane,-a*.45,lane],
            [-a*.2,lane,-lane,b*.2,-lane,b*.45],[-lane,b*.64,lane,b*.63,lane,b]);
        } else {
          const x=rule.through==='bow' && i===2 ? length(i) : .72*u;
          const y=rule.through==='bow' && i===1 ? length(i+1) : .72*v;
          shape.push([-x,-lane],[-.36*x,-lane,lane,.33*y,lane,y]);
        }
      } else if(type==='P') {
        // Pinavia study. The cross-turn follows a quarter of the
        // inner ring and uses its own approach and departure transitions.
        const r=86*loop, k=.55228475*r;
        shape.push([-u,-lane],[-.52*u,-lane,-.6*r,-r,0,-r],
          [k,-r,r,-k,r,0],[r,.6*r,lane,.52*v,lane,v]);
      } else if(type==='A') {
        // The through roads bow around inner, almost straight transfer arcs.
        const r=54*loop;
        shape.push([-u,-lane],[-u*.53,-lane,-r,lane,-r*.66,lane],
          [-r*.1,lane,-lane,r*.1,-lane,r*.66],[-lane,r,lane,v*.53,lane,v]);
      } else if(type==='B') {
        // A lower inside fork bends out across the bowed through lanes.
        const d=29*loop;
        shape.push([-u,-lane],[-u*.56,-lane,-d,lane,0,lane],
          [d,lane,lane,v*.56,lane,v]);
      } else if(type==='W') {
        // Windmill. Long diagonal approach, short turning nose, long merge.
        const b=loop*68;
        shape.push([-u,-lane],[-u*.52,-lane,-b*.56,-b,b*.28,-b],
          [b*1.25,-b,b,-b*.18,b*.8,b*.59],[b*.60,v*.58,lane,v*.55,lane,v]);
      } else if(type==='J') {
        // Depart eastbound, cross the spur first, then bend to join
        // southbound beyond the loop. The reflected case reverses travel.
        const r=135*loop;
        if(i===1) {
          shape.push([0,-lane],[r*.82,-lane,r,0,r,r*.78],
            [r,v*.64,lane,v*.62,lane,v]);
        } else {
          shape.push([-u,-lane],[-u*.62,-lane,-u*.64,-r,-r*.78,-r],
            [0,-r,lane,-r*.82,lane,0]);
        }
      } else {
        // A stack pairs opposite movements over the centre. Turbines
        // spread the transfers around the crossing instead.
        const r=type==='T'?65*loop:20*loop;
        const offset=type==='T'?39*loop:57*loop;
        shape.push([-u,-lane],[-u*.52,-lane,r-offset,-r-offset,r,-r],
          [r+offset,-r+offset,lane,v*.52,lane,v]);
      }
      route(i,3,shape,layer);
    }

    for(let i=0;i<4;i++) {
      if(rule.legs===4 || i%2===0) trunk(i);
      if(rule.near.includes(arms[i])) near(i);
      if(rule.turns[i]!=='-') across(i,rule.turns[i]);
    }
    return {paths,roads};
  }

  const types=[];
  // The four entries encode the far turn from W, N, E and S. Each
  // per-arm choice changes the path, loop occupancy or available trips.
  function add(id,name,family,detail,turns,options={}) {
    const legs=options.legs || 4, near=options.near ?? (legs===3?'WN':arms);
    const rule={...options,legs,near,turns};
    const complete=near.length+(legs===3?2:4)+turns.replaceAll('-','').length===legs*(legs-1);
    const group=!complete?'Partial highway connections':legs===3?'Three-way highways':
      family==='hybrid'?'Loop and flyover combinations':family==='experimental'?'Alternative four-way layouts':'Four-way highways';
    types.push({id,name,family,legs,complete,group,detail,build:p=>survey(p,rule)});
  }
  const tee={legs:3};

  add('directional-t','Directional T','directional',
    'Two through lanes continue along the trunk. Direct forks carry the crossing movements on separate decks. Check access to the inside lanes.', '-II-',tee);
  add('semi-t','Semi-directional T','directional',
    'Crossing turns peel away on the outside before rising over the trunk. Compare this with an inside fork where the approaches are short.', '-SS-',tee);
  add('flying-y','Flying Y','directional',
    'The mainline bends away from the third arm to leave space for two fast forks. All six movements remain available.', '-II-',{...tee,through:'bow'});
  add('trumpet-in','Trumpet · loop to spur','trumpet',
    'Traffic leaving the through highway takes the loop. The heavier return movement can use the long sweeping connector.', '-JL-',tee);
  add('trumpet-out','Trumpet · loop from spur','trumpet',
    'Traffic leaving the terminating highway takes the loop. Keep the slower turn clear of the upstream ramp queue.', '-LJ-',tee);
  add('double-loop','Double-loop T','clover',
    'Two loops serve the crossing turns on opposite sides of the spur. Test the slower ramps and the shared merge area.', '-LL-',tee);
  add('fork','Two-way fork','directional',
    'A trunk divides into two branches. Drivers on one branch cannot transfer directly to the other branch.', '-L--',{...tee,near:'W'});
  add('flyover-fork','Flying fork','directional',
    'The return movement from the spur uses a flyover. Traffic between the other two branches must use a different junction.', '-S--',{...tee,near:'W'});
  add('trunk-to-spur','One-way spur access','partial',
    'Both directions of the through highway feed an inbound spur. Return traffic needs a separately planned exit.', '--S-',{...tee,near:'W'});

  add('clover','Full cloverleaf','clover',
    'Four loops carry the crossing turns. An entering driver can encounter the next exit almost immediately. Check each weaving section.', 'LLLL');
  add('clover-cd','Cloverleaf with distributors','clover',
    'Parallel collector roads carry the loop traffic past the through carriageways. Weaving remains on those separate roads.', 'LLLL',{cd:true});
  add('stack','Four-level stack','stack',
    'Two opposing pairs of flyovers cross above the through decks. Vertical clearance and approach length govern the fit.', 'SSSS');
  add('turbine','Turbine','turbine',
    'All four crossing turns sweep around the centre. Offset crossings trade more land for shorter individual spans.', 'TTTT');
  add('windmill','Windmill','turbine',
    'Long sweeping approaches lead into tighter turning noses. Check speed transitions on each blade and preserve space outside the crossing.', 'WWWW');
  add('cloverstack','Cloverstack · opposite loops','hybrid',
    'Opposite loops stay on one approach axis. Flyovers on the other axis separate the busiest crossing movements.', 'LSLS');
  add('cloverstack-adjacent','Cloverstack · adjacent loops','hybrid',
    'Two neighbouring loops share one side of the site. The other side must fit the two crossing flyovers.', 'LLSS');
  add('clover-flyover','Three loops and a flyover','hybrid',
    'Convert one high-demand loop to a flyover. The other three loops retain their approach and merge paths.', 'SLLL');
  add('loop-stack','Single-loop stack','hybrid',
    'Keep one low-demand turn on a loop and route the other three across the junction on separate connectors.', 'LSSS');
  add('turbine-stack','Turbine and stack','hybrid',
    'The crossing ramps on one axis swing around the centre. A stacked pair stays close to the centre on the other axis.', 'TSTS');
  add('clover-turbine','Cloverleaf and turbine','hybrid',
    'Two opposite loops serve slower turns. Sweeping turbine ramps carry the other crossing movements.', 'LTLT');
  add('pinavia','Pinavia study','experimental',
    'Through traffic bows around an open centre. Crossing turns follow the inner curve on dedicated paths. Test deck separation at all four approaches.', 'PPPP',{through:'arc'});
  add('itl','Inside-turn study · ITL','experimental',
    'Through carriageways swing outward to make room for the inner turns. Advance lane selection is essential on every approach.', 'AAAA',{through:'open'});
  add('braided','Braided four-way','experimental',
    'Through lanes flare around the centre while transfer lanes cross them at separate heights. Inspect each lane crossing before fixing the deck order.', 'BBBB',{through:'braid'});
  add('diverging-windmill','Diverging windmill','experimental',
    'Each highway swaps carriageway sides before the central crossing and restores them beyond it. The crossovers themselves need protected levels.', 'IIII',{through:'swap'});
  add('one-quadrant','One-quadrant transfer','partial',
    'Both highways continue through. Only one pair of legs exchanges traffic, via a direct slip and a flyover.', '-S--',{near:'W'});
  add('half-stack','Half-stack transfer','partial',
    'One pair of opposite turns uses flyovers. Two more transfers use direct ramps. The remaining transfers need another route.', 'S-S-',{near:'NS'});
  add('slips','Near-side connections only','partial',
    'The four near-side ramps avoid crossing either road. Far-side turns are deliberately unavailable.', '----');
  add('three-quadrant','Three-quadrant transfer','partial',
    'One pair of highway legs lacks a direct transfer. Check that the surrounding network can absorb both missing movements.', '-SSS',{near:'WNE'});
  add('overpass','Crossing without ramps','partial',
    'Each highway continues in both directions. No vehicle can turn between decks here.', '----',{near:'',through:'crossing'});
  return types;
}

if (typeof module !== "undefined" && module.exports) module.exports = {systemTypes};
else globalThis.systemTypes = systemTypes;
