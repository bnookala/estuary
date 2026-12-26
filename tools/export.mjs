import {writeFileSync,mkdirSync} from 'node:fs'
import {buildWorld} from '../src/world.mjs'
import {encodeBuildings,routeData} from '../src/pack.mjs'
const seed=Number(process.argv[2]??1847)
if(!Number.isInteger(seed)||seed<1||seed>4294967295)throw Error('Supply a 32-bit positive integer seed')
const dest=new URL('../exchange/'+seed+'/',import.meta.url)
const {p,parts}=buildWorld(seed)
const bytes=encodeBuildings(p)
mkdirSync(dest,{recursive:true})
writeFileSync(new URL('ESTY.wsb',dest),bytes)
writeFileSync(new URL('routes.json',dest),JSON.stringify(routeData(p))+'\n')
console.log({seed,buildings:p.buildings.length,parts:parts.length,roads:p.edges.size,junctions:p.nodes.size,
  blocks:p.blocks.length,records:bytes.readUInt32LE(8),bytes:bytes.length})
