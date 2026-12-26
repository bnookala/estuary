// Shared research adapter. A shortlist can be computed without geometry.
// A site decision also needs evidence from terrain and transport layers.
export function shortlist(layouts,geography){
  return Object.keys(layouts.families).filter(id=>layouts.families[id].geographies.includes(geography))
}
export function testSite(terrain,layouts,{family,base,layers=[],tags=[],accessible}){
  const f=layouts.families[family]
  if(!f||!f.landforms.includes(base))return {status:'reject',reason:'incompatible landform'}
  const applied=[base,...layers]
  const unknown=applied.find(id=>!Object.hasOwn(terrain.landscapes,id))
  if(unknown)return {status:'defer',reason:'unknown terrain'}
  const veto=new Set(terrain.rules.placement.alwaysExclude)
  for(const id of applied)for(const tag of terrain.landscapes[id].placement.exclude)veto.add(tag)
  const forbidden=tags.find(t=>veto.has(t))
  if(forbidden||accessible===false)return {status:'reject',reason:forbidden||'no_access'}
  if(accessible!==true||!tags.includes('stable_dry_ground'))return {status:'defer',reason:'site evidence missing'}
  const anchor=f.anchors[base]
  if(!tags.includes(anchor))return {status:'defer',reason:anchor}
  // This is an opportunity to investigate. The detailed family check
  // still needs measured gradients, block geometry and actual destinations.
  return {status:'candidate',anchor,check:f.check}
}
