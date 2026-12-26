// Bundle our ES modules and workshop assets into a single, file:// compatible viewer.
import {readFileSync,writeFileSync} from 'node:fs'
const read=(name,fmt='utf8')=>readFileSync(new URL('../'+name,import.meta.url),fmt)
let bundle='const kit='+read('art/parts.json')+';\nconst textureUrl="data:image/png;base64,'+read('art/aggregate.png','base64')+'";\n'
bundle+='const districtData='+read('research/layouts.json')+';\n'
for(const f of ['math','plan','crossings','marine','world','motion','land','districts','planet','flight','shaders','render','app']){
  bundle+=read('src/'+f+'.mjs').replace(/^import .+$/gm,'').replace(/^export /gm,'')+'\n'
}
const html=read('src/index.html').replace('/*STYLE*/',()=>read('src/style.css')).replace('/*SCRIPT*/',()=>bundle)
writeFileSync(new URL('../Estuary.html',import.meta.url),html)
console.log('Estuary.html • '+Math.round(Buffer.byteLength(html)/1024)+' KiB')
await import('./atlas.mjs')
