import {test} from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {plate} from '../src/atlas/plates.mjs'
import {shortlist,testSite} from '../src/siting.mjs'
const read=name=>JSON.parse(readFileSync(new URL('../research/'+name+'.json',import.meta.url)))
const layouts=read('layouts'), terrain=read('landscapes')
const {families,cities,recipes}=layouts
const {landscapes,flightSequences}=terrain
const expected=['Hong Kong','Shanghai','Tokyo','Sydney','Melbourne','Auckland','San Francisco','Chicago','New York','Boston','Seattle','Los Angeles','London','Paris','Berlin','Barcelona','Lisbon','Porto','Mexico City','Singapore','Taipei','Osaka','Fukuoka','Sapporo']
test('all 24 reference cities resolve to a district, source and architecture decision',()=>{
  assert.deepEqual(Object.keys(cities).sort(),expected.sort())
  assert.equal(Object.keys(families).length,12)
  for(const [city,c] of Object.entries(cities)){
    assert.ok(families[c.family].cities.includes(city))
    assert.ok(c.observation&&c.application&&c.sources.length)
    for(const s of c.sources)assert.match(s.url,/^https?:\/\//)
  }
  for(const [key,f] of Object.entries(families)){
    assert.ok(f.steps.length===3&&f.buildings.length&&f.reuse.length&&f.kit.length&&f.check)
    assert.equal(typeof f.requiresNewBuildings,'boolean')
    for(const name of f.cities)assert.equal(cities[name].family,key)
    for(const geo of f.geographies)assert.ok(landscapes[geo]&&shortlist(layouts,geo).includes(key))
    for(const id of f.landforms)assert.ok(landscapes[id].placement.attract.includes(f.anchors[id]))
  }
  for(const r of recipes)for(const k of r.stages){
    assert.ok(r.geographies.some(id=>families[k].geographies.includes(id)))
  }
})
test('all landscape, flight and seasonal layers resolve to illustrated profiles and image evidence',()=>{
  assert.equal(Object.keys(landscapes).length,12)
  for(const [k,l] of Object.entries(landscapes)){
    assert.ok(layouts.geographyRules[k]&&shortlist(layouts,k).length)
    assert.ok(l.flight.cruise&&l.flight.approach&&l.flight.local&&l.references.length)
    for(const ref of l.references)assert.equal(new URL(ref.url).hostname,'science.nasa.gov')
    for(const id of l.transitions)assert.ok(landscapes[id])
    assert.ok(flightSequences.some(f=>f.stages.some(s=>[s.landform,...s.layers].includes(k))))
  }
  for(const flight of flightSequences)for(const stage of flight.stages){
    for(const id of [stage.landform,...stage.layers])assert.ok(landscapes[id])
  }
  for(const k of Object.keys({...landscapes,...families})){
    const image=plate(k)
    assert.ok(image.startsWith('<svg')&&image.endsWith('</svg>'))
    assert.doesNotMatch(image,/NaN|undefined|Infinity/)
    if(families[k])assert.equal(new Set([0,1,2].map(i=>plate(k,i))).size,3,k)
  }
})
test('site gates reject exclusions before attractive tags and keep a snow-covered survey intact',()=>{
  const site=opts=>testSite(terrain,layouts,{family:'survey_grid',base:'plains',...opts})
  const dry={tags:['rail_crossing','stable_dry_ground'],accessible:true}
  assert.equal(site({}).status,'defer')
  assert.equal(site(dry).status,'candidate')
  assert.deepEqual(site({...dry,layers:['snow']}),site(dry))
  assert.equal(site({...dry,base:'mountains'}).status,'reject')
  assert.equal(site({...dry,accessible:false}).status,'reject')
  assert.equal(site({...dry,tags:[...dry.tags,'open_water']}).status,'reject')
  assert.equal(site({...dry,layers:['wetland'],tags:[...dry.tags,'tidal_flat']}).status,'reject')
})
