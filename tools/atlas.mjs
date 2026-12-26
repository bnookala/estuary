import {readFileSync,writeFileSync} from 'node:fs'
const path=name=>new URL('../'+name,import.meta.url)
const read=name=>readFileSync(path(name),'utf8')
const data=name=>JSON.stringify(JSON.parse(read('research/'+name+'.json'))).replaceAll('<','\\u003c')
const js=['src/siting.mjs','src/atlas/plates.mjs','src/atlas/app.mjs'].map(file=>read(file).replace(/^import .*$/gm,'').replace(/^export /gm,'')).join('\n')
const script='const layouts='+data('layouts')+',terrain='+data('landscapes')+';\n'+js
const html=read('src/atlas/index.html').replace('/*STYLE*/',()=>read('src/atlas/style.css')).replace('/*SCRIPT*/',()=>script)
writeFileSync(path('Atlas.html'),html)
console.log('Atlas.html • '+Math.round(Buffer.byteLength(html)/1024)+' KiB')
