// Exercise the original browser ramp helpers in isolation. Only expose the
// private state/step function to the test. No Window Seat source is written.
import fs from 'node:fs'
import vm from 'node:vm'
import assert from 'node:assert/strict'
const [, , ws, out]=process.argv
const source=name=>fs.readFileSync(ws+'/data/maps/'+name+'.js','utf8')
const bundle=['models','types','core','terminal','ramp-data','ramp','ops'].map(source).join('\n')
const code=bundle.replace('reset() { S = null; }, step,',
    'testOwn(state, dt) { S = state; stepOwn(dt) }, reset() { S = null; }, step,')
const {OPS,TYPES,Terminal,ACT,OWN_ACT}=vm.compileFunction(code+'\nreturn {OPS,TYPES,Terminal,ACT,OWN_ACT}',[])()
const read=name=>JSON.parse(fs.readFileSync(out+'/'+name+'.json'))
const sites=read('tow')
const assets=read('web')
const results=[]
for (const a of assets) {
    const type=TYPES[a.id]
    const record={id:a.id,count:0,marshalled:0,bridgeExtended:0,wallPassed:0,detach:0,barLimit:0,
        hitchLimit:0,reinitialized:0,maxBar:0,work:new Set()}
    for(const f of sites) {
        if (f.aircraft!==a.id) continue
        const gate=f
        const {nose:[x,z],entry:[ex,ez]}=gate
        const length=Math.hypot(x-ex,z-ez),east=(x-ex)/length,north=(ez-z)/length
        const pos=[x-type.ref*east,-z-type.ref*north],hdg=Math.atan2(east,north)*180/Math.PI
        const setback=gate.heavy?20:16,face=type.ref+setback,hub=[x+setback*east-10*north,-z+setback*north+10*east]
        const ownSt={pos,hdg,term:true,hub,face}
        const state=isDep=>({isDep,ownAct:ACT[OWN_ACT[a.id]],own:{},ownSt,things:[],st:[ownSt],
            F:{type,x:pos[0],y:pos[1],hdg,steer:0,phase:isDep?'gate':'taxiIn'}})
        const inbound=state(false), o=inbound.own
        OPS.testOwn(inbound,0)
        record.count++
        const ahead=p=>(p.x-x)*east+(p.y+z)*north
        if(o.ww.length===2 && Math.abs(ahead(o.mar)-11)<1e-5) record.marshalled++
        inbound.F.phase='arrived'
        let crossed=false
        for(let i=1;i<=300;i++) {
            OPS.testOwn(inbound,.1)
            if(!crossed && ahead(o.mar)>setback+1e-6) {
                record.wallPassed++
                record.wallTime=i/10
                crossed=true
            }
        }
        const bridge=Terminal.bridgePose(o.br)
        if(o.br.ret===0 && Number.isFinite(bridge.length)) record.bridgeExtended++
        assert(Math.abs(bridge.floor-a.bridgeTarget[1])<1e-5)
        assert(Math.abs(ahead({x:o.br.dx,y:o.br.dy})+a.bridgeTarget[0])<1e-5)
        record.work.add(o.belt.model)

        // Feed the unmodified scheduled trajectory to the web equipment solver.
        // Preserve the real gear offset from the reference. Assume the final
        // eighteen stationary seconds of pushback serve as the web hold1 phase.
        const dep=state(true)
        const pushback=0,taxiOut=f.frames.length
        const initial=f.frames[pushback]
        Object.assign(dep.F,{x:initial[0],y:-initial[1],hdg:90+initial[2]*180/Math.PI})
        OPS.testOwn(dep,0)
        let bar=0,hitch=0,reset=false
        for(let i=pushback;i<taxiOut;i++) {
            const [px,pz,yaw]=f.frames[i]
            const last=dep.own.tug.bar
            Object.assign(dep.F,{x:px,y:-pz,hdg:90+yaw*180/Math.PI,phase:i<taxiOut-36?'pushback':'hold1'})
            OPS.testOwn(dep,.5)
            const tug=dep.own.tug
            record.tug=tug.model
            if(tug.bar) {
                if(i>pushback && last && Math.hypot(last.x-tug.bar.x,last.y-tug.bar.y)>=15) reset=true
                bar=Math.max(bar,Math.abs(tug.towYaw))
                const d=(tug.bar.h-tug.h)*Math.PI/180
                hitch=Math.max(hitch,Math.abs(Math.atan2(Math.sin(d),Math.cos(d))*180/Math.PI))
            }
        }
        if(dep.own.det && dep.own.tug.bar===null) record.detach++
        if(reset) record.reinitialized++
        if(bar>71.999) record.barLimit++
        if(hitch>51.999) record.hitchLimit++
        record.maxBar=Math.max(record.maxBar,bar)
    }
    record.work=[...record.work]
    results.push(record)
}
fs.writeFileSync(out+'/crew.json',JSON.stringify(results,null,2)+'\n')
console.table(results)
