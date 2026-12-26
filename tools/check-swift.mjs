// Compile ONLY the consumer's existing decoder in a temp directory with stand-ins
// for its rendering types. The sibling repository remains read-only.
import {readFileSync,mkdtempSync,writeFileSync,rmSync} from 'node:fs'
import {execFileSync} from 'node:child_process'
import {tmpdir} from 'node:os'
import {join} from 'node:path'
import {fileURLToPath} from 'node:url'
const root=process.argv[2]
if(!root)throw Error('Usage: node tools/check-swift.mjs /path/to/window-seat [seed]')
const source=readFileSync(join(root,'Apple/Native/Scenery.swift'),'utf8')
const start=source.indexOf('    init?(data: Data, icao: String',source.indexOf('struct FootprintPack {'))
const end=source.indexOf('\n    }',start)
if(start<0||end<start)throw Error('Expected FootprintPack decoder was not found')
const decoder=source.slice(start,end+6)
const stub=`import Foundation
typealias F3 = SIMD3<Float>
struct MetroRegion { func site(_ p: SIMD2<Float>) -> SIMD2<Float> { p } }
struct SceneBlock {
    var position: F3
    init(_ p: F3, _ size: F3, _ pages: Float, _ color: F3, style: Float, seed: Float) {
        precondition(size.min() > 0 && pages > 0 && style < 0)
        position = p
    }
}
struct FootprintPack {
    let data: Data
    let blocks: [SceneBlock]
${decoder}
}
let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
guard let pack = FootprintPack(data:data, icao:"ESTY") else { fatalError("Invalid WSB1") }
precondition(FootprintPack(data:data.dropLast(4), icao:"ESTY") == nil)
print("Window Seat accepted",pack.blocks.count,"volumes. Truncated pack rejected.")
`
const dir=mkdtempSync(join(tmpdir(),'estuary-'))
try{
  const path=join(dir,'main.swift')
  writeFileSync(path,stub)
  const pack=fileURLToPath(new URL('../exchange/'+(process.argv[3]||1847)+'/ESTY.wsb',import.meta.url))
  execFileSync('swift',['-module-cache-path',join(dir,'cache'),path,pack],{stdio:'inherit'})
}finally{rmSync(dir,{recursive:true,force:true})}
