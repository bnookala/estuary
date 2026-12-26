import {plate} from './plates.mjs'
import {shortlist} from '../siting.mjs'

const el=id=>document.getElementById(id)
const esc=s=>String(s).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;')
const {families,cities,recipes,geographyRules}=layouts
const {landscapes,flightSequences,globalReferences}=terrain
const keys=Object.keys
const tabs={districts:'Districts',terrain:'Landscapes',journeys:'Flight paths'}
const catalogues={districts:families,terrain:landscapes,journeys:flightSequences}
const number=n=>String(n+1).padStart(2,'0')
const defaults={districts:'harbour_fingers',terrain:'plains',journeys:0}
const tags=(mode,ids)=>'<div class="taglist">'+ids.map(id=>`<a href="#${mode}/${id}">${esc(catalogues[mode][id].name)}</a>`).join('')+'</div>'
const join=(values)=>values.map(esc).join(' · ')
const list=values=>'<ol>'+values.map(v=>'<li>'+esc(v)+'</li>').join('')+'</ol>'
const split=(term,values)=>'<dt>'+term+'</dt><dd>'+join(values)+'</dd>'
const section=(label,content,wide=false)=>`<section class="section ${wide?'wide':''}"><h2>${label}</h2>${content}</section>`
const source=s=>`<a href="${esc(s.url)}" target="_blank" rel="noopener noreferrer">${esc(s.title)} ↗</a>`
const heading=(label,f,summary)=>`<div class="by">${esc(label)}</div><h1>${esc(f.name)}</h1><p class="lede">${esc(summary)}</p>`
const scheme=(id,historical)=>`<figure>
  <div class="plate" id="drawing" role="img" aria-label="Illustrative diagram of ${esc((families[id]||landscapes[id]).name)}">${plate(id)}</div>
  <div class="toolbar">
    <div class="legend"><span><i style="background:#cb7043"></i>Early route</span><span><i style="background:#315456"></i>Built form</span><span><i style="background:#79afb4"></i>Water</span></div>
    ${historical?'<div class="segments" aria-label="Settlement era">'+['Origins','Expansion','Today'].map((label,k)=>`<button data-era="${k}" aria-pressed="${k===2}">${label}</button>`).join('')+'</div>':''}
  </div>
  <figcaption class="caption">${historical?'Fictional district study. Switch eras to trace the first streets through later growth.':'Regional sketch. The image references below open the original Earth observations.'}</figcaption>
</figure>`
const evidence=(city,focus)=>{
  const c=cities[city]
  return `<section class="${city===focus?'focus':''}"><h3>${esc(city)}</h3><div class="byline">${esc(c.country)}</div>
    <p>${esc(c.observation)}</p><p class="check">${esc(c.application)}</p>${c.sources.map(source).join(' ')}</section>`
}
function district(id,idx,focus){
  const f=families[id]
  return heading('District '+number(idx)+' / '+join(f.cities),f,focus?focus+' · '+cities[focus].observation+' '+cities[focus].application:f.summary)+
    `<div class="spread">${scheme(id,true)}<div class="info"><h2>How it grew</h2>${list(f.steps)}<p class="check">${esc(f.scale)}</p></div></div>
    <div class="grid">`+
    section('Geographic fit','<h3>Where to place it</h3><p>'+esc(f.terrain)+'</p>'+tags('terrain',f.landforms)+
      (f.modifiers.length?'<dt>Compatible conditions</dt>'+tags('terrain',f.modifiers):'')+'<p class="check">'+esc(f.check)+'</p>')+
    section('Architecture','<h3>'+(f.requiresNewBuildings?'Add new building types':'Start with the current kit')+'</h3><p>'+esc(f.rule)+'</p><dl>'+
      split('Reuse',f.reuse)+split(f.requiresNewBuildings?'New types':'Later refinements',f.buildings)+split('Reusable parts',f.kit)+'</dl>')+
    section('Reference cities · '+f.cities.length,'<div class="evidence">'+[...f.cities].sort((a,b)=>Number(b===focus)-Number(a===focus)).map(c=>evidence(c,focus)).join('')+'</div>',true)+
    related(u=>u.stages.includes(id))+'</div>'
}
function related(matches){
  const selected=recipes.filter(matches)
  if(!selected.length)return ''
  return section('Fictional regions','<div class="evidence">'+selected.map(u=>`<section><h3>${esc(u.name)}</h3><p>${esc(u.history)}</p>${tags('districts',u.stages)}</section>`).join('')+'</div>',true)
}
function landscape(id,idx){
  const l=landscapes[id],familyIds=shortlist(layouts,id)
  const flights=keys(flightSequences).filter(k=>flightSequences[k].stages.some(s=>s.landform===id||s.layers.includes(id)))
  return heading('Landscape '+number(idx)+' / '+l.kind,l,l.signature)+
    `<div class="spread">${scheme(id,false)}<div class="info"><h2>From the window</h2>
    <dl>${['cruise','approach','local'].map(k=>'<dt>'+k+'</dt><dd>'+esc(l.flight[k])+'</dd>').join('')}</dl>
    <p class="check">${esc(l.history)}</p></div></div><div class="grid">`+
    section('Form & water','<h3>Shape the ground</h3><div class="text"><p>'+esc(l.terrain)+'</p><p>'+esc(l.water)+'</p></div><dl>'+split('Keep visible at every scale',l.retain)+'</dl>')+
    section('Settlement','<h3>Find a place to build</h3><div class="text"><p>'+esc(l.settlement)+'</p><p>'+esc(geographyRules[id])+'</p></div>'+tags('districts',familyIds))+
    section('Image evidence','<div class="evidence">'+l.references.map(s=>`<section><p>${esc(s.observation)}</p>${source(s)}<div class="caption">${esc(s.credit)}</div></section>`).join('')+'</div>')+
    section('Flight continuity','<dt>Neighbouring landscapes and layers</dt>'+tags('terrain',l.transitions)+'<dt>Explore a flight</dt>'+tags('journeys',flights))+
    related(u=>u.geographies.includes(id))+'</div>'
}
function journey(id,idx){
  const j=flightSequences[id]
  return heading('Fictional flight '+number(idx),j,j.check)+
    '<div class="route">'+j.stages.map((s,i)=>{
      const regions=[s.landform,...s.layers]
      const subject=['beach','islands','estuary','coast','desert','wetland'].find(k=>regions.includes(k))||s.landform
      return `<section class="stage"><div class="plate">${plate(subject,2,s.layers)}</div><div class="note">Leg ${number(i)}</div><h3>${esc(landscapes[subject].name)}</h3>
        <p>${esc(s.cue)}</p>${tags('terrain',regions)}</section>`
    }).join('')+'</div><div class="grid">'+section('Generation order',list(terrain.rules.history))+
    section('Continuous ground','<p>'+esc(terrain.rules.lod)+'</p><p class="check">'+esc(terrain.rules.placement.precedence)+'</p>')+
    section('Earth by day and night','<div class="evidence">'+globalReferences.map(s=>`<section><p>${esc(s.observation)}</p>${source(s)}</section>`).join('')+'</div>',true)+'</div>'
}
const find=el('find')
find.add(new Option('Find a city  ·  24',''))
for(const name of keys(cities).sort())find.add(new Option(name,name))
find.onchange=()=>{if(find.value)location.hash='districts/'+cities[find.value].family+'/'+encodeURIComponent(find.value)}
function renderPage(){
  const [part,requested,city]=location.hash.slice(1).split('/')
  const mode=Object.hasOwn(catalogues,part)?part:'districts',cat=catalogues[mode],all=keys(cat)
  const id=all.includes(requested)?requested:String(defaults[mode])
  const current=all.indexOf(id),active=b=>b?' aria-current="page"':''
  const focus=keys(cities).find(v=>encodeURIComponent(v)===city&&cities[v].family===id)
  find.value=focus||''
  document.title=cat[id].name+' · Estuary flight atlas'
  el('nav').innerHTML=keys(tabs).map(k=>`<a href="#${k}/${defaults[k]}"${active(k===mode)}>${tabs[k]}</a>`).join('')
  el('index').textContent=tabs[mode]+' / '+number(all.length-1)
  el('entries').innerHTML=all.map((k,i)=>`<a class="item" href="#${mode}/${k}"${active(k===id)}><span>${number(i)}</span>${esc(cat[k].name)}</a>`).join('')
  el('page').innerHTML=({districts:district,terrain:landscape,journeys:journey})[mode](id,current,focus)
  const choices=Array.from(document.querySelectorAll('[data-era]'))
  for(const b of choices)b.onclick=()=>{
    el('drawing').innerHTML=plate(id,Number(b.dataset.era))
    el('drawing').parentElement.querySelector('figcaption').textContent=families[id].steps[Number(b.dataset.era)]
    for(const c of choices)c.setAttribute('aria-pressed',String(c===b))
  }
  if(innerWidth<=860)el('entries').querySelector('[aria-current]').scrollIntoView({block:'nearest',inline:'center'})
  window.scrollTo(0,0)
}
window.onhashchange=renderPage
renderPage()
