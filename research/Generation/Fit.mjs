// Execute at the repository root. Insert calibration controls in an isolated
// copy of the existing town street generator, then compile native Swift.
import {readFileSync,writeFileSync,mkdirSync,readdirSync,mkdtempSync,rmSync} from 'node:fs'
import {execFileSync} from 'node:child_process'
import {join,resolve,dirname} from 'node:path'
import {fileURLToPath} from 'node:url'
import {tmpdir} from 'node:os'
const here=dirname(fileURLToPath(import.meta.url))
const stage=mkdtempSync(join(tmpdir(),'estuary-fit-'))
const output=resolve(process.argv[2])
mkdirSync(output,{recursive:true})
const kit='Native/EstuaryKit'
const files=readdirSync(kit).filter(n=>n.endsWith('.swift')).map(n=>join(kit,n))
const original=join(kit,'Settlements.swift')
let source=readFileSync(original,'utf8')
function replace(token,code){
 if(source.split(token).length!==2)throw Error('Check calibration point '+token)
 source=source.replace(token,()=>code)
}
replace('final class Settlements {',`final class Settlements {
    private var dial=Dial([1,1,0,0,1,0.18,0])
    private var invalid=false
    func study(_ site:Directory.Stop,_ d:Dial)->[RoadEdge]? {
        s=site;dial=d
        state=map.seed ^ UInt32(site.i*21859)
        guard (try? town()) != nil, !invalid, validGrades else {return nil}
        for pairs in forms.values {
            let tiers=pairs.values.map { $0.tier.rawValue }
            if tiers.max()! - tiers.min()! > 1 {return nil}
        }
        let result=staggered(roads,d.offset,s.center,map.seed)
        return validGeometry(result,site:s) ? result:nil
    }`)
// Probe only through the last internal street, before develop(), outskirts,
// and mesh realization. Existing road() still consumes its original draw RNG.
const a=source.indexOf('        let lastBend = roads.count')
const b=source.indexOf('        return Gates(west:corner(',a)
if(a<0||b<a)throw Error('Recheck survey boundary')
// Belrive adds diagonal avenues while developing its blocks. Preserve
// that exact loop and its RNG progression for this template.
const diagonal=source.slice(source.indexOf('        for j in 0..<m {',a),source.indexOf('        if id=="station_chain" {',a))
source=source.slice(0,a)+'        if id=="boulevard_cuts" {\n'+diagonal+'        }\n'+source.slice(b)
replace('        if id=="survey_grid" || snow {','        if false {')
replace('if rand()<0.18 { continue }','if rand()<dial.crescent { continue }')
replace('if internalLink && rand()>retain {','if internalLink && rand()>retain+dial.retain {')
replace('            return s.center+v\n        }\n        func settled',`            if dial.bend==1 && dial.spacing==1 && dial.elongation==1 && dial.districtTurn==0 {return s.center+v}
            let u=Point(x,z)+(v-Point(x,z))*dial.bend
            // A district on the east side adopts a different bearing. The
            // transition spreads over several blocks, keeping adjacent corners shared.
            let angle=dial.districtTurn*fade(-420,750,x)
            let w=u.x*dial.spacing*dial.elongation, h=u.y*dial.spacing
            return s.center+Point(w*cos(angle)-h*sin(angle),w*sin(angle)+h*cos(angle))
        }
        func settled`)
// Test all cells, including undeveloped cells. Never accept inverted lots.
replace('        let firstStreet = roads.count, firstPlot = addresses.count',`        for cell in used {
            let i=cell.x, j=cell.y
            let q=[corner(i,j),corner(i+1,j),corner(i+1,j+1),corner(i,j+1)]
            for k in 0..<4 {
                let a=q[(k+1)%4]-q[k], b=q[(k+2)%4]-q[(k+1)%4]
                if a.x*b.y-a.y*b.x<=0 || simd_length(a)<24 {invalid=true}
            }
        }`)
replace('        let firstBend = roads.count','')
files[files.indexOf(original)]=join(stage,'Settlements.swift')
writeFileSync(join(stage,'Settlements.swift'),source)
const bin=join(stage,'fit')
console.log('Scratch',stage)
execFileSync('swiftc',['-whole-module-optimization','-O','-parse-as-library','-swift-version','5','-module-cache-path',join(stage,'cache'),...files,join(here,'Trial.swift'),join(here,'Split.swift'),'-o',bin],{stdio:'inherit'})
if(process.argv[3]!=='compile') {
 execFileSync(bin,[join(here,'Targets.json'),join(output,'fit.json')],{stdio:'inherit'})
 rmSync(stage,{recursive:true})
}
