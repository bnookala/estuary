// From Estuary's root: node research/Generation/Run.mjs [output-directory]
// Only the scratch copy receives the instrumentation, never the app.
import {readFileSync,writeFileSync,mkdirSync,readdirSync,mkdtempSync,rmSync} from 'node:fs'
import {execFileSync} from 'node:child_process'
import {join,resolve,dirname} from 'node:path'
import {fileURLToPath} from 'node:url'
import {tmpdir} from 'node:os'
const here=dirname(fileURLToPath(import.meta.url))
const stage=mkdtempSync(join(tmpdir(),'estuary-research-'))
const output=resolve(process.argv[2]??mkdtempSync(join(tmpdir(),'estuary-data-')))
mkdirSync(output,{recursive:true})
const kit='Native/EstuaryKit'
const files=readdirSync(kit).filter(n=>n.endsWith('.swift')).map(n=>join(kit,n))
const original=join(kit,'Settlements.swift')
let source=readFileSync(original,'utf8')
function after(token,code) {
  if(source.split(token).length!==2) throw Error('Recheck instrumentation point '+token)
  source=source.replace(token,token+'\n'+code)
}
after('final class Settlements {',`
    var trial = ""
    var first = Set<Int>()
    var trace = [(Int,Point,Point,RoadForm)]()
    var envelopes = [(Double,Double,Double)]()
    private var appearanceSeed: UInt32 = 123
    private func sampleAppearance() {
        if trial == "shared" { _ = rand() }
        if trial == "isolated" { appearanceSeed = appearanceSeed &* 1664525 &+ 1013904223 }
    }`)
after('roads.append(RoadEdge(a:a,b:b,form:form))','        trace.append((s.i,a,b,form))')
after('addresses.append(Address(point:p,site:s.i,use:use,floors:floors,access:frontageRoad.tier))',`        envelopes.append((angle,w,d))
        if first.insert(s.i).inserted { sampleAppearance() }`)
after('addresses.append(Address(point:p,site:s.i,use:farm ? .farm:.detached,floors:1,access:.local))','        envelopes.append((angle,w,d))')
files[files.indexOf(original)]=join(stage,'Settlements.swift')
writeFileSync(join(stage,'Settlements.swift'),source)
const route=readFileSync(join(kit,'RoutePlanner.swift'),'utf8')
const copy='import Foundation\nimport simd\n'+route.slice(route.indexOf('struct RoutePlanner {'))
  .replace('struct RoutePlanner {','struct TrialPlanner {')
  .replace('best.cost<run*1.035 {','best.cost<run*1.035, !best.samples.contains(where: { $0.water || $0.creek }) {')
files.push(join(stage,'TrialPlanner.swift'))
writeFileSync(files.at(-1),copy)
const bin=join(stage,'probe')
console.log('Scratch directory',stage)
execFileSync('swiftc',['-whole-module-optimization','-O','-parse-as-library','-swift-version','5','-module-cache-path',join(stage,'cache'),...files,join(here,'Probe.swift'),'-o',bin],{stdio:'inherit'})
const seeds=['1847','31','712','2026','9013']
execFileSync(bin,seeds,{stdio:'inherit'})
for(const seed of seeds) for(const mode of ['control','replay','shared','isolated']) {
  const file=seed+'-'+mode+'.json'
  writeFileSync(join(output,file),readFileSync(join(stage,file)))
}
rmSync(stage,{recursive:true})
console.log('Plan data',output)
