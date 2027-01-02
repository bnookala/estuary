'use strict';
const ui=id=>document.getElementById(id), map=ui('map');
const catalogue=new Map([...serviceTypes(),...systemTypes()].map(t=>[t.id,t]));
const layers={cities:'Centres',airports:'Airports',ports:'Ports',rails:'Rail links',highways:'Highways',streets:'Street links'};
const fresh=()=>crypto.getRandomValues(new Uint32Array(1))[0];
let plan, imported=null, zoom=1, view=[840,560], drag=null, focus='', pick=-1;
const pos=p=>p.map(x=>+(x*10+5).toFixed(2));
const path=lines=>lines.map(line=>'M'+line.map(p=>pos(p).join(' ')).join('L')).join(' ');
const linework=(lines,color,width,extra='')=>lines.length?
  '<path d="'+path(lines)+'" stroke="'+color+'" fill="none" stroke-width="'+width+'" stroke-linecap="round" stroke-linejoin="round" '+extra+'/>':'';
const dot=(p,r,color,extra='')=>'<circle cx="'+pos(p)[0]+'" cy="'+pos(p)[1]+'" r="'+r+'" fill="'+color+'" '+extra+'/>';
function placeNames(cities,ports,airports,exits) {
  const occupied=exits.map(e=>[...pos(e.p),15]);
  function label(p,name) {
    const [x,y]=pos(p), w=name.length*5+4;
    for(const offset of [0,24,48,72]) for(const sign of [-1,1]) for(const side of [1,-1]) {
      const cx=x+side*(w+12), cy=y+sign*(offset+18);
      if(cx<w||cx>1680-w||cy<15||cy>1105||occupied.some(([a,b,r])=>Math.abs(a-cx)<w+r&&Math.abs(b-cy)<26)) continue;
      occupied.push([cx,cy,w]);
      return '<text x="'+cx+'" y="'+(cy+6)+'" text-anchor="middle">'+name+'</text>';
    }
    return '';
  }
  return cities.map((c,i)=>label(c.p,'Centre '+(i+1))).join('')+
    ports.map((h,i)=>label(h.access,'Port '+(i+1))).join('')+
    airports.map((a,i)=>label(a.access,'Airport '+(i+1))).join('');
}
function ground() {
  const {height,W,H}=plan, canvas=document.createElement('canvas');
  canvas.width=W; canvas.height=H;
  const ctx=canvas.getContext('2d'), data=ctx.createImageData(W,H);
  height.forEach((h,i)=>{
    const shade=Math.min(45,Math.max(-35,((height[i-1]??h)+(height[i-W]??h)-2*h)*1.5));
    const mix=Math.min(1,h/175);
    const color=h<=0?[142+Math.max(-45,h),189+Math.max(-36,h),198+Math.max(-29,h)]:
      [235-mix*62+shade,236-mix*40+shade,216-mix*54+shade];
    data.data.set([...color.map(c=>Math.min(255,Math.max(0,c))),255],4*i);
  });
  ctx.putImageData(data,0,0);
  return '<image width="1680" height="1120" href="'+canvas.toDataURL()+'"/>';
}
function draw() {
  const {cities,streets,feeders,highways,airports,ports,rails,stations,exits,buildings}=plan;
  const decks=[],cuts=[];
  highways.forEach((line,k)=>line.slice(1).forEach((p,j)=>{
    const type=plan.profiles[k][j+1];
    if(type!=='ground') (type==='cut'?cuts:decks).push([line[j],p]);
  }));
  const group=(id,body)=>'<g data-layer="'+id+'">'+body+'</g>';
  map.innerHTML=ground()+
    group('cities',buildings.map(b=>dot(b.p,Math.min(5,b.weight*9),'#9b9789')).join(''))+
    group('streets',linework(streets,'#bcc1b4',2.5)+linework(streets,'#fffef7',1.6)+linework(feeders,'#fffdf4',6)+linework(feeders,'#bf8136',3.4))+
    group('rails',linework(plan.platforms,'#58436a',3.2)+linework(plan.sidings,'#765578',2)+linework(rails,'#765578',4.3)+linework(rails,'#fffdf5',1.55,'stroke-dasharray="6 7"')+
      stations.map(p=>dot(p,5,'#765578','stroke="#fff" stroke-width="2"')).join(''))+
    group('highways',linework(decks,'#809c9c',17)+linework(cuts,'#bca988',17)+linework(highways,'#f8f8ef',12)+linework(highways,'#12625f',8.4)+linework(highways,'#e0f4dd',1.35))+
    group('airports',airports.map(a=>linework(a.taxi,'#738486',1.6)+linework(a.strips,'#344f5b',7)+
      linework(a.strips,'#faf8eb',1.1,'stroke-dasharray="4 4"')+linework([a.drive],'#bf8136',3.5)+
      linework(a.terminals,'#364e58',5)+a.gates.map(p=>dot(p,1.1,'#e09b39')).join('')).join(''))+
    group('ports',ports.map(h=>linework(h.roads,'#765b42',2.6)+linework(h.yards,'#986b4b',6)+linework([h.quay],'#565b5e',4)+linework(h.berths,'#fcf8db',3)).join(''))+
    '<g id="labels">'+placeNames(cities,ports,airports,exits)+'</g>'+
    '<g id="markers">'+exits.map((e,i)=>dot(e.p,e.system?12:9,'none',
      'class="site '+(e.system?'system':'')+'" tabindex="0" role="button" aria-label="Junction '+(i+1)+'" data-index="'+i+'"')).join('')+'</g>';
  ui('choices').innerHTML=Object.entries(layers).map(([k,v])=>'<button data-focus="'+k+'" aria-pressed="false"><b>'+plan[k].length.toLocaleString()+'</b>'+v+'</button>').join('');
  ui('source').textContent=imported?'EstuaryKit · '+Math.round(imported.east)+' E, '+Math.round(imported.south)+' S':'Browser terrain · seed '+plan.seed;
  show();
}
function show() {
  map.querySelectorAll('[data-layer]').forEach(g=>g.setAttribute('opacity',focus&&focus!==g.dataset.layer ? .19:1));
  ui('markers').setAttribute('opacity',focus.length ? .27:1);
  document.querySelectorAll('[data-focus]').forEach(b=>b.setAttribute('aria-pressed',String(focus===b.dataset.focus)));
  map.querySelectorAll('.site').forEach(m=>m.classList.toggle('current',Number(m.dataset.index)===pick));
  const e=plan.exits[pick], count=plan.exits.length;
  const choose=count?'<select id="junction" aria-label="Inspect junction">'+plan.exits.map((j,i)=>
    '<option value="'+i+'" '+(i===pick?'selected':'')+'>'+(i+1)+' · '+catalogue.get(j.id).name+'</option>').join('')+'</select>':'';
  if(focus) {
    const items=plan[focus], first=items[0];
    let msg='No eligible sites under the current conditions.';
    if(first) {
      if(focus==='cities') msg=plan.buildings.length+' development samples around independently ranked centres.';
      if(focus==='airports') msg=items.map((a,i)=>'Field '+(i+1)+' · '+a.strips.length+' runways, '+a.gates.length+' gate positions.').join(' ');
      if(focus==='ports') msg=items.map((h,i)=>'Port '+(i+1)+' · '+h.berths.length+' berths, '+h.yards.length+' storage rows.').join(' ');
      if(focus==='rails') msg=plan.stations.length+' stations and '+plan.platforms.length+' platform strips. Each new branch bids for a path to the accepted tracks.';
      if(focus==='highways') msg=plan.terminals.length+' transitions to public roads. The mainlines avoid centre sites and facility footprints.';
      if(focus==='streets') msg=plan.feeders.length+' feeder paths. Streets grow from each centre using local bearings, density and available land.';
    }
    const sites=['airports','ports'].includes(focus)?items:[];
    ui('detail').innerHTML='<h3>'+layers[focus]+'</h3><p>'+msg+'</p>'+
      sites.map((s,i)=>'<button style="margin:8px 6px 0 0" data-zoom="'+i+'">Inspect site '+(i+1)+'</button>').join('')+
      '<p style="margin-top:.7rem">Select the layer again to restore all routes.</p>';
    for(const b of ui('detail').querySelectorAll('[data-zoom]')) b.onclick=()=>frame(5/zoom,pos(sites[Number(b.dataset.zoom)].p));
  } else if(e) {
    const type=catalogue.get(e.id), alternatives=e.bids.slice(1,3).map(b=>catalogue.get(b.id).name), params=new URLSearchParams({id:e.id,...e.params});
    ui('detail').innerHTML='<small>'+count+' junctions · '+e.role+'</small>'+choose+
      '<h3>'+e.profile+'</h3><p>'+Math.round(e.room*100)+'% of nearby land samples are clear. '+type.detail+'</p>'+
      ('<p>Also considered '+alternatives.join(' and ')+'.</p>')+
      '<a target="_blank" rel="noopener" href="Movements.html?'+params+'">Trace this junction’s movements →</a>';
    ui('junction').onchange=()=>{pick=Number(ui('junction').value);show()};
  } else ui('detail').innerHTML='<h3>No interchange selected by the survey</h3><p>The current conditions did not yield a suitable transfer or service crossing.</p>';
}
function refresh() {
  ui('amount').textContent=ui('demand').value+'%';
  ui('water').textContent='+'+ui('flood').value+' m';
  if(!ui('seed').checkValidity()) return;
  const seed=ui('seed').valueAsNumber;
  if(imported&&seed!==imported.seed) imported=null;
  try {
    plan=planRegion(seed,Number(ui('demand').value)/100,imported,Number(ui('flood').value));
    pick=plan.exits.length?0:-1; focus=''; draw(); ui('error').textContent='';
  } catch(error) {
    ui('error').textContent=error.message;
    map.replaceChildren(); ui('choices').replaceChildren(); ui('detail').replaceChildren(); plan=null;
  }
}
function frame(factor=1,at=view) {
  zoom=Math.min(9,Math.max(1,zoom*factor));
  view=at.map((v,i)=>{const half=(i?560:840);return Math.max(half/zoom,Math.min(half*2-half/zoom,v))});
  map.setAttribute('viewBox',[view[0]-840/zoom,view[1]-560/zoom,1680/zoom,1120/zoom].join(' '));
}
function reset(){zoom=1;frame()}
ui('controls').onsubmit=e=>{e.preventDefault();reset();refresh()};
ui('new').onclick=()=>{imported=null;ui('file').value='';ui('seed').value=fresh();reset();refresh()};
ui('file').onchange=async()=>{
  const file=ui('file').files[0];if(!file)return;
  try {
    const data=JSON.parse(await file.text());
    if(!Number.isInteger(data.seed)||data.seed<0||data.seed>4294967295||!Number.isFinite(data.east)||!Number.isFinite(data.south)) throw Error('Invalid survey file');
    imported=data;ui('seed').value=data.seed;reset();refresh();
  } catch(e){ui('error').textContent='Survey not loaded. '+e.message}
  ui('file').value='';
};
ui('export').onclick=()=>{
  if(!plan)return;
  const a=document.createElement('a');
  const url=URL.createObjectURL(new Blob([JSON.stringify({source:imported?'EstuaryKit':'browser',
    east:imported?.east,south:imported?.south,water:Number(ui('flood').value),...plan})],{type:'application/json'}));
  a.href=url;a.download='region-'+plan.seed+'.json';a.click();setTimeout(()=>URL.revokeObjectURL(url),5000);
};
for(const k of ['demand','flood']) {
  ui(k).oninput=()=>{ui('amount').textContent=ui('demand').value+'%';ui('water').textContent='+'+ui('flood').value+' m'};
  ui(k).onchange=refresh;
}
ui('in').onclick=()=>frame(1.6);ui('out').onclick=()=>frame(1/1.6);ui('home').onclick=reset;
ui('choices').onclick=e=>{
  const btn=e.target.closest('[data-focus]'); if(!btn)return;
  focus=focus===btn.dataset.focus?'':btn.dataset.focus;reset();show();
};
map.onpointerdown=e=>{
  if(e.target.dataset.index!==undefined) return;
  drag={x:e.clientX,y:e.clientY,start:view};map.setPointerCapture(e.pointerId);
};
map.onpointermove=e=>{
  if(!drag)return;
  const s=1680/map.clientWidth/zoom;
  frame(1,[drag.start[0]-(e.clientX-drag.x)*s,drag.start[1]-(e.clientY-drag.y)*s]);
};
map.onpointerup=map.onpointercancel=()=>{drag=null};
map.onclick=e=>{if(e.target.dataset.index!==undefined){pick=Number(e.target.dataset.index);focus='';show()}};
map.onkeydown=e=>{if(['Enter',' '].includes(e.key)){e.preventDefault();map.onclick(e)}};
const query=new URL(location.href).searchParams.get('seed');
ui('seed').value=query!==null&&/^\d+$/.test(query)&&Number(query)<=4294967295?Number(query):fresh();
refresh();
